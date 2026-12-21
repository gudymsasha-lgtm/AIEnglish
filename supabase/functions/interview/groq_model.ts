// Groq implementation of AiModel (free plan, no card; chosen 2026-12-21 after the
// Gemini key kept answering "prepayment credits are depleted").
// Uses Groq's OpenAI-compatible HTTP API directly, so no extra package is needed.
// The model id can be changed without code: set the GROQ_MODEL secret in Supabase.

import { AiBlocked, type AiModel, AiQuotaExceeded } from "./ai_model.ts";
import type { ChatMessage } from "./logic.ts";

/** Supports strict JSON schema output on Groq. */
export const DEFAULT_GROQ_MODEL = "openai/gpt-oss-120b";
const URL = "https://api.groq.com/openai/v1/chat/completions";

type Json = Record<string, unknown>;

/**
 * Groq's strict mode wants every object closed (`additionalProperties: false`)
 * and rejects some keywords such as `maxItems`; the logic still caps mistakes itself.
 */
export function strictSchema(schema: unknown): unknown {
  if (Array.isArray(schema)) return schema.map(strictSchema);
  if (typeof schema !== "object" || schema === null) return schema;
  const out: Json = {};
  for (const [key, value] of Object.entries(schema as Json)) {
    if (key === "maxItems" || key === "minItems") continue;
    out[key] = strictSchema(value);
  }
  if (out.type === "object") out.additionalProperties = false;
  return out;
}

export class GroqModel implements AiModel {
  constructor(
    private readonly apiKey: string,
    private readonly model: string = DEFAULT_GROQ_MODEL,
    private readonly fetchFn: typeof fetch = fetch,
  ) {}

  async generateJson(system: string, messages: ChatMessage[], schema: object): Promise<string> {
    const response = await this.fetchFn(URL, {
      method: "POST",
      headers: { "Authorization": `Bearer ${this.apiKey}`, "Content-Type": "application/json" },
      body: JSON.stringify({
        model: this.model,
        messages: [
          { role: "system", content: system },
          ...messages.map((m) => ({ role: m.role === "model" ? "assistant" : "user", content: m.text })),
        ],
        response_format: {
          type: "json_schema",
          json_schema: { name: "interview_turn", strict: true, schema: strictSchema(schema) },
        },
        reasoning_effort: "low",
        temperature: 0.7,
      }),
    });

    const body = await response.json().catch(() => ({}));
    if (response.status === 429) throw new AiQuotaExceeded(body?.error?.message ?? "rate limit");
    if (!response.ok) throw new Error(`Groq ${response.status}: ${body?.error?.message ?? "error"}`);

    const choice = body?.choices?.[0];
    const text = choice?.message?.content;
    if (typeof text !== "string" || text.trim() === "") {
      throw new AiBlocked(String(choice?.finish_reason ?? "empty response"));
    }
    return text;
  }
}
