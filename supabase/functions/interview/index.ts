// Supabase Edge Function `interview`: the AI interviewer.
// Secrets (Supabase → Edge Functions → Secrets): GROQ_API_KEY (optional GROQ_MODEL,
// see groq_model.ts). Without GROQ_API_KEY it falls back to GEMINI_API_KEY (optional
// GEMINI_MODEL, see gemini_model.ts). SUPABASE_URL and SUPABASE_ANON_KEY
// are provided by Supabase. The database is used with the caller's own token,
// so Row Level Security and the daily limit apply to that user.

import { createClient } from "@supabase/supabase-js";
import type { AiModel } from "./ai_model.ts";
import { GeminiModel } from "./gemini_model.ts";
import { GroqModel } from "./groq_model.ts";
import { type Backend, BackendError, createHandler } from "./handler.ts";

function env(name: string): string {
  const value = Deno.env.get(name);
  if (!value) throw new Error(`missing environment variable ${name}`);
  return value;
}

const supabaseUrl = env("SUPABASE_URL");
const supabaseKey = Deno.env.get("SUPABASE_ANON_KEY") || env("SUPABASE_PUBLISHABLE_KEY");
const groqKey = Deno.env.get("GROQ_API_KEY");
const model: AiModel = groqKey
  ? new GroqModel(groqKey, Deno.env.get("GROQ_MODEL") || undefined)
  : new GeminiModel(env("GEMINI_API_KEY"), Deno.env.get("GEMINI_MODEL") || undefined);

function backendFor(authorization: string): Backend {
  const db = createClient(supabaseUrl, supabaseKey, {
    global: { headers: { Authorization: authorization } },
    auth: { persistSession: false, autoRefreshToken: false },
  });

  return {
    async beginInterview(interviewId) {
      const { data, error } = await db.rpc("begin_interview", { p_interview_id: interviewId });
      if (error) throw new BackendError(error.message);
      return data as number;
    },
    async countAiCall(interviewId) {
      const { error } = await db.rpc("count_ai_call", { p_interview_id: interviewId });
      if (error) throw new BackendError(error.message);
    },
    async refundAiCall(interviewId) {
      const { error } = await db.rpc("refund_ai_call", { p_interview_id: interviewId });
      if (error) throw new BackendError(error.message);
    },
    async positionTitleEn(positionId) {
      const { data, error } = await db.from("positions").select("title_en")
        .eq("id", positionId).maybeSingle();
      if (error) throw new BackendError(error.message);
      return data?.title_en ?? null;
    },
  };
}

Deno.serve(createHandler(backendFor, model));
