// Google Gemini implementation of AiModel (free tier for now, decided 2026-12-20).
// The model id can be changed without code: set the GEMINI_MODEL secret in Supabase.

import { ApiError, GoogleGenAI, ThinkingLevel } from "@google/genai";
import { AiBlocked, type AiModel, AiQuotaExceeded } from "./ai_model.ts";
import type { ChatMessage } from "./logic.ts";

export const DEFAULT_GEMINI_MODEL = "gemini-3.8-flash";

export class GeminiModel implements AiModel {
  private readonly ai: GoogleGenAI;

  constructor(apiKey: string, private readonly model: string = DEFAULT_GEMINI_MODEL) {
    this.ai = new GoogleGenAI({ apiKey });
  }

  async generateJson(system: string, messages: ChatMessage[], schema: object): Promise<string> {
    let response;
    try {
      response = await this.ai.models.generateContent({
        model: this.model,
        contents: messages.map((m) => ({ role: m.role, parts: [{ text: m.text }] })),
        config: {
          systemInstruction: system,
          responseMimeType: "application/json",
          responseJsonSchema: schema,
          thinkingConfig: { thinkingLevel: ThinkingLevel.LOW },
        },
      });
    } catch (error) {
      if (error instanceof ApiError && error.status === 429) {
        throw new AiQuotaExceeded(error.message);
      }
      throw error;
    }

    const text = response.text;
    if (!text) {
      const reason = response.promptFeedback?.blockReason ??
        response.candidates?.[0]?.finishReason ?? "empty response";
      throw new AiBlocked(String(reason));
    }
    return text;
  }
}
