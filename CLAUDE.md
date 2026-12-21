# AIEnglish — правила проєкту

Загальні правила — у `C:\cloud_code\CLAUDE.md`. Тут лише те, що стосується цього проєкту.

## Що це
AI-тренажер співбесід англійською на Flutter. Людина вибирає посаду й рівень, відповідає AI-інтерв'юеру голосом, отримує позначки помилок і розбір. Offline-first: дані спершу на телефоні, потім синхронізуються із Supabase.

- Дизайн (погоджений): `docs/superpowers/specs/2026-12-19-ai-interview-trainer-design.md`
- Плани: `docs/superpowers/plans/`

## Ключові рішення
- Перша версія лише Android.
- Riverpod, go_router, drift (SQLite).
- Мова екранів — українська через gen-l10n (`lib/l10n/app_uk.arb`); рядки інтерфейсу не пишемо прямо в коді віджетів.
- AI: Groq (безкоштовний план, модель `openai/gpt-oss-120b`; рішення Alex 2026-12-21, бо ключ Gemini видавав «prepayment credits are depleted»). Gemini лишився запасним у коді. Лише через Supabase Edge Function і за інтерфейсом `AiModel`, щоб провайдера можна було замінити. Ключ — тільки в секретах Supabase (`GROQ_API_KEY`; запасний `GEMINI_API_KEY`).
- Новий окремий проєкт Supabase (не Джин). Зміни бази — лише файлами міграцій у `supabase/migrations/`.
- Усі дати в базі — UTC. Кожен запис має UUID, `updatedAt`, `isDirty`.

## Git і GitHub (виняток із загального правила)
- Alex дозволив у цьому проєкті git, коміти й push на GitHub, разом і з поясненнями: Alex вчиться git/GitHub.
- Репозиторій: https://github.com/gudymsasha-lgtm/AIEnglish
- Схема гілок — GitHub Flow: `main` завжди робоча; на кожен крок плану — гілка `feature/<назва>`; pull request з CI; Merge натискає Alex.
- Повідомлення комітів англійською.

## Мова
- Спілкування з Alex і цей файл — українською. `README.md` — англійською.
