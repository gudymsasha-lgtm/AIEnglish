// HTTP layer of the `interview` Edge Function. The database and the AI model come in
// from outside (index.ts), so this file can be tested with fakes.
//
// POST, with the user's own token in Authorization.
//   start → 200 {question, remainingToday}
//   next    → 200 {mistakes, nextQuestion, done}
//   summary → 200 {score, feedback, words}
// Errors: 400 bad_request, 401 unauthorized, 405, 409 not_started | too_many_calls |
// not_allowed, 429 daily_limit_reached, 502 ai_unavailable, 500 server_error.

import type { AiModel } from "./ai_model.ts";
import {
  BadModelOutput,
  BadRequest,
  buildMessages,
  buildSummaryMessages,
  buildSummaryPrompt,
  buildSystemPrompt,
  interpretModelOutput,
  interpretStartOutput,
  interpretSummaryOutput,
  outputSchema,
  parseRequest,
  summarySchema,
} from "./logic.ts";

/** What the handler needs from the database, acting as the signed-in user. */
export interface Backend {
  /** `begin_interview`: returns starts left today. */
  beginInterview(interviewId: string): Promise<number>;
  /** `count_ai_call`. */
  countAiCall(interviewId: string): Promise<void>;
  /** `refund_ai_call`: gives back a call the AI service could not serve. */
  refundAiCall(interviewId: string): Promise<void>;
  /** English title of the position, or null if there is no such position. */
  positionTitleEn(positionId: string): Promise<string | null>;
}

/** A refusal from the database functions; `code` is the exception message. */
export class BackendError extends Error {
  constructor(readonly code: string) {
    super(code);
    this.name = "BackendError";
  }
}

const BACKEND_ERRORS: Record<string, [number, string]> = {
  daily_limit_reached: [429, "daily_limit_reached"],
  not_started: [409, "not_started"],
  too_many_calls: [409, "too_many_calls"],
  not_your_interview: [409, "not_allowed"],
  not_signed_in: [401, "unauthorized"],
};

function json(status: number, body: unknown): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

export function createHandler(
  backendFor: (authorization: string) => Backend,
  model: AiModel,
): (req: Request) => Promise<Response> {
  return async (req) => {
    if (req.method !== "POST") return json(405, { error: "method_not_allowed" });
    const authorization = req.headers.get("Authorization");
    if (!authorization) return json(401, { error: "unauthorized" });

    let request;
    try {
      request = parseRequest(await req.json());
    } catch (error) {
      if (error instanceof BadRequest || error instanceof SyntaxError) {
        return json(400, { error: "bad_request" });
      }
      throw error;
    }

    const backend = backendFor(authorization);
    let remainingToday = 0;
    let title: string | null;
    try {
      // The position first: a bad one must not use up a daily start.
      title = await backend.positionTitleEn(request.positionId);
      if (title === null) return json(400, { error: "bad_request" });
      if (request.action === "start") remainingToday = await backend.beginInterview(request.interviewId);
      await backend.countAiCall(request.interviewId);
    } catch (error) {
      // Without a user session (only the public key) the database refuses outright.
      const code = error instanceof BackendError && error.code.startsWith("permission denied")
        ? "not_signed_in"
        : error instanceof BackendError ? error.code : "";
      const mapped = BACKEND_ERRORS[code];
      if (mapped) return json(mapped[0], { error: mapped[1] });
      console.error("interview: database error", error);
      return json(500, { error: "server_error" });
    }
    try {
      if (request.action === "summary") {
        const text = await model.generateJson(
          buildSummaryPrompt(title, request.level),
          buildSummaryMessages(request),
          summarySchema,
        );
        return json(200, interpretSummaryOutput(text));
      }
      const text = await model.generateJson(
        buildSystemPrompt(title, request.level),
        buildMessages(request),
        outputSchema,
      );
      if (request.action === "start") {
        return json(200, { question: interpretStartOutput(text), remainingToday });
      }
      return json(200, interpretModelOutput(text, request.turns.length));
    } catch (error) {
      const kind = error instanceof BadModelOutput ? "bad output" : "model error";
      console.error(`interview: ${kind}`, error);
      if (!(error instanceof BadModelOutput)) {
        // The AI service failed (busy, billing, outage): this attempt should not count
        // against the interview. A wrong answer from the model still counts.
        await backend.refundAiCall(request.interviewId).catch((e) => console.error("interview: refund failed", e));
      }
      return json(502, { error: "ai_unavailable" });
    }
  };
}
