# AIEnglish

An AI job-interview trainer for practising spoken English. Pick a position and your English level, answer the AI interviewer out loud, and get your mistakes marked during the conversation plus a full review at the end. Mistakes and new words go into an offline practice list.

> Status: early development (v0.x). Android first.

## Features (planned for v1)

- Sign in with email or Google (Supabase Auth)
- Voice interview: 6–8 questions, interviewer speaks and shows text, you answer by voice (on-device speech recognition)
- ⚠ markers on phrases with mistakes during the interview, full review afterwards
- Offline-first: history, mistakes and words are stored locally (SQLite / drift) and synced to Supabase when online
- Offline practice of mistakes and vocabulary
- Daily interview limit to keep AI costs under control

## Tech stack

- Flutter 3.47 / Dart 3.13, Riverpod, go_router, drift
- Supabase: Postgres with RLS, Auth, Edge Functions
- Claude (Anthropic) called only from a Supabase Edge Function — no API keys in the app
- GitHub Actions CI: `flutter analyze` + `flutter test`

## Getting started

```powershell
flutter pub get
flutter run
```

## Backend

Supabase (project setup and migrations will live in `supabase/`). Coming in a later milestone.

## Docs

- Design: [docs/superpowers/specs/2026-12-19-ai-interview-trainer-design.md](docs/superpowers/specs/2026-12-19-ai-interview-trainer-design.md) (Ukrainian)
- Plans: [docs/superpowers/plans/](docs/superpowers/plans/)
- Changes: [CHANGELOG.md](CHANGELOG.md)
