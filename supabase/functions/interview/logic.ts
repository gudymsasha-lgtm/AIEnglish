// Pure logic of the `interview` Edge Function: no network, no SDK.
// Checks the request, builds the prompt, and reads the model's JSON answer.

export const LEVELS = ["A1", "A2", "B1", "B2", "C1"] as const;
export type Level = typeof LEVELS[number];

/** The interviewer may finish after this many questions. */
export const MIN_QUESTIONS = 6;
/** The interview always ends after this many questions. */
export const MAX_QUESTIONS = 8;
export const MAX_ANSWER_LENGTH = 2000;
const MAX_QUESTION_LENGTH = 1000;
const MAX_MISTAKES = 5;
/** At most this many new words in a summary. */
export const MAX_WORDS = 8;

export interface QaPair {
  question: string;
  answer: string;
}

export interface StartRequest {
  action: "start";
  interviewId: string;
  positionId: string;
  level: Level;
}

export interface NextRequest {
  action: "next";
  interviewId: string;
  positionId: string;
  level: Level;
  /** Every question asked so far with its answer; the last one is the newest answer. */
  turns: QaPair[];
}

export interface SummaryRequest {
  action: "summary";
  interviewId: string;
  positionId: string;
  level: Level;
  /** The whole conversation: every question with its answer. */
  turns: QaPair[];
}

export type InterviewRequest = StartRequest | NextRequest | SummaryRequest;

export interface SummaryWord {
  word: string;
  translation: string;
  example: string;
}

export interface SummaryResult {
  score: number;
  feedback: string;
  words: SummaryWord[];
}

export interface Mistake {
  original: string;
  corrected: string;
  explanation: string;
}

export interface NextResult {
  mistakes: Mistake[];
  nextQuestion: string | null;
  done: boolean;
}

export interface ChatMessage {
  role: "user" | "model";
  text: string;
}

/** The phone sent something we cannot use (HTTP 400). */
export class BadRequest extends Error {
  override name = "BadRequest";
}

/** The model's answer does not follow the rules (HTTP 502). */
export class BadModelOutput extends Error {
  override name = "BadModelOutput";
}

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const POSITION_ID = /^[a-z0-9_]{1,64}$/;

function isObject(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

export function parseRequest(body: unknown): InterviewRequest {
  if (!isObject(body)) throw new BadRequest("body must be an object");
  const { action, interviewId, positionId, level } = body;
  if (action !== "start" && action !== "next" && action !== "summary") throw new BadRequest("unknown action");
  if (typeof interviewId !== "string" || !UUID.test(interviewId)) {
    throw new BadRequest("interviewId must be a UUID");
  }
  if (typeof positionId !== "string" || !POSITION_ID.test(positionId)) {
    throw new BadRequest("bad positionId");
  }
  if (typeof level !== "string" || !(LEVELS as readonly string[]).includes(level)) {
    throw new BadRequest("bad level");
  }
  const common = { interviewId, positionId, level: level as Level };
  if (action === "start") return { action, ...common };

  const turns = body.turns;
  if (!Array.isArray(turns) || turns.length < 1 || turns.length > MAX_QUESTIONS) {
    throw new BadRequest(`turns must have 1..${MAX_QUESTIONS} items`);
  }
  const clean = turns.map((turn): QaPair => {
    if (!isObject(turn) || typeof turn.question !== "string" || typeof turn.answer !== "string") {
      throw new BadRequest("each turn needs a question and an answer");
    }
    const question = turn.question.trim();
    const answer = turn.answer.trim();
    if (question.length === 0 || question.length > MAX_QUESTION_LENGTH) {
      throw new BadRequest("bad question");
    }
    if (answer.length === 0 || answer.length > MAX_ANSWER_LENGTH) {
      throw new BadRequest("bad answer");
    }
    return { question, answer };
  });
  return { action, ...common, turns: clean };
}

const LEVEL_HINTS: Record<Level, string> = {
  A1: "the simplest possible questions: very short sentences, basic everyday words, present simple, one thing at a time",
  A2: "very simple, short questions with everyday words",
  B1: "clear questions with common words, one idea per question",
  B2: "natural questions of normal interview difficulty",
  C1: "demanding questions, including follow-ups and hypothetical situations",
};

export function buildSystemPrompt(positionTitleEn: string, level: Level): string {
  return [
    `You are a friendly job interviewer. The candidate is applying for the position: ${positionTitleEn}.`,
    `The candidate practises spoken English at level ${level}: ask ${LEVEL_HINTS[level]}.`,
    `The interview has ${MIN_QUESTIONS} to ${MAX_QUESTIONS} questions. Ask exactly one question at a time,`,
    `in English, in one or two short sentences, as a real interviewer for this position would.`,
    `Build on what the candidate said. Do not repeat questions.`,
    "",
    "The candidate's answers come from speech recognition on a phone.",
    "For the newest answer only, list real English mistakes: grammar, wrong word, word order.",
    "Ignore punctuation, capital letters and small recognition slips. If the answer is fine, return no mistakes.",
    "For each mistake give the original fragment as spoken, the corrected fragment,",
    "and a short, simple explanation in Ukrainian (one sentence).",
    "",
    `When ${MIN_QUESTIONS} or more questions have been asked and the interview feels complete,`,
    "set next_question to null. Otherwise next_question is your next question.",
    "Reply only with JSON that matches the given schema.",
  ].join("\n");
}

const START_MESSAGE =
  "Start the interview: greet the candidate in one short sentence and ask the first question. " +
  "There is no answer yet, so return an empty mistakes list.";

export function buildMessages(req: StartRequest | NextRequest): ChatMessage[] {
  const messages: ChatMessage[] = [{ role: "user", text: START_MESSAGE }];
  if (req.action === "start") return messages;

  req.turns.forEach((turn, i) => {
    messages.push({ role: "model", text: turn.question });
    const isNewest = i === req.turns.length - 1;
    messages.push({
      role: "user",
      text: isNewest
        ? `Candidate's answer to question ${i + 1} of at most ${MAX_QUESTIONS}:\n${turn.answer}\n\n` +
          "Find the English mistakes in this answer and give the next question (or null if the interview is complete)."
        : turn.answer,
    });
  });
  return messages;
}

export const outputSchema = {
  type: "object",
  properties: {
    mistakes: {
      type: "array",
      maxItems: 5,
      items: {
        type: "object",
        properties: {
          original: { type: "string", description: "The wrong fragment, as the candidate said it." },
          corrected: { type: "string", description: "The corrected fragment." },
          explanation: { type: "string", description: "One short sentence in Ukrainian." },
        },
        required: ["original", "corrected", "explanation"],
      },
    },
    next_question: {
      type: ["string", "null"],
      description: "The next interview question, or null when the interview is complete.",
    },
  },
  required: ["mistakes", "next_question"],
};

interface RawOutput {
  mistakes: Mistake[];
  nextQuestion: string | null;
}

function readOutput(text: string): RawOutput {
  const json = text.trim().replace(/^```(?:json)?\s*/i, "").replace(/\s*```$/, "");
  let data: unknown;
  try {
    data = JSON.parse(json);
  } catch {
    throw new BadModelOutput("not JSON");
  }
  if (!isObject(data) || !Array.isArray(data.mistakes)) throw new BadModelOutput("no mistakes list");
  const next = data.next_question;
  if (next !== null && typeof next !== "string") throw new BadModelOutput("bad next_question");

  const mistakes = data.mistakes.map((m): Mistake => {
    if (
      !isObject(m) || typeof m.original !== "string" || typeof m.corrected !== "string" ||
      typeof m.explanation !== "string"
    ) {
      throw new BadModelOutput("bad mistake");
    }
    return { original: m.original.trim(), corrected: m.corrected.trim(), explanation: m.explanation.trim() };
  }).filter((m) => m.original !== "" && m.corrected !== "" && m.original !== m.corrected)
    .slice(0, MAX_MISTAKES);

  const question = typeof next === "string" ? next.trim() : "";
  // The phone sends questions back on the next call, where longer ones are refused.
  if (question.length > MAX_QUESTION_LENGTH) throw new BadModelOutput("question too long");
  return { mistakes, nextQuestion: question === "" ? null : question };
}

/** Reads the model's answer to the start message: the first question. */
export function interpretStartOutput(text: string): string {
  const { nextQuestion } = readOutput(text);
  if (nextQuestion === null) throw new BadModelOutput("no first question");
  return nextQuestion;
}

/** Reads the model's answer after the candidate answered question number `questionsAsked`. */
export function interpretModelOutput(text: string, questionsAsked: number): NextResult {
  const { mistakes, nextQuestion } = readOutput(text);
  if (questionsAsked >= MAX_QUESTIONS) return { mistakes, nextQuestion: null, done: true };
  if (nextQuestion === null) {
    if (questionsAsked >= MIN_QUESTIONS) return { mistakes, nextQuestion: null, done: true };
    throw new BadModelOutput(`ended after only ${questionsAsked} questions`);
  }
  return { mistakes, nextQuestion, done: false };
}

export function buildSummaryPrompt(positionTitleEn: string, level: Level): string {
  return [
    `You are an examiner of spoken English. The candidate just had a job interview for the position: ${positionTitleEn}.`,
    `The candidate's English level is ${level}.`,
    "The answers come from speech recognition on a phone: ignore punctuation, capital letters and small recognition slips.",
    "",
    "Give:",
    `- score: an integer from 1 to 10 for the candidate's English in this interview, judged for level ${level};`,
    "- feedback: 2 or 3 simple sentences in Ukrainian: what went well, and the one most important thing to improve;",
    `- words: 5 to ${MAX_WORDS} useful English words or short phrases for this position and level that the candidate`,
    "  used wrongly or could have used. For each: a Ukrainian translation and a short English example sentence for an interview.",
    "Reply only with JSON that matches the given schema.",
  ].join("\n");
}

export function buildSummaryMessages(req: SummaryRequest): ChatMessage[] {
  const conversation = req.turns
    .map((turn, i) => `Question ${i + 1}: ${turn.question}\nAnswer ${i + 1}: ${turn.answer}`)
    .join("\n\n");
  return [{ role: "user", text: `The interview:\n\n${conversation}\n\nWrite the summary.` }];
}

export const summarySchema = {
  type: "object",
  properties: {
    score: { type: "integer", description: "1 to 10." },
    feedback: { type: "string", description: "2 or 3 simple sentences in Ukrainian." },
    words: {
      type: "array",
      maxItems: MAX_WORDS,
      items: {
        type: "object",
        properties: {
          word: { type: "string", description: "An English word or short phrase." },
          translation: { type: "string", description: "Ukrainian translation." },
          example: { type: "string", description: "A short English example sentence." },
        },
        required: ["word", "translation", "example"],
      },
    },
  },
  required: ["score", "feedback", "words"],
};

/** Reads the model's summary; fixes what can be fixed, refuses the rest. */
export function interpretSummaryOutput(text: string): SummaryResult {
  const json = text.trim().replace(/^```(?:json)?\s*/i, "").replace(/\s*```$/, "");
  let data: unknown;
  try {
    data = JSON.parse(json);
  } catch {
    throw new BadModelOutput("not JSON");
  }
  if (!isObject(data)) throw new BadModelOutput("not an object");
  const { score, feedback, words } = data;
  if (typeof score !== "number" || !Number.isFinite(score)) throw new BadModelOutput("bad score");
  if (typeof feedback !== "string" || feedback.trim() === "") throw new BadModelOutput("no feedback");
  if (!Array.isArray(words)) throw new BadModelOutput("no words list");
  const clean = words.map((w): SummaryWord => {
    if (!isObject(w) || typeof w.word !== "string" || typeof w.translation !== "string" ||
      typeof w.example !== "string") {
      throw new BadModelOutput("bad word");
    }
    return { word: w.word.trim(), translation: w.translation.trim(), example: w.example.trim() };
  }).filter((w) => w.word !== "" && w.translation !== "").slice(0, MAX_WORDS);
  return {
    score: Math.min(10, Math.max(1, Math.round(score))),
    feedback: feedback.trim(),
    words: clean,
  };
}
