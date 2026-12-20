# Supabase backend

Project: `aienglish` (ref `ykujgdbnkhesqihiyyad`, region eu-west-1).

## Migrations

Every database change is a file in `supabase/migrations/`, named
`<YYYYMMDDHHMMSS>_<snake_case_name>.sql`. Never change the schema only in the dashboard.

Apply a migration with the Supabase CLI (`supabase db push`) or, as done so far,
through the Supabase MCP `apply_migration` tool using the same SQL and name.

Applied so far: `initial_schema`, `seed_positions`, `table_grants` (2026-12-19),
`sync_cursor`, `sync_keep_newest` (2026-12-20), `interview_quota` (2026-12-20).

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
per interview. Both live in `interview_starts` and `usage_daily`, which the app can
read but never write.

The Supabase security advisor warns that signed-in users can call these two
SECURITY DEFINER functions. That is intended: the Edge Function calls them with the
user's own token, and a user calling them directly can only use up their own limit.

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
and the Gemini API key (`GEMINI_API_KEY`) live only in Supabase (project settings / Edge Function secrets).
