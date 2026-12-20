// The AI provider is a swappable part: the handler only knows this interface.
// Today the implementation is Gemini (gemini_model.ts). To move to another provider,
// add a file with another AiModel and use it in index.ts.

import type { ChatMessage } from "./logic.ts";

export interface AiModel {
  /** Returns the model's raw text, which must be JSON matching `schema`. */
  generateJson(system: string, messages: ChatMessage[], schema: object): Promise<string>;
}

/** The provider refused to answer (safety filter) or returned no text. */
export class AiBlocked extends Error {
  override name = "AiBlocked";
}

/** The provider's free limit (or rate limit) is used up for now. */
export class AiQuotaExceeded extends Error {
  override name = "AiQuotaExceeded";
}
