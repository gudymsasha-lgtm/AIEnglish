# Supabase backend

Project: `aienglish` (ref `ykujgdbnkhesqihiyyad`, region eu-west-1).

## Migrations

Every database change is a file in `supabase/migrations/`, named
`<YYYYMMDDHHMMSS>_<snake_case_name>.sql`. Never change the schema only in the dashboard.

Apply a migration with the Supabase CLI (`supabase db push`) or, as done so far,
through the Supabase MCP `apply_migration` tool using the same SQL and name.

Applied so far: `initial_schema`, `seed_positions`, `table_grants` (2026-12-19),
`sync_cursor`, `sync_keep_newest` (2026-12-20), `interview_quota`, `interview_quota_refund` (2026-12-20).

## Sync cursor

The four user-data tables have `synced_at`: the server time when the latest version
of the row arrived. A trigger sets it on every insert and update and overwrites any
value the app sends. The app pulls "my rows with `synced_at` after my cursor", so a
change uploaded late from another device is never skipped (its `updated_at` comes
from that phone's clock and may be old).

Conflicts: the newer `updated_at` wins. A trigger skips an update whose
`updated_at` is older than the stored one; the phone pulls the newer row next time.

Note: this project does not grant table privileges to `anon` / `authenticated`
automatically. Every new table needs an explicit `grant` in its migration,
otherwise the app gets "permission denied" even when RLS would allow the row.

## Daily limit

The server alone counts interviews: 3 per user per UTC day. `begin_interview(id)`
counts an interview once when it starts (resuming the same id does not count again) and
returns how many starts are left today; `count_ai_call(id)` allows at most 12 AI calls
per interview; `refund_ai_call(id)` gives one back when the AI was only busy (rate
limit), so a busy AI does not use up the interview. They live in `interview_starts` and `usage_daily`, which the app can
read but never write.

The Supabase security advisor warns that signed-in users can call these two
SECURITY DEFINER functions. That is intended: the Edge Function calls them with the
user's own token, and a user calling them directly can only use up their own limit.

## Edge Function `interview`

The AI interviewer lives in `supabase/functions/interview/`. The app never talks to the AI
directly and holds no AI key.

Actions (POST body `action`): `start` (first question, counts the daily start), `next`
(mistakes in the newest answer and the next question), `summary` (after the interview: score
1–10, short feedback in Ukrainian and up to 8 new words; counts as one AI call).

- `logic.ts`: request checks, prompt, JSON schema, reading the model's answer (no network).
- `handler.ts`: HTTP layer and error codes; gets the database and the model from outside.
- `ai_model.ts`: the `AiModel` interface. The provider is a swappable part.
- `groq_model.ts`: Groq (free plan, model `openai/gpt-oss-120b` by default, strict JSON schema). Used when `GROQ_API_KEY` is set.
- `gemini_model.ts`: Google Gemini (model `gemini-3.8-flash` by default). Fallback when there is no `GROQ_API_KEY`.
- `index.ts`: wires it together; uses the database with the caller's own token.

Secrets (Dashboard → Edge Functions → Secrets): `GROQ_API_KEY` (and optional `GROQ_MODEL`),
or as a fallback `GEMINI_API_KEY` (and optional `GEMINI_MODEL`). A failed AI call is given back
to the interview (`refund_ai_call`), so an AI outage does not use up its 12 calls. JWT verification stays on.

Tests: `cd supabase/functions/interview; deno test` (CI runs them too).

Free tier note: Google may use free-tier prompts to improve its products, and the free
limits are shared by all users of the project. Before the app is published for other
people, decide on a paid tier or another provider, or describe this in the privacy policy.

To switch provider: add a file with another `AiModel` and use it in `index.ts`.

## Edge Function `delete-account`

`supabase/functions/delete-account/` deletes the signed-in user (Google Play asks every app
with sign-in for this). POST with the user's own token; the function finds the user from that
token and deletes them with `SUPABASE_SERVICE_ROLE_KEY`, which Supabase gives every function
by itself (it is not in the code or in git). All tables reference `auth.users` with
`on delete cascade`, so the user's interviews, turns, mistakes, words and daily usage go too.
Replies: 200 `{deleted: true}`, 401 (no token or not a signed-in user), 405, 500. JWT verification stays on.

Tests: `cd supabase/functions/delete-account; deno test` (CI runs them too).

## Sign-in

Google only (decided 2026-12-20). In the dashboard: Authentication → Sign In / Providers →
Google on, Email off. The app has no email or password screen.

## Checks

`supabase/tests/rls_check.sql` checks Row Level Security: one user cannot see or
change another user's rows, and users cannot write their own daily usage counter.
It runs inside a transaction and ends with `rollback`, so it leaves nothing behind.
Every check raises an exception if it fails.

`supabase/tests/quota_check.sql` checks the daily limit and the AI call cap the same way
and ends with `quota_check passed`.

## Secrets

Only the project URL and the publishable key are in the app
(`lib/config/supabase_config.dart`). The `service_role` key, the database password
and the AI keys (`GROQ_API_KEY`, `GEMINI_API_KEY`) live only in Supabase (project settings / Edge Function secrets).
