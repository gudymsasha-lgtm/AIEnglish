# Changelog

All notable changes to this project are documented here.

## [0.3.0] - 2026-12-20

### Added
- Sync with Supabase: unsent changes are uploaded and server changes are downloaded after sign-in, at start, when the network comes back, when the app returns to the screen, and on pull-to-refresh in History.
- Conflict rule "the newer change wins", on the phone and on the server.
- Server: `synced_at` (set by the server) for reliable downloads; older updates are skipped.
- Local database schema version 2 (sync state), upgraded automatically.

### Changed
- If another account signs in on the same phone, the previous account's local data is removed.

### Removed
- Email and password sign-in: Google is the only way to sign in.

## [0.2.0] - 2026-12-20

### Added
- Supabase project `aienglish`: tables for positions, profiles, interviews, turns, mistakes, vocabulary and daily usage, all with Row Level Security; 10 starting positions; RLS check script.
- Sign-in: email + password and Google (Supabase Auth); login screen with Ukrainian error messages; screens are available only when signed in; sign-out button.

### Changed
- Starting a new interview marks an unfinished one as `abandoned`.

## [0.1.0] - 2026-12-19

### Added
- Project scaffold (`flutter create`, package `ai_english`).
- Design document and implementation plan 1 (foundation).
- Project docs: README, CLAUDE.md, this changelog.
- GitHub Actions CI: code generation, `flutter analyze`, `flutter test`.
- App shell: Riverpod, go_router, bottom navigation (New interview / History / Practice), Ukrainian UI via gen-l10n.
- Local SQLite database (drift): interviews, interview turns, mistakes, vocabulary; every record has a UUID, `updatedAt` (UTC) and `isDirty` for future sync.
- Interview and practice repositories; History and Practice screens read from them and show empty states.
