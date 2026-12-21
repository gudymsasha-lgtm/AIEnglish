# Changelog

All notable changes to this project are documented here.

## [0.8.0] - 2026-12-21

### Added
- Delete account: start screen → menu (⋮) → "Видалити акаунт", with a confirmation. Deletes the account and all its data on the server (new Edge Function `delete-account`) and on the phone. Without internet nothing is deleted and the app says so.
- App name "AIEnglish" and a launcher icon (speech bubble on indigo, adaptive icon on Android 8+). `tool/make_icon.dart` draws it; `docs/play/icon-512.png` is the store icon.
- Release signing with your own upload key from `android/key.properties` (not in git); see README "Release build".
- Drafts for Google Play: privacy policy (Ukrainian and English) and store listing with Data safety answers in `docs/play/`.

- Level A1 (beginner) next to A2, B1, B2, C1; the interviewer asks the simplest questions. Server: migration `level_a1`.

### Changed
- Login screen: no title bar; the app name, a short tagline and the standard white "Sign in with Google" button with the Google logo.
- Start screen: the position is chosen from a drop-down list instead of a block of chips.
- Sign out moved into the start screen menu (⋮), next to "Видалити акаунт".

### Fixed
- "Сьогодні лишилось" refreshes when you come back to the app, so it is right after midnight (UTC) without restarting.

## [0.7.0] - 2026-12-21

### Added
- Interview summary: after the interview "Подивитися підсумок" shows a score from 1 to 10, short feedback in Ukrainian (what went well, what to improve) and 5–8 new words with translations.
- The new words go straight to "Повторення → Слова".
- Past interviews get their summary the first time you open them in History; without internet the conversation still opens and the summary waits ("Підсумок з'явиться, коли буде інтернет", with a retry button).
- The history list shows the score, for example "7/10".
- Server: Edge Function action `summary`; new column `interviews.feedback` (synced). Local database schema version 4, upgraded automatically.

## [0.6.0] - 2026-12-21

### Added
- "Повторення" shows one card at a time: first your phrase with a mistake (try to say it correctly), then "Показати відповідь" reveals the better phrase and the explanation.
- "Знаю" removes the card (with "Скасувати" to undo a mistaken tap); "Ще повторю" moves it to the end of the queue.
- A "Слова" section with the same cards for new words (word → translation and example). Words will come from the interview summary in a later version.
- Works without internet; "learned" marks sync to the server like any other change.

## [0.5.0] - 2026-12-21

### Added
- History shows each finished interview with its date and time, the position name in Ukrainian, the level and the number of mistakes ("Без помилок" when there were none).
- Tapping an interview in History opens the whole conversation: questions, answers and the ⚠ marks with the better phrase and explanation. Works without internet.
- The phone keeps a local copy of position names (local database schema version 3, upgraded automatically), refreshed whenever the start screen loads positions.

### Changed
- The AI interviewer now runs on Groq (free plan, `openai/gpt-oss-120b`), because the Gemini key kept failing with "prepayment credits are depleted". Gemini stays as a fallback.

### Fixed
- A failed AI call (any AI service error) no longer uses up one of the interview's 12 calls.
- A call without a signed-in user gets 401 instead of 500.

## [0.4.0] - 2026-12-20

### Added
- Voice interview with an AI interviewer (Google Gemini, free tier) through the Supabase Edge Function `interview`: pick a position and level, the interviewer asks 6–8 questions aloud and as text, you answer by holding the mic.
- A warning mark next to an answer with mistakes; tapping it shows the better phrase and a short explanation in Ukrainian. Mistakes are saved for practice.
- Daily limit of 3 interviews per UTC day, counted by the server; "Today left: N of 3" on the start screen. At most 12 AI calls per interview.
- Every answer is saved on the phone before it is sent; after a network drop "Retry" or "Continue" picks up from the same question.
- Deno tests for the Edge Function, run in CI.

### Fixed
- Release builds now declare the internet permission.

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
