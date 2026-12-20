# AIEnglish — План 4: співбесіда з AI

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Людина вибирає посаду й рівень, бачить «Сьогодні лишилось: N з 3», проходить голосову співбесіду з AI-інтерв'юером (6–8 питань): питання звучить і видно текстом, відповідь голосом (тримай 🎤), біля відповіді з помилкою ⚠ з виправленням. Усе пишеться в локальну базу й синхронізується. Обрив мережі не губить співбесіду: її можна продовжити з того ж питання.

**Architecture:** AI лише на сервері: Supabase Edge Function `interview` (TypeScript, Deno). Модель — **Google Gemini на безкоштовному рівні** (рішення Alex 2026-12-20), відповідь строго за JSON-схемою. Провайдер AI — замінна деталь: інтерфейс `AiModel` в `ai_model.ts` і одна реалізація `gemini_model.ts`; перехід на Groq чи платного провайдера = новий файл реалізації. Функція викликається з JWT людини; ліміт рахує SQL-функція в базі (security definer, `auth.uid()`), тож обійти його з телефона не можна. Чиста логіка функції (перевірка запиту, промпт, розбір відповіді моделі) — в окремому файлі з Deno-тестами. У застосунку: `InterviewApi` (Supabase / фальшивий), `SpeechRecognizer` і `Speaker` за інтерфейсами (заміна на хмарне розпізнавання пізніше без змін решти), `InterviewController` (Riverpod) веде співбесіду й пише кожен крок у drift через `InterviewRepository` / `PracticeRepository`.

**Tech Stack:** Supabase Edge Functions (Deno 2), `npm:@google/genai` (остання версія), `npm:@supabase/supabase-js@2`; Flutter: `speech_to_text` (≈7.4), `flutter_tts` (остання), riverpod, drift.

**Spec:** `docs/superpowers/specs/2026-12-19-ai-interview-trainer-design.md` (розділи 2, 5, 6, 6a)

## Global Constraints

- AI: Google Gemini, безкоштовна модель із поточного списку free tier у Google AI Studio (назву моделі — в одній константі, звірити перед деплоєм). Ключ лише в секретах Supabase (`GEMINI_API_KEY`), ніколи в коді, git чи чаті.
- Перед кодом виклику звірити з актуальною документацією Gemini API: `systemInstruction`, `responseMimeType: 'application/json'` + `responseJsonSchema` (підмножина JSON Schema), обробка блокування відповіді й помилки 429 (вичерпано безкоштовний ліміт → `ai_unavailable`).
- Безкоштовний рівень: Google може використовувати запити для покращення продуктів. Перед публікацією для людей — рішення про платний рівень або згадка в політиці конфіденційності (записано в README).
- Денний ліміт: 3 співбесіди. Зараховується один раз на старті (за `interview_id`); продовження не зараховується; кинута теж зараховується. День — UTC, рахує сервер.
- 6–8 питань (~10 хв). Рівень (A2–C1) задає складність питань. Посада — зі списку `positions` на сервері (назву функція бере з бази, не з телефона).
- Виправлення: ⚠ біля фрази під час розмови; повний розбір — план 5.
- Розпізнавання мови — на телефоні (підхід А) за інтерфейсом `SpeechRecognizer`.
- Тексти інтерфейсу лише через `app_uk.arb`; мова інтерфейсу українська, мова співбесіди англійська.
- Зміни бази — міграції в `supabase/migrations/` + SQL-перевірки в `supabase/tests/`.
- Гілки `feature/<назва>`, PR, Merge робить Alex. Версія `0.4.0+4` наприкінці.

## Що потрібно від Alex до Task 3

- Безкоштовний API-ключ у Google AI Studio (aistudio.google.com → Get API key), без картки. **Ключ не надсилати в чат**: Alex вставляє його сам у Supabase → Edge Functions → Secrets як `GEMINI_API_KEY`.

## Review Focus

1. Ліміт не обходиться: 4-та співбесіда за UTC-день відхиляється; продовження тієї ж співбесіди не рахується вдруге; виклик «наступне питання» без старту відхиляється; на одну співбесіду не більше 12 викликів AI → SQL-тести в Task 1, Deno-тести в Task 2.
2. Обрив мережі посеред співбесіди: відповідь уже записана локально, співбесіда лишається `inProgress`, після «Продовжити» звучить те саме питання → тест у Task 6.
3. Модель повернула зламаний JSON, відмову (`refusal`) чи помилку: людина бачить зрозуміле повідомлення, застосунок не падає, нічого не записано наполовину → Deno-тест у Task 2, тест у Task 6.
4. Розпізнавач нічого не почув або немає дозволу на мікрофон: порожня відповідь не відправляється, видно підказку → тест у Task 6.
5. Межа дня: старт о 23:59 UTC рахується того дня, о 00:00 UTC лічильник новий → SQL-тест у Task 1.

---

### Task 1: Ліміт у базі (міграція)

**Files:** Create `supabase/migrations/20261221090000_interview_quota.sql`, `supabase/tests/quota_check.sql`; Modify `supabase/README.md`.

**Interfaces — Produces:**
- Таблиця `interview_starts(interview_id uuid pk, user_id uuid not null default auth.uid() references auth.users on delete cascade, day date not null, ai_calls int not null default 0, created_at timestamptz not null default now())`; RLS: select свого; insert/update/delete для `authenticated` заборонені (revoke).
- `public.begin_interview(p_interview_id uuid) returns int` — security definer, `search_path = ''`: якщо співбесіда вже почата цим користувачем → повертає залишок без змін; якщо почата іншим → виняток; інакше, якщо сьогодні (UTC) `interviews_started >= 3` → виняток `daily_limit_reached` (errcode `P0001`, message `daily_limit_reached`); інакше вставляє `interview_starts`, збільшує `usage_daily` (upsert), повертає залишок (0..2). Блокування рядка `usage_daily` (`for update`), щоб два старти одночасно не дали 4.
- `public.count_ai_call(p_interview_id uuid) returns void` — виняток `not_started`, якщо співбесіду не почато цим користувачем; `too_many_calls`, якщо `ai_calls >= 12`; інакше `ai_calls + 1`.
- `grant execute` на обидві для `authenticated`.

- [ ] Step 1: `quota_check.sql` (транзакція з rollback, як `rls_check.sql`): 3 старти → залишки 2,1,0; 4-й → `daily_limit_reached`; повторний старт тієї ж співбесіди → без зміни лічильника; `count_ai_call` без старту → `not_started`; 13-й виклик → `too_many_calls`; рядок `usage_daily` за вчора (UTC) не заважає сьогодні; користувач B не бачить `interview_starts` A і не може викликати `count_ai_call` для співбесіди A. Запустити — FAIL (функцій нема).
- [ ] Step 2: міграція, застосувати через MCP `apply_migration` тим самим SQL.
- [ ] Step 3: `quota_check.sql` і `rls_check.sql` — PASS; `get_advisors` security — без нових попереджень.
- [ ] Step 4: гілка `feature/interview-quota`, коміт, PR.

---

### Task 2: Логіка функції `interview` (без мережі) + Deno-тести

**Files:** Create `supabase/functions/interview/logic.ts`, `supabase/functions/interview/logic_test.ts`, `supabase/functions/deno.json` (imports); Modify `.github/workflows/ci.yml` (job `edge-functions`: `denoland/setup-deno@v2`, `deno test supabase/functions`).

**Interfaces — Produces (`logic.ts`, без імпорту SDK):**
- Типи: `StartRequest {action:'start', interviewId, positionId, level}`, `NextRequest {action:'next', interviewId, positionId, level, turns: {question: string, answer: string}[]}` (останній `turn` — щойно дана відповідь).
- `parseRequest(body: unknown): StartRequest | NextRequest` — кидає `BadRequest`: невідома дія, `level` не з `A2|B1|B2|C1`, `interviewId` не UUID, `turns` порожній або > 8, відповідь порожня або > 2000 символів.
- `buildSystemPrompt(positionTitleEn: string, level: Level): string` — інтерв'юер англійською, питання під рівень, 6–8 питань, коротко; помилки — лише граматика/лексика/порядок слів, з поясненням **українською**; дрібниці розпізнавання (розділові знаки, регістр) не рахувати.
- `buildMessages(req): {role, content}[]` — історія як чергування питання/відповіді + інструкція для останньої відповіді.
- `outputSchema` (JSON Schema): `{ mistakes: [{original, corrected, explanation}], next_question: string | null }`.
- `interpretModelOutput(text: string, questionsAsked: number): {mistakes: Mistake[], nextQuestion: string | null, done: boolean}` — кидає `BadModelOutput` на зламаний JSON; `done = true`, якщо `questionsAsked >= 8` (питання моделі тоді ігнорується) або модель повернула `null` при `questionsAsked >= 6`; `null` раніше 6 → `BadModelOutput`. Порожні `original`/`corrected` відкидаються.

- [ ] Step 1: `logic_test.ts`: кожне правило вище — окремий тест (включно з 8-м питанням → `done`, `null` на 3-му → помилка, зламаний JSON → `BadModelOutput`, 2001 символ → `BadRequest`).
- [ ] Step 2: встановити Deno, якщо нема (`winget install DenoLand.Deno`), `deno test supabase/functions` — FAIL.
- [ ] Step 3: реалізувати. Step 4: PASS.
- [ ] Step 5: коміт у гілці `feature/interview-function` (разом із Task 3).

---

### Task 3: Функція `interview` на сервері

**Files:** Create `supabase/functions/interview/index.ts`, `supabase/functions/interview/ai_model.ts` (інтерфейс `AiModel { generateJson(system: string, messages: {role:'user'|'model', text: string}[], schema: object): Promise<string> }`, помилки `AiBlocked`, `AiQuotaExceeded`), `supabase/functions/interview/gemini_model.ts`; Modify `supabase/README.md` (функції, секрет, як деплоїти, як замінити модель).

**Interfaces:**
- Consumes: `logic.ts` (Task 2), `begin_interview`, `count_ai_call` (Task 1).
- Produces HTTP API (`POST`, JWT людини обов'язковий, `verify_jwt` увімкнено):
  - `start` → `200 {question: string, remainingToday: number}`
  - `next` → `200 {mistakes: [{original, corrected, explanation}], nextQuestion: string | null, done: boolean}`
  - помилки: `400 {error:'bad_request'}`, `401`, `429 {error:'daily_limit_reached'}`, `409 {error:'not_started'|'too_many_calls'}`, `502 {error:'ai_unavailable'}` (блокування відповіді, зламана відповідь, вичерпаний безкоштовний ліміт, помилка Gemini).
- Порядок: `parseRequest` → клієнт Supabase з заголовком `Authorization` людини → `start`: `rpc('begin_interview')`; `next`: `rpc('count_ai_call')` → назва посади з `positions` → `AiModel.generateJson` (Gemini: `systemInstruction`, JSON-схема з `logic.ts`, `temperature` помірна) → `interpretModelOutput`. Блокування чи 429 від Gemini → `502 ai_unavailable`. Для `start` перше питання генерує модель тією ж схемою (без помилок).

- [ ] Step 1 (Alex): ключ Gemini у секретах Supabase (див. «Що потрібно від Alex»).
- [ ] Step 2: реалізувати `index.ts`; `deno check`; задеплоїти (MCP `deploy_edge_function`).
- [ ] Step 3: перевірка без телефона: виклик без JWT → 401; з JWT тестового користувача (створити в SQL, як у `rls_check.sql`, видалити після) — `start` повертає питання, `next` з відповіддю «I am work as developer since 3 years» повертає ≥ 1 помилку з поясненням українською. Записати в README час відповіді й кількість токенів (щоб знати, скільки співбесід уміщається в безкоштовний ліміт).
- [ ] Step 4: коміт, push, PR.

---

### Task 4: Клієнт API, посади й залишок ліміту

**Files:** Create `lib/features/interview/interview_api.dart` (інтерфейс + `InterviewApiException`), `lib/features/interview/supabase_interview_api.dart`, `lib/features/interview/positions_repository.dart`; Test `test/features/interview/fake_interview_api.dart`, `test/features/interview/supabase_interview_api_test.dart`.

**Interfaces — Produces:**
- `abstract interface class InterviewApi { Future<StartResult> start({required String interviewId, required String positionId, required String level}); Future<NextResult> next({required String interviewId, required String positionId, required String level, required List<QaPair> turns}); }`
- `StartResult(question, remainingToday)`, `NextResult(mistakes: List<MistakeDraft>, nextQuestion, done)`, `MistakeDraft(original, corrected, explanation)`, `QaPair(question, answer)`.
- `InterviewApiException(code)`, `enum InterviewApiError { dailyLimit, network, aiUnavailable, notAllowed, unknown }`.
- `SupabaseInterviewApi(FunctionsClient)` — `functions.invoke('interview', body: …)`; мапінг статусів і `SocketException` на коди — окрема чиста функція `mapInterviewError(Object error)` з тестами.
- `Position(id, titleUk, titleEn)`; `PositionsRepository(SupabaseClient)`: `Future<List<Position>> fetch()` (за `sort_order`), `Future<int> remainingToday()` (3 − `usage_daily.interviews_started` за сьогодні UTC, або 3, якщо рядка нема). Провайдери Riverpod поряд.

- [ ] Step 1: тести `mapInterviewError` (429 → dailyLimit, 502 → aiUnavailable, 409 → notAllowed, SocketException → network, інше → unknown) і розбору JSON відповідей. Step 2: FAIL. Step 3: реалізувати. Step 4: PASS.
- [ ] Step 5: гілка `feature/interview-client` (разом із Task 5–6).

---

### Task 5: Голос: розпізнавання й озвучення

**Files:** Create `lib/features/interview/voice/speech_recognizer.dart` (інтерфейс), `.../device_speech_recognizer.dart` (`speech_to_text`), `.../speaker.dart` (інтерфейс), `.../device_speaker.dart` (`flutter_tts`); Modify `android/app/src/main/AndroidManifest.xml` (дозвіл `RECORD_AUDIO`, `<queries>` для `android.speech.RecognitionService` і `android.intent.action.TTS_SERVICE` — точно як у README пакетів), `pubspec.yaml`.

**Interfaces — Produces:**
- `abstract interface class SpeechRecognizer { Future<bool> ensureReady(); Future<void> start({required void Function(String partial) onPartial}); Future<String> stop(); }` — `ensureReady` просить дозвіл на мікрофон, `false` якщо нема дозволу або розпізнавання; мова `en-US`; `stop` повертає остаточний текст (може бути порожній).
- `abstract interface class Speaker { Future<void> speak(String text); Future<void> stop(); }` — англійська, `speak` завершується, коли фраза дочитана.
- Провайдери `speechRecognizerProvider`, `speakerProvider` (тести підміняють фальшивими).

- [ ] Step 1: версії пакетів звірити на pub.dev, `flutter pub add speech_to_text flutter_tts`; налаштування Android — за README пакетів.
- [ ] Step 2: `flutter build apk --debug` — Expected: збирається. (Справжній голос перевіряється на телефоні в Task 8; у тестах — фальшиві.)

---

### Task 6: `InterviewController` — хід співбесіди

**Files:** Create `lib/features/interview/interview_controller.dart`; Test `test/features/interview/interview_controller_test.dart`, `test/features/interview/fake_voice.dart`.

**Interfaces:**
- Consumes: `InterviewApi`, `SpeechRecognizer`, `Speaker` (Tasks 4–5); `InterviewRepository` (`startInterview`, `addTurn`, `saveAnswer`, `finishInterview`, `findUnfinished`, `turnsOf`), `PracticeRepository.addMistake`; `SyncController.syncNow` (після кожної відповіді й наприкінці, без очікування).
- Produces: `InterviewState { interviewId, positionId, level, List<TurnView> turns, Phase phase, InterviewApiError? error, bool emptyAnswer }`, `TurnView(question, answer?, mistakes)`, `enum Phase { starting, speaking, waitingForAnswer, listening, sending, finished, failed }`. Методи: `begin({positionId, level})`, `resume(String interviewId)`, `holdMicDown()`, `holdMicUp()`, `retry()`.
- Правила:
  - `begin`: спершу локальний запис (`startInterview` дає id) → `api.start(id)` → `addTurn(question)` → озвучити. Помилка ліміту → локальну співбесіду позначити `abandoned`, фаза `failed` з `dailyLimit`.
  - Відповідь: `stop()` → порожній текст → `emptyAnswer = true`, нічого не відправляти. Інакше `saveAnswer` **до** запиту → `api.next` → для кожної помилки `addMistake` → `done` → `finishInterview` → `finished`; інакше `addTurn(nextQuestion)` → озвучити.
  - Будь-яка помилка мережі/AI: фаза `failed`, співбесіда лишається `inProgress`; `retry()` повторює останній запит із уже збереженою відповіддю.
  - `resume`: питання без відповіді → звучить знову; усі з відповідями (обрив після збереження відповіді) → повторити `next`. `api.start` при продовженні викликається з тим самим id (сервер не рахує вдруге) лише якщо немає жодного питання.

- [ ] Step 1: тести з фальшивими API/голосом і базою в пам'яті: повна співбесіда з 6 питань (питання й відповіді в базі, помилки в `mistakes`, статус `finished`); ліміт → `abandoned` + `dailyLimit`; обрив на 3-й відповіді → відповідь у базі, `inProgress`, `retry` продовжує; `resume` питання без відповіді озвучує його знову; порожня відповідь не відправляється; `aiUnavailable` не падає.
- [ ] Step 2: FAIL. Step 3: реалізувати. Step 4: PASS, analyze чисто.
- [ ] Step 5: коміт, push, PR (Tasks 4–6).

---

### Task 7: Екрани «Нова співбесіда» і «Співбесіда»

**Files:** Modify `lib/features/home/home_screen.dart`, `lib/router.dart` (маршрут `/interview/:id` поза вкладками), `lib/l10n/app_uk.arb`; Create `lib/features/interview/interview_screen.dart`; Test `test/features/home/home_screen_test.dart`, `test/features/interview/interview_screen_test.dart`; Modify `test/test_app.dart` (фальшиві API, голос, посади).

**Що на екранах:**
- «Нова співбесіда»: список посад (`titleUk`), вибір рівня (A2, B1, B2, C1), «Сьогодні лишилось: N з 3», кнопка «Почати» (неактивна, коли 0 або нічого не вибрано). Якщо є незавершена — картка «Продовжити співбесіду» вгорі. Без мережі — «Потрібен інтернет, щоб почати співбесіду» і кнопка «Спробувати ще».
- «Співбесіда»: стрічка питань (зліва) і відповідей (справа); біля відповіді з помилками ⚠, тап → нижній аркуш «Як краще» (`corrected` + `explanation`); велика кнопка 🎤 «Тримай і говори», під час запису видно розпізнаний текст; «Говорить інтерв'юер…» поки звучить питання; помилки — зрозумілий текст + «Спробувати ще»; ліміт — «На сьогодні все: 3 з 3. Повертайся завтра»; кінець — «Співбесіду завершено» і кнопка «До історії» (розбір — план 5).
- Нові рядки `app_uk.arb`: усі тексти вище.

- [ ] Step 1: віджет-тести: вибір посади й рівня → «Почати» → видно перше питання; тримати 🎤 → відповідь і ⚠ → тап показує виправлення; 0 з 3 → «Почати» неактивна; незавершена → картка «Продовжити»; помилка мережі → «Спробувати ще».
- [ ] Step 2: FAIL. Step 3: реалізувати. Step 4: PASS, analyze чисто.

---

### Task 8: Версія 0.4.0 і перевірка на телефоні

- [ ] Step 1: `0.4.0+4`, `CHANGELOG.md`, README (розділ AI interview: функція, ліміт, ціна з Task 3).
- [ ] Step 2: гілка `feature/interview-screens`, коміт, PR (Tasks 7–8).
- [ ] Step 3 (Alex, з `flutter run`, я читаю журнал через `adb logcat`): пройти співбесіду до кінця; навмисно помилитися у фразі → ⚠ з поясненням; посеред співбесіди ввімкнути режим польоту → повідомлення; вимкнути → «Спробувати ще» → продовжується; закрити застосунок посеред співбесіди → «Продовжити» на головному екрані → те саме питання. Expected: усе так; у Supabase `usage_daily` = кількість почато; у Google AI Studio видно використання без оплати.
