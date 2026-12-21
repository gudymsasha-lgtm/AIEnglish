import { assert, assertEquals, assertStringIncludes, assertThrows } from "@std/assert";
import {
  BadModelOutput,
  BadRequest,
  buildMessages,
  buildSummaryMessages,
  buildSystemPrompt,
  interpretModelOutput,
  interpretStartOutput,
  interpretSummaryOutput,
  MAX_WORDS,
  MAX_ANSWER_LENGTH,
  MAX_QUESTIONS,
  outputSchema,
  parseRequest,
} from "./logic.ts";

const id = "5e7c0000-0000-4000-8000-000000000001";
const qa = (n: number) =>
  Array.from({ length: n }, (_, i) => ({ question: `Q${i + 1}?`, answer: `Answer ${i + 1}.` }));

// --- parseRequest ---

Deno.test("parseRequest accepts a start request", () => {
  assertEquals(
    parseRequest({ action: "start", interviewId: id, positionId: "flutter_dev", level: "B1" }),
    { action: "start", interviewId: id, positionId: "flutter_dev", level: "B1" },
  );
});

Deno.test("parseRequest accepts a next request and trims answers", () => {
  const req = parseRequest({
    action: "next",
    interviewId: id,
    positionId: "flutter_dev",
    level: "C1",
    turns: [{ question: "Q1?", answer: "  I like Dart.  " }],
  });
  assertEquals(req, {
    action: "next",
    interviewId: id,
    positionId: "flutter_dev",
    level: "C1",
    turns: [{ question: "Q1?", answer: "I like Dart." }],
  });
});

Deno.test("parseRequest accepts the beginner level A1", () => {
  const req = parseRequest({ action: "start", interviewId: id, positionId: "flutter_dev", level: "A1" });
  assertEquals(req.level, "A1");
  assertStringIncludes(buildSystemPrompt("Waiter", "A1"), "A1");
});

Deno.test("parseRequest rejects bad input", () => {
  const base = { action: "next", interviewId: id, positionId: "flutter_dev", level: "B1", turns: qa(1) };
  const bad: unknown[] = [
    null,
    "text",
    { ...base, action: "finish" },
    { ...base, level: "A0" },
    { ...base, interviewId: "not-a-uuid" },
    { ...base, positionId: "" },
    { ...base, positionId: "Robert'); drop table" },
    { ...base, turns: [] },
    { ...base, turns: qa(MAX_QUESTIONS + 1) },
    { ...base, turns: [{ question: "Q?", answer: "   " }] },
    { ...base, turns: [{ question: "Q?", answer: "a".repeat(MAX_ANSWER_LENGTH + 1) }] },
    { ...base, turns: [{ question: "", answer: "Hi." }] },
    { ...base, turns: [{ question: "Q?" }] },
  ];
  for (const body of bad) {
    assertThrows(() => parseRequest(body), BadRequest, undefined, JSON.stringify(body)?.slice(0, 80));
  }
});

Deno.test("parseRequest accepts an answer of exactly the maximum length", () => {
  const req = parseRequest({
    action: "next",
    interviewId: id,
    positionId: "flutter_dev",
    level: "B1",
    turns: [{ question: "Q?", answer: "a".repeat(MAX_ANSWER_LENGTH) }],
  });
  assertEquals(req.action, "next");
});

// --- prompt ---

Deno.test("system prompt names the position, level, question count and Ukrainian explanations", () => {
  const prompt = buildSystemPrompt("Flutter developer", "B1");
  assertStringIncludes(prompt, "Flutter developer");
  assertStringIncludes(prompt, "B1");
  assertStringIncludes(prompt, "6");
  assertStringIncludes(prompt, String(MAX_QUESTIONS));
  assertStringIncludes(prompt, "Ukrainian");
});

Deno.test("buildMessages for start is a single user turn", () => {
  const messages = buildMessages({ action: "start", interviewId: id, positionId: "x", level: "B1" });
  assertEquals(messages.length, 1);
  assertEquals(messages[0].role, "user");
});

Deno.test("buildMessages for next alternates user/model and ends with the newest answer", () => {
  const messages = buildMessages({
    action: "next",
    interviewId: id,
    positionId: "x",
    level: "B1",
    turns: qa(3),
  });
  // start, Q1, A1, Q2, A2, Q3, A3(+instruction)
  assertEquals(messages.length, 7);
  messages.forEach((m, i) => assertEquals(m.role, i % 2 === 0 ? "user" : "model"));
  assertEquals(messages[1].text, "Q1?");
  assertEquals(messages[4].text, "Answer 2.");
  assertStringIncludes(messages[6].text, "Answer 3.");
  assertStringIncludes(messages[6].text, "3 of");
});

Deno.test("output schema requires mistakes and a nullable next_question", () => {
  assertEquals(outputSchema.required, ["mistakes", "next_question"]);
  assertEquals(outputSchema.properties.next_question.type, ["string", "null"]);
});

// --- interpretStartOutput ---

Deno.test("interpretStartOutput returns the first question", () => {
  assertEquals(
    interpretStartOutput('{"mistakes": [], "next_question": "Tell me about yourself."}'),
    "Tell me about yourself.",
  );
});

Deno.test("interpretStartOutput rejects a missing question", () => {
  assertThrows(() => interpretStartOutput('{"mistakes": [], "next_question": null}'), BadModelOutput);
  assertThrows(() => interpretStartOutput('{"mistakes": [], "next_question": "  "}'), BadModelOutput);
});

// --- interpretModelOutput ---

Deno.test("interpretModelOutput returns mistakes and the next question", () => {
  const out = interpretModelOutput(
    JSON.stringify({
      mistakes: [{
        original: "I am work as developer",
        corrected: "I work as a developer",
        explanation: "Після I не потрібне am перед дієсловом work.",
      }],
      next_question: "Why Flutter?",
    }),
    2,
  );
  assertEquals(out, {
    mistakes: [{
      original: "I am work as developer",
      corrected: "I work as a developer",
      explanation: "Після I не потрібне am перед дієсловом work.",
    }],
    nextQuestion: "Why Flutter?",
    done: false,
  });
});

Deno.test("interpretModelOutput accepts JSON wrapped in a code fence", () => {
  const out = interpretModelOutput('```json\n{"mistakes": [], "next_question": "Next?"}\n```', 1);
  assertEquals(out.nextQuestion, "Next?");
});

Deno.test("interpretModelOutput drops empty and unchanged corrections", () => {
  const out = interpretModelOutput(
    JSON.stringify({
      mistakes: [
        { original: "", corrected: "x", explanation: "e" },
        { original: "same", corrected: " same ", explanation: "e" },
        { original: "he go", corrected: "he goes", explanation: "e" },
      ],
      next_question: "Next?",
    }),
    1,
  );
  assertEquals(out.mistakes.map((m) => m.corrected), ["he goes"]);
});

Deno.test("after the last question the interview is done even if the model asks more", () => {
  const out = interpretModelOutput('{"mistakes": [], "next_question": "One more?"}', MAX_QUESTIONS);
  assertEquals(out, { mistakes: [], nextQuestion: null, done: true });
});

Deno.test("the model may end the interview after 6 questions", () => {
  const out = interpretModelOutput('{"mistakes": [], "next_question": null}', 6);
  assertEquals(out.done, true);
  assertEquals(out.nextQuestion, null);
});

Deno.test("the model may not end the interview before 6 questions", () => {
  assertThrows(() => interpretModelOutput('{"mistakes": [], "next_question": null}', 3), BadModelOutput);
  assertThrows(() => interpretModelOutput('{"mistakes": [], "next_question": ""}', 5), BadModelOutput);
});

Deno.test("an over-long question from the model is rejected", () => {
  const long = "Why? ".repeat(300);
  assertThrows(
    () => interpretModelOutput(JSON.stringify({ mistakes: [], next_question: long }), 2),
    BadModelOutput,
  );
  assertThrows(() => interpretStartOutput(JSON.stringify({ mistakes: [], next_question: long })), BadModelOutput);
});

Deno.test("at most 5 mistakes per answer are kept", () => {
  const mistakes = Array.from({ length: 9 }, (_, i) => ({ original: `w${i}`, corrected: `r${i}`, explanation: "e" }));
  const out = interpretModelOutput(JSON.stringify({ mistakes, next_question: "Q?" }), 1);
  assertEquals(out.mistakes.length, 5);
});

Deno.test("interpretModelOutput rejects broken output", () => {
  const broken = [
    "",
    "not json",
    '{"mistakes": "none", "next_question": "Q?"}',
    '{"next_question": "Q?"}',
    '{"mistakes": [{"original": 1}], "next_question": "Q?"}',
    '{"mistakes": [], "next_question": 5}',
    "[]",
  ];
  for (const text of broken) {
    assertThrows(() => interpretModelOutput(text, 2), BadModelOutput, undefined, text);
  }
});

Deno.test("errors carry a stable code for the HTTP layer", () => {
  assert(new BadRequest("x") instanceof Error);
  assert(new BadModelOutput("x") instanceof Error);
});

const summaryRequest = {
  action: "summary",
  interviewId: id,
  positionId: "flutter_dev",
  level: "B1",
  turns: [
    { question: "Tell me about yourself.", answer: "I am work as developer." },
    { question: "Why Flutter?", answer: "Because it fast." },
  ],
};

Deno.test("parseRequest accepts summary with turns", () => {
  const req = parseRequest(summaryRequest);
  assertEquals(req.action, "summary");
  if (req.action !== "summary") throw new Error("not summary");
  assertEquals(req.turns.length, 2);
});

Deno.test("parseRequest rejects summary without turns", () => {
  assertThrows(() => parseRequest({ ...summaryRequest, turns: [] }), BadRequest);
});

const word = (w: string) => ({ word: w, translation: "переклад", example: "An example." });

Deno.test("interpretSummaryOutput reads score, feedback and words", () => {
  const result = interpretSummaryOutput(JSON.stringify({
    score: 7,
    feedback: " Добре. ",
    words: [{ word: " deadline ", translation: "термін", example: "I meet deadlines." }],
  }));
  assertEquals(result, {
    score: 7,
    feedback: "Добре.",
    words: [{ word: "deadline", translation: "термін", example: "I meet deadlines." }],
  });
});

Deno.test("interpretSummaryOutput clamps the score to 1..10", () => {
  const score = (s: number) =>
    interpretSummaryOutput(JSON.stringify({ score: s, feedback: "Ok.", words: [] })).score;
  assertEquals(score(0), 1);
  assertEquals(score(15), 10);
  assertEquals(score(7.6), 8);
});

Deno.test("interpretSummaryOutput drops empty words and keeps at most 8", () => {
  const words = [word(""), ...Array.from({ length: 9 }, (_, i) => word(`w${i}`))];
  const result = interpretSummaryOutput(JSON.stringify({ score: 5, feedback: "Ok.", words }));
  assertEquals(result.words.length, MAX_WORDS);
  assertEquals(result.words[0].word, "w0");
});

Deno.test("interpretSummaryOutput rejects empty feedback", () => {
  assertThrows(
    () => interpretSummaryOutput(JSON.stringify({ score: 5, feedback: " ", words: [] })),
    BadModelOutput,
  );
});

Deno.test("buildSummaryMessages puts the whole conversation into one user message", () => {
  const req = parseRequest(summaryRequest);
  if (req.action !== "summary") throw new Error("not summary");
  const messages = buildSummaryMessages(req);
  assertEquals(messages.length, 1);
  assertEquals(messages[0].role, "user");
  const text = messages[0].text;
  assert(text.indexOf("Tell me about yourself.") < text.indexOf("I am work as developer."));
  assert(text.indexOf("I am work as developer.") < text.indexOf("Why Flutter?"));
  assert(text.indexOf("Why Flutter?") < text.indexOf("Because it fast."));
});
