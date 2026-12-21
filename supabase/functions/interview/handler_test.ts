import { assertEquals } from "@std/assert";
import { AiBlocked, type AiModel, AiQuotaExceeded } from "./ai_model.ts";
import { type Backend, BackendError, createHandler } from "./handler.ts";
import { type ChatMessage, summarySchema } from "./logic.ts";

const id = "5e7c0000-0000-4000-8000-000000000001";

class FakeBackend implements Backend {
  calls: string[] = [];
  beginError: string | null = null;
  countError: string | null = null;
  remaining = 2;
  title: string | null = "Flutter developer";

  beginInterview(interviewId: string): Promise<number> {
    this.calls.push(`begin:${interviewId}`);
    if (this.beginError) return Promise.reject(new BackendError(this.beginError));
    return Promise.resolve(this.remaining);
  }
  refundAiCall(interviewId: string): Promise<void> {
    this.calls.push(`refund:${interviewId}`);
    return Promise.resolve();
  }
  countAiCall(interviewId: string): Promise<void> {
    this.calls.push(`count:${interviewId}`);
    if (this.countError) return Promise.reject(new BackendError(this.countError));
    return Promise.resolve();
  }
  positionTitleEn(positionId: string): Promise<string | null> {
    this.calls.push(`position:${positionId}`);
    return Promise.resolve(this.title);
  }
}

class FakeModel implements AiModel {
  reply: string | Error = '{"mistakes": [], "next_question": "Tell me about yourself."}';
  lastSystem = "";
  lastMessages: ChatMessage[] = [];
  lastSchema: object = {};
  generateJson(system: string, messages: ChatMessage[], schema: object): Promise<string> {
    this.lastSystem = system;
    this.lastMessages = messages;
    this.lastSchema = schema;
    return this.reply instanceof Error ? Promise.reject(this.reply) : Promise.resolve(this.reply);
  }
}

function setup() {
  const backend = new FakeBackend();
  const model = new FakeModel();
  const seenAuth: string[] = [];
  const handler = createHandler((auth) => {
    seenAuth.push(auth);
    return backend;
  }, model);
  return { backend, model, handler, seenAuth };
}

function post(body: unknown, auth: string | null = "Bearer user-token"): Request {
  const headers: Record<string, string> = { "Content-Type": "application/json" };
  if (auth) headers.Authorization = auth;
  return new Request("http://localhost/interview", {
    method: "POST",
    headers,
    body: typeof body === "string" ? body : JSON.stringify(body),
  });
}

const start = { action: "start", interviewId: id, positionId: "flutter_dev", level: "B1" };
const next = {
  action: "next",
  interviewId: id,
  positionId: "flutter_dev",
  level: "B1",
  turns: [{ question: "Tell me about yourself.", answer: "I am work as developer since 3 years." }],
};

Deno.test("start: counts the interview, then asks the first question", async () => {
  const { backend, model, handler, seenAuth } = setup();
  const res = await handler(post(start));
  assertEquals(res.status, 200);
  assertEquals(await res.json(), { question: "Tell me about yourself.", remainingToday: 2 });
  assertEquals(backend.calls, ["position:flutter_dev", `begin:${id}`, `count:${id}`]);
  assertEquals(seenAuth, ["Bearer user-token"]);
  assertEquals(model.lastMessages.length, 1);
});

Deno.test("next: returns mistakes and the next question", async () => {
  const { backend, model, handler } = setup();
  model.reply = JSON.stringify({
    mistakes: [{ original: "I am work", corrected: "I work", explanation: "Зайве am." }],
    next_question: "Why Flutter?",
  });
  const res = await handler(post(next));
  assertEquals(res.status, 200);
  assertEquals(await res.json(), {
    mistakes: [{ original: "I am work", corrected: "I work", explanation: "Зайве am." }],
    nextQuestion: "Why Flutter?",
    done: false,
  });
  assertEquals(backend.calls, ["position:flutter_dev", `count:${id}`]);
});

Deno.test("no Authorization header is 401 and touches nothing", async () => {
  const { backend, handler } = setup();
  const res = await handler(post(start, null));
  assertEquals(res.status, 401);
  assertEquals(backend.calls, []);
});

Deno.test("only POST is allowed", async () => {
  const { handler } = setup();
  const res = await handler(new Request("http://localhost/interview", { method: "GET" }));
  assertEquals(res.status, 405);
});

Deno.test("bad JSON or bad fields are 400 bad_request", async () => {
  const { backend, handler } = setup();
  for (const body of ["{not json", { ...start, level: "Z9" }]) {
    const res = await handler(post(body));
    assertEquals(res.status, 400);
    assertEquals(await res.json(), { error: "bad_request" });
  }
  assertEquals(backend.calls, []);
});

Deno.test("unknown position is 400 and does not use up a daily start", async () => {
  const { backend, model, handler } = setup();
  backend.title = null;
  const res = await handler(post(start));
  assertEquals(res.status, 400);
  assertEquals(model.lastMessages, []);
  assertEquals(backend.calls, ["position:flutter_dev"]);
});

Deno.test("a busy AI (rate limit) gives the AI call back", async () => {
  const { backend, model, handler } = setup();
  model.reply = new AiQuotaExceeded("429");
  const res = await handler(post(next));
  assertEquals(res.status, 502);
  assertEquals(backend.calls, ["position:flutter_dev", `count:${id}`, `refund:${id}`]);
});

Deno.test("a broken AI answer still counts as an AI call", async () => {
  const { backend, model, handler } = setup();
  model.reply = "not json";
  await handler(post(next));
  assertEquals(backend.calls.includes(`refund:${id}`), false);
});

Deno.test("daily limit is 429 and the model is not called", async () => {
  const { backend, model, handler } = setup();
  backend.beginError = "daily_limit_reached";
  const res = await handler(post(start));
  assertEquals(res.status, 429);
  assertEquals(await res.json(), { error: "daily_limit_reached" });
  assertEquals(model.lastMessages, []);
});

Deno.test("quota refusals map to their status codes", async () => {
  const cases: [string, "begin" | "count", number, string][] = [
    ["not_started", "count", 409, "not_started"],
    ["too_many_calls", "count", 409, "too_many_calls"],
    ["not_your_interview", "begin", 409, "not_allowed"],
    ["not_signed_in", "begin", 401, "unauthorized"],
    ["something else", "begin", 500, "server_error"],
  ];
  for (const [code, where, status, error] of cases) {
    const { backend, handler } = setup();
    if (where === "begin") backend.beginError = code;
    else backend.countError = code;
    const res = await handler(post(where === "begin" ? start : next));
    assertEquals(res.status, status, code);
    assertEquals(await res.json(), { error }, code);
  }
});

Deno.test("model trouble is 502 ai_unavailable", async () => {
  const failures: (string | Error)[] = [
    "not json at all",
    '{"mistakes": [], "next_question": null}', // ends after 1 question
    new AiBlocked("safety"),
    new AiQuotaExceeded("429"),
    new Error("network down"),
  ];
  for (const reply of failures) {
    const { model, handler } = setup();
    model.reply = reply;
    const res = await handler(post(next));
    assertEquals(res.status, 502, String(reply));
    assertEquals(await res.json(), { error: "ai_unavailable" });
  }
});

Deno.test("a caller who is not signed in (database says permission denied) gets 401", async () => {
  const { backend, handler } = setup();
  backend.beginError = "permission denied for function begin_interview";
  const res = await handler(post({ action: "start", interviewId: id, positionId: "flutter_dev", level: "B1" }));
  assertEquals(res.status, 401);
});

Deno.test("any AI provider failure (e.g. billing 402) gives the AI call back", async () => {
  const { backend, model, handler } = setup();
  model.reply = new Error("402 prepayment credits are depleted");
  const res = await handler(post({ action: "start", interviewId: id, positionId: "flutter_dev", level: "B1" }));
  assertEquals(res.status, 502);
  assertEquals(backend.calls.includes(`refund:${id}`), true);
});

const summary = { ...next, action: "summary" };
const summaryReply = JSON.stringify({
  score: 7,
  feedback: "Добре розповідаєш про досвід. Попрацюй над часами.",
  words: [{ word: "deadline", translation: "термін", example: "I always meet deadlines." }],
});

Deno.test("summary returns 200 with the summary and counts one AI call", async () => {
  const { backend, model, handler } = setup();
  model.reply = summaryReply;
  const res = await handler(post(summary));
  assertEquals(res.status, 200);
  assertEquals(await res.json(), JSON.parse(summaryReply));
  assertEquals(backend.calls, ["position:flutter_dev", `count:${id}`]);
});

Deno.test("summary uses the summary schema", async () => {
  const { model, handler } = setup();
  model.reply = summaryReply;
  await handler(post(summary));
  assertEquals(model.lastSchema, summarySchema);
});

Deno.test("summary with a failing model refunds the call and returns 502", async () => {
  const { backend, model, handler } = setup();
  model.reply = new AiQuotaExceeded("busy");
  const res = await handler(post(summary));
  assertEquals(res.status, 502);
  assertEquals(backend.calls.at(-1), `refund:${id}`);
});
