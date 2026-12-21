# AIEnglish

An AI job-interview trainer for practising spoken English. Pick a position and your English level, answer the AI interviewer out loud, and get your mistakes marked during the conversation plus a full review at the end. Mistakes and new words go into an offline practice list.

> Status: early development (v0.x). Android first.

## Features (planned for v1)

- Sign in with Google (Supabase Auth)
- Voice interview: 6–8 questions, interviewer speaks and shows text, you answer by voice (on-device speech recognition)
- ⚠ markers on phrases with mistakes during the interview; a summary afterwards (score 1–10, feedback, new words for practice)
- History with date, position, level and mistake count; open any past interview to reread the conversation and mistakes (offline)
- Offline-first: history, mistakes and words are stored locally (SQLite / drift) and synced to Supabase when online
- Offline practice of mistakes and vocabulary as cards: try first, reveal the better phrase, then "I know" or "Again"
- Daily interview limit to keep AI costs under control
- Delete account from the app menu (removes all data on the server and on the phone)

## Tech stack

- Flutter 3.47 / Dart 3.13, Riverpod, go_router, drift
- Supabase: Postgres with RLS, Auth, Edge Functions
- Groq (free plan, `openai/gpt-oss-120b`; swappable, Gemini kept as a fallback) called only from a Supabase Edge Function — no API keys in the app
- GitHub Actions CI: `flutter analyze` + `flutter test`, and `deno test` for the Edge Function

## Getting started

```powershell
flutter pub get
flutter run
```

## Release build

Google Play needs an app bundle signed with your own upload key. The key and its passwords
stay on your computer: never in git, never in a chat. Keep a backup of both in a safe place;
without them you cannot publish updates.

1. Create the key once (outside the project folder):

   ```powershell
   New-Item -ItemType Directory -Force "$env:USERPROFILE\keys"
   & "C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe" -genkeypair -v -keystore "$env:USERPROFILE\keys\aienglish-upload.jks" -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   ```

2. Copy `android/key.properties.example` to `android/key.properties` (it is in `.gitignore`)
   and fill in the path and passwords.
3. Build: `flutter build appbundle --release` → `build/app/outputs/bundle/release/app-release.aab`.
4. Google sign-in in a release build needs the key's SHA-1 fingerprint in Google Cloud Console
   (an Android OAuth client for `com.aienglish.ai_english`). Show it with:

   ```powershell
   & "C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe" -list -v -keystore "$env:USERPROFILE\keys\aienglish-upload.jks" -alias upload
   ```

   With Play App Signing, also add the SHA-1 of the app signing key from
   Play Console → Test and release → App integrity.

Without `android/key.properties` the release build is signed with the debug key (fine for CI
and for trying it on your own phone, not for Google Play).

The launcher icon is drawn by `dart run tool/make_icon.dart`; `docs/play/icon-512.png` is the
512×512 icon for the store page.

## Backend

Supabase: Postgres with Row Level Security and Google sign-in.
Schema changes are migration files in `supabase/migrations/`; see [supabase/README.md](supabase/README.md).

## AI interview

The app never calls the AI itself. It calls the Supabase Edge Function `interview`,
which checks the daily limit in the database (3 interviews per UTC day, counted on the
server), asks the AI model (Groq) for the next question and the mistakes in the last answer
(strict JSON), and returns them. The AI provider sits behind one interface, so it can be
replaced without touching the app. Speech recognition and text-to-speech run on the phone,
also behind interfaces. Details: [supabase/README.md](supabase/README.md).

## Offline-first sync

The local SQLite database (drift) is the source of truth; the app works without a network.

- Every row has a UUID made on the phone, `updatedAt` (UTC) and an `isDirty` flag.
- **Push:** dirty rows are upserted by `id`, parent tables first. A row is marked clean only
  if it did not change while it was being sent.
- **Pull:** rows the server received after the saved cursor. The cursor is the server-side
  `synced_at` set by a trigger, not the phone's clock, so late uploads from another device
  are never skipped.
- **Conflicts:** the newer `updated_at` wins, on the phone and on the server (a trigger skips
  older updates).
- **When:** after sign-in and at start, when the network comes back, when the app returns to
  the screen, and on pull-to-refresh in History. One sync at a time.
- If another account signs in on the same phone, the previous account's local data is removed.

Code: `lib/data/sync/` (`SyncEngine`, `SyncController`), tests in `test/data/`.

## Docs

- Design: [docs/superpowers/specs/2026-12-19-ai-interview-trainer-design.md](docs/superpowers/specs/2026-12-19-ai-interview-trainer-design.md) (Ukrainian)
- Plans: [docs/superpowers/plans/](docs/superpowers/plans/)
- Changes: [CHANGELOG.md](CHANGELOG.md)
