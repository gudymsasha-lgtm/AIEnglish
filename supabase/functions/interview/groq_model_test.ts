import { assertEquals, assertRejects } from "@std/assert";
import { AiBlocked, AiQuotaExceeded } from "./ai_model.ts";
import { DEFAULT_GROQ_MODEL, GroqModel, strictSchema } from "./groq_model.ts";
import { outputSchema } from "./logic.ts";

function fakeFetch(status: number, body: unknown, seen: Request[] = []): typeof fetch {
  return (input, init) => {
    seen.push(new Request(input, init));
    return Promise.resolve(new Response(JSON.stringify(body), { status }));
  };
}

const reply = (content: string | null, finish = "stop") => ({
  choices: [{ message: { content }, finish_reason: finish }],
});

Deno.test("sends system prompt, chat history and a strict JSON schema", async () => {
  const seen: Request[] = [];
  const model = new GroqModel("key-1", undefined, fakeFetch(200, reply('{"a":1}'), seen));
  const text = await model.generateJson(
    "SYS",
    [{ role: "user", text: "hi" }, { role: "model", text: "Q?" }, { role: "user", text: "A" }],
    outputSchema,
  );
  assertEquals(text, '{"a":1}');
  const req = seen[0];
  assertEquals(req.url, "https://api.groq.com/openai/v1/chat/completions");
  assertEquals(req.headers.get("Authorization"), "Bearer key-1");
  const body = await req.json();
  assertEquals(body.model, DEFAULT_GROQ_MODEL);
  assertEquals(body.messages, [
    { role: "system", content: "SYS" },
    { role: "user", content: "hi" },
    { role: "assistant", content: "Q?" },
    { role: "user", content: "A" },
  ]);
  assertEquals(body.response_format.type, "json_schema");
  assertEquals(body.response_format.json_schema.strict, true);
});

Deno.test("strict schema: objects closed, keywords strict mode rejects removed", () => {
  // deno-lint-ignore no-explicit-any
  const s = strictSchema(outputSchema) as Record<string, any>;
  assertEquals(s.additionalProperties, false);
  assertEquals(s.properties.mistakes.maxItems, undefined);
  assertEquals(s.properties.mistakes.items.additionalProperties, false);
  assertEquals(s.required, ["mistakes", "next_question"]);
  // The shared schema itself is left as it was.
  assertEquals((outputSchema.properties.mistakes as Record<string, unknown>).maxItems, 5);
});

Deno.test("429 means the free limit is used up for now", async () => {
  const model = new GroqModel("k", undefined, fakeFetch(429, { error: { message: "rate limit" } }));
  await assertRejects(() => model.generateJson("s", [{ role: "user", text: "x" }], {}), AiQuotaExceeded);
});

Deno.test("other HTTP errors are thrown", async () => {
  const model = new GroqModel("k", undefined, fakeFetch(500, { error: { message: "boom" } }));
  await assertRejects(() => model.generateJson("s", [{ role: "user", text: "x" }], {}), Error, "500");
});

Deno.test("an empty answer counts as blocked", async () => {
  const model = new GroqModel("k", undefined, fakeFetch(200, reply(null, "content_filter")));
  await assertRejects(() => model.generateJson("s", [{ role: "user", text: "x" }], {}), AiBlocked);
});
