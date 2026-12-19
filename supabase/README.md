# Supabase backend

Project: `aienglish` (ref `ykujgdbnkhesqihiyyad`, region eu-west-1).

## Migrations

Every database change is a file in `supabase/migrations/`, named
`<YYYYMMDDHHMMSS>_<snake_case_name>.sql`. Never change the schema only in the dashboard.

Apply a migration with the Supabase CLI (`supabase db push`) or, as done so far,
through the Supabase MCP `apply_migration` tool using the same SQL and name.

Applied so far (2026-12-19): `initial_schema`, `seed_positions`, `table_grants`.

Note: this project does not grant table privileges to `anon` / `authenticated`
automatically. Every new table needs an explicit `grant` in its migration,
otherwise the app gets "permission denied" even when RLS would allow the row.

## Checks

`supabase/tests/rls_check.sql` checks Row Level Security: one user cannot see or
change another user's rows, and users cannot write their own daily usage counter.
It runs inside a transaction and ends with `rollback`, so it leaves nothing behind.
Every check raises an exception if it fails.

## Secrets

Only the project URL and the publishable key are in the app
(`lib/config/supabase_config.dart`). The `service_role` key, the database password
and the Anthropic key live only in Supabase (project settings / Edge Function secrets).
