# AIEnglish — План 1: фундамент проєкту

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Перетворити порожній Flutter-проєкт на охайний фундамент: git і GitHub з CI, документи проєкту, каркас застосунку (Riverpod, навігація, українська мова) і локальна база з репозиторіями, на яких стоятимуть синхронізація й співбесіда.

**Architecture:** Flutter-застосунок, розбитий за фічами (`lib/features/...`) плюс спільний шар даних (`lib/data/...`). Стан і залежності через Riverpod (без кодогенерації Riverpod). Локальна база drift (SQLite); кожен запис має UUID, `updatedAt` (UTC) і прапорець `isDirty` для майбутньої синхронізації.

**Tech Stack:** Flutter 3.47.8 / Dart 3.13.7, flutter_riverpod, go_router, drift + drift_flutter + build_runner + drift_dev, uuid, flutter_localizations + intl (gen-l10n), GitHub Actions.

**Spec:** `docs/superpowers/specs/2026-12-19-ai-interview-trainer-design.md`

## Місце в загальній дорозі

Дизайн охоплює кілька частин, тож він розбитий на плани, і кожен дає робочий застосунок:
1. **Фундамент** (цей план).
2. Supabase: новий проєкт, міграції таблиць з RLS, вхід поштою/Google.
3. Синхронізація локальної бази із Supabase.
4. Співбесіда: розпізнавання мови, озвучення, Edge Function з Claude Sonnet 5.5, денний ліміт.
5. Розбір і «Повторення».

## Global Constraints

- Пакет `ai_english`, org `com.aienglish`, папка `C:\cloud_code\AIEnglish`.
- Перша версія лише Android; інші платформи лишаються в проєкті, але не налаштовуються й не тестуються.
- Мова екранів — українська через gen-l10n (`lib/l10n/app_uk.arb`), жодних рядків інтерфейсу прямо в коді віджетів.
- Секрети (`service_role`, ключ Anthropic, `.env`, `key.properties`, `*.jks`) ніколи не потрапляють у git.
- Версія в `pubspec.yaml` і запис у `CHANGELOG.md`; ця частина закінчується версією `0.1.0+1`.
- Git і GitHub — лише в цьому проєкті, разом з Alex, з поясненням кожної команди простими словами. Повідомлення комітів англійською, кожне закінчується рядком `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- Команди для Windows PowerShell.
- `README.md` англійською; `CLAUDE.md` і спілкування — українською.
- Усі дати в базі зберігаються в UTC.

## Review Focus

1. Перший запуск з порожньою базою: «Історія» і «Повторення» показують зрозумілий порожній стан, а не помилку чи вічне завантаження → тест у Task 4.
2. Позначити помилку «Знаю» двічі: другий раз нічого не ламає й не створює дублікатів → тест у Task 5.
3. Незавершена співбесіда: після «перезапуску» (новий репозиторій на тій самій базі) її можна знайти й продовжити → тест у Task 5.
4. Порядок відповідей у співбесіді не залежить від часу запису, лише від `orderIndex` → тест у Task 5.
5. Будь-яка зміна запису знову ставить `isDirty = true` і оновлює `updatedAt`, інакше синхронізація з Плану 3 її пропустить → тест у Task 5.

---

### Task 1: Документи проєкту, git і перший push на GitHub (урок 1)

**Files:**
- Create: `CLAUDE.md`, `CHANGELOG.md`
- Modify: `README.md` (замінити шаблон), `.gitignore` (додати секрети), `C:\cloud_code\README.md` (рядок про проєкт, поза репозиторієм)

**Interfaces:**
- Consumes: —
- Produces: git-репозиторій з гілкою `main` і віддаленим `origin` на GitHub.

- [ ] **Step 1: Написати `CLAUDE.md`** (українською): що за проєкт, посилання на дизайн і плани, правила з Global Constraints, дозвіл на git/GitHub у цьому проєкті з поясненнями для Alex.
- [ ] **Step 2: Написати `README.md`** (англійською): що це, стек, як запустити (`flutter pub get`, `flutter run`), бекенд — Supabase (буде в Плані 2), посилання на дизайн.
- [ ] **Step 3: Написати `CHANGELOG.md`** з розділом `## [Unreleased]` і рядком «Project scaffold, design doc».
- [ ] **Step 4: Додати в `.gitignore`** рядки `.env`, `*.env`, `android/key.properties`, `*.jks`, `*.keystore`, `supabase/.temp/`.
- [ ] **Step 5: Додати рядок у `C:\cloud_code\README.md`** у список проєктів: `` `AIEnglish` — AI-тренажер співбесід англійською (Flutter + Supabase). `` (файл у кодуванні UTF-8, перевірити, що кирилиця не зіпсувалась).
- [ ] **Step 6: Урок — `git init`, `git add`, перший коміт.** Пояснити Alex кожну команду:

```powershell
git init -b main
git add .
git status
git commit -m "Initial Flutter scaffold and design docs"
```
Expected: `git log --oneline` показує один коміт.

- [ ] **Step 7: Урок — репозиторій на GitHub.** Alex створює на github.com порожній репозиторій `AIEnglish` (без README і .gitignore) і дає посилання. Перевірити, під яким акаунтом робиться push (`git config user.name` зараз `Alexsamurai-code`) і чи це той акаунт, який хоче Alex.
- [ ] **Step 8: Урок — `git remote` і `push`:**

```powershell
git remote add origin https://github.com/<акаунт>/AIEnglish.git
git push -u origin main
```
Expected: файли видно на сторінці репозиторію. Вхід у GitHub при першому push робить сам Alex у вікні, що відкриється.

---

### Task 2: Автоматична перевірка (CI) на GitHub Actions (урок 2)

**Files:**
- Create: `.github/workflows/ci.yml`

**Interfaces:**
- Consumes: репозиторій з Task 1.
- Produces: перевірка `CI`, що запускає `flutter analyze` і `flutter test` на кожен push у `main` і на кожен pull request.

- [ ] **Step 1: Написати `ci.yml`**: `ubuntu-latest`, `actions/checkout`, `subosito/flutter-action` з `flutter-version: 3.47.8` і `channel: stable`, далі `flutter pub get`, `flutter analyze`, `flutter test`. (Крок генерації коду додається в Task 4, коли з'явиться build_runner.)
- [ ] **Step 2: Перевірити локально:** `flutter analyze` → `No issues found!`; `flutter test` → `All tests passed!`.
- [ ] **Step 3: Коміт і push**, пояснивши Alex, що таке workflow:

```powershell
git add .github/workflows/ci.yml
git commit -m "Add CI workflow"
git push
```
- [ ] **Step 4: Показати Alex вкладку Actions** на GitHub. Expected: зелена галочка. Якщо червона — відкрити лог, знайти причину, виправити, новий коміт.

---

### Task 3: Каркас застосунку: Riverpod, навігація, українська мова

**Files:**
- Modify: `pubspec.yaml`, `lib/main.dart`, `test/widget_test.dart` (видалити тест лічильника)
- Create: `l10n.yaml`, `lib/l10n/app_uk.arb`, `lib/app.dart`, `lib/router.dart`, `lib/features/home/home_screen.dart`, `lib/features/history/history_screen.dart`, `lib/features/practice/practice_screen.dart`
- Test: `test/app_test.dart`

**Interfaces:**
- Consumes: —
- Produces: `class AiEnglishApp extends StatelessWidget` (`lib/app.dart`), `final routerProvider = Provider<GoRouter>(...)` (`lib/router.dart`) з маршрутами `/` (HomeScreen), `/history`, `/practice`; `AppLocalizations` з ключами нижче. `main()` загортає застосунок у `ProviderScope`.

- [ ] **Step 1: Додати залежності:**

```powershell
flutter pub add flutter_riverpod go_router intl uuid
flutter pub add flutter_localizations --sdk=flutter
```
І в `pubspec.yaml` у секцію `flutter:` — `generate: true`.

- [ ] **Step 2: `l10n.yaml`:** `arb-dir: lib/l10n`, `template-arb-file: app_uk.arb`, `output-localization-file: app_localizations.dart`, `output-dir: lib/l10n/gen`, `nullable-getter: false`.
- [ ] **Step 3: `app_uk.arb`** з ключами: `appTitle` = «AIEnglish», `homeTitle` = «Нова співбесіда», `historyTitle` = «Історія», `practiceTitle` = «Повторення», `historyEmpty` = «Тут з'являться твої співбесіди», `practiceEmpty` = «Помилок для повторення поки немає».
- [ ] **Step 4: Написати тест `test/app_test.dart`:**

```dart
testWidgets('app starts on home screen in Ukrainian', (tester) async {
  await tester.pumpWidget(const ProviderScope(child: AiEnglishApp()));
  await tester.pumpAndSettle();
  expect(find.text('Нова співбесіда'), findsWidgets);
});

testWidgets('bottom navigation opens Practice', (tester) async {
  await tester.pumpWidget(const ProviderScope(child: AiEnglishApp()));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Повторення'));
  await tester.pumpAndSettle();
  expect(find.text('Помилок для повторення поки немає'), findsOneWidget);
});
```
(Другий тест у Task 4 переводиться на фальшиву базу; тут екран «Повторення» поки статичний.)

- [ ] **Step 5: Запустити** `flutter test test/app_test.dart` → FAIL (нема `AiEnglishApp`).
- [ ] **Step 6: Реалізувати** `AiEnglishApp` (`MaterialApp.router`, `locale: Locale('uk')`, `supportedLocales: [Locale('uk')]`, делегати `AppLocalizations`), `routerProvider` (`ShellRoute` або `StatefulShellRoute` з нижньою навігацією: «Нова співбесіда», «Історія», «Повторення»), три прості екрани.
- [ ] **Step 7: Запустити** `flutter test` і `flutter analyze` → усе зелене.
- [ ] **Step 8: Коміт і push** `"Add app shell: Riverpod, go_router, Ukrainian l10n"`; перевірити зелений CI.

---

### Task 4: Локальна база (drift)

**Files:**
- Modify: `pubspec.yaml`
- Create: `lib/data/local/tables.dart`, `lib/data/local/app_database.dart`, `lib/data/local/database_provider.dart`
- Create: `build.yaml`
- Generated (не в git, `*.g.dart` у `.gitignore`; генерується локально і в CI): `lib/data/local/app_database.g.dart`
- Modify: `lib/features/history/history_screen.dart`, `lib/features/practice/practice_screen.dart`, `.github/workflows/ci.yml` (крок `dart run build_runner build --delete-conflicting-outputs` перед `flutter analyze`), `.gitignore`
- Test: `test/data/app_database_test.dart`, `test/app_test.dart`

**Interfaces:**
- Consumes: `routerProvider`, екрани з Task 3.
- Produces:
  - Таблиці (усі з `TextColumn id` — UUID, первинний ключ; `DateTimeColumn updatedAt`; `BoolColumn isDirty` за замовчуванням `true`):
    - `Interviews`: `positionId` text, `level` text (`A2|B1|B2|C1`), `status` text (`inProgress|finished`), `startedAt` datetime, `finishedAt` datetime nullable, `score` int nullable.
    - `InterviewTurns`: `interviewId` text (FK), `orderIndex` int, `question` text, `answer` text nullable.
    - `Mistakes`: `interviewId` text, `turnId` text, `original` text, `corrected` text, `explanation` text, `learned` bool default `false`.
    - `VocabularyItems`: `interviewId` text nullable, `word` text, `translation` text, `example` text, `learned` bool default `false`.
  - `class AppDatabase extends _$AppDatabase { AppDatabase(QueryExecutor e); }`, `schemaVersion => 1`; у продукції `AppDatabase(driftDatabase(name: 'ai_english'))`.
  - `final appDatabaseProvider = Provider<AppDatabase>((ref) { ...; ref.onDispose(db.close); })`.

- [ ] **Step 1: Залежності:**

```powershell
flutter pub add drift drift_flutter
flutter pub add dev:drift_dev dev:build_runner
```
- [ ] **Step 2: Тест `test/data/app_database_test.dart`** (база в пам'яті `AppDatabase(NativeDatabase.memory())`):
  - `'new database is empty'`: `select(interviews).get()` → порожній список.
  - `'inserted interview defaults to dirty'`: вставити запис без `isDirty` → прочитаний має `isDirty == true`.
  - `'dates round-trip as UTC'`: записати `DateTime.utc(2026, 12, 19, 10)` → прочитане `startedAt.isUtc == true` і дорівнює записаному (увімкнути `store_date_time_values_as_text: true` у `build.yaml`, щоб UTC зберігався).
- [ ] **Step 3: Запустити** → FAIL (нема таблиць).
- [ ] **Step 4: Реалізувати** таблиці, `AppDatabase`, `build.yaml`, провайдер; згенерувати: `dart run build_runner build --delete-conflicting-outputs`; додати `*.g.dart` у `.gitignore`.
- [ ] **Step 5: Запустити** тести бази → PASS.
- [ ] **Step 6: Порожні стани (Review Focus 1).** Екрани «Історія» і «Повторення» читають дані через `StreamProvider` з бази й показують `historyEmpty` / `practiceEmpty`, коли список порожній. У `test/app_test.dart` перевизначити `appDatabaseProvider` базою в пам'яті; тест `'empty history shows empty state'`: відкрити «Історія» → `find.text("Тут з'являться твої співбесіди")` знаходить один віджет, `find.byType(CircularProgressIndicator)` — нічого.
- [ ] **Step 7:** `flutter analyze`, `flutter test` → зелене.
- [ ] **Step 8: Коміт і push** `"Add local drift database"`; зелений CI.

---

### Task 5: Репозиторії: співбесіди та повторення

**Files:**
- Create: `lib/data/repositories/interview_repository.dart`, `lib/data/repositories/practice_repository.dart`, `lib/data/repositories/providers.dart`
- Test: `test/data/interview_repository_test.dart`, `test/data/practice_repository_test.dart`

**Interfaces:**
- Consumes: `AppDatabase`, `appDatabaseProvider` (Task 4).
- Produces:
  - `class InterviewRepository { InterviewRepository(AppDatabase db, {DateTime Function()? now, String Function()? newId}); }` (`now` за замовчуванням `DateTime.now().toUtc()`, `newId` — `Uuid().v4()`):
    - `Future<String> startInterview({required String positionId, required String level})` → id, `status = inProgress`.
    - `Future<String> addTurn({required String interviewId, required String question})` → id, `orderIndex` = кількість наявних кроків.
    - `Future<void> saveAnswer({required String turnId, required String answer})`.
    - `Future<void> finishInterview(String interviewId, {int? score})` → `status = finished`, `finishedAt = now()`.
    - `Future<Interview?> findUnfinished()` → остання за `startedAt` зі `status = inProgress`.
    - `Future<List<InterviewTurn>> turnsOf(String interviewId)` → за `orderIndex`.
    - `Stream<List<Interview>> watchHistory()` → завершені, новіші першими.
  - `class PracticeRepository { PracticeRepository(AppDatabase db, {DateTime Function()? now, String Function()? newId}); }`:
    - `Future<String> addMistake({required String interviewId, required String turnId, required String original, required String corrected, required String explanation})`.
    - `Future<String> addWord({String? interviewId, required String word, required String translation, required String example})`.
    - `Stream<List<Mistake>> watchOpenMistakes()`, `Stream<List<VocabularyItem>> watchOpenWords()` → лише `learned = false`.
    - `Future<void> markMistakeLearned(String id)`, `Future<void> markWordLearned(String id)`.
  - Кожен метод, що змінює запис, ставить `updatedAt = now()` і `isDirty = true`.
  - `interviewRepositoryProvider`, `practiceRepositoryProvider` (`Provider`, читають `appDatabaseProvider`).

- [ ] **Step 1: Тести `interview_repository_test.dart`** (база в пам'яті, фіксований `now`, лічильник для `newId`):
  - `'startInterview creates in-progress interview'`.
  - `'turns keep orderIndex order'` (Review Focus 4): додати 3 кроки з `now`, що йде назад у часі → `turnsOf` повертає питання в порядку додавання, `orderIndex` = 0, 1, 2.
  - `'unfinished interview survives restart'` (Review Focus 3): почати співбесіду, додати крок, створити **новий** `InterviewRepository` на тій самій базі → `findUnfinished()` повертає ту саму співбесіду, `turnsOf` — 1 крок.
  - `'finishInterview moves it to history'`: після `finishInterview(id, score: 7)` → `watchHistory().first` містить її, `findUnfinished()` → `null`.
  - `'every change marks record dirty with new updatedAt'` (Review Focus 5): вручну поставити `isDirty = false`, викликати `saveAnswer` з пізнішим `now` → `isDirty == true`, `updatedAt` = новий час.
- [ ] **Step 2: Тести `practice_repository_test.dart`:**
  - `'open mistakes exclude learned'`: додати 2, позначити 1 → `watchOpenMistakes().first.length == 1`.
  - `'marking learned twice is harmless'` (Review Focus 2): `markMistakeLearned(id)` двічі → без винятку, у таблиці 1 запис, `learned == true`.
  - Те саме для слів: `'open words exclude learned'`.
- [ ] **Step 3: Запустити** → FAIL (нема класів).
- [ ] **Step 4: Реалізувати** обидва репозиторії й провайдери.
- [ ] **Step 5: Запустити** `flutter test` → PASS; `flutter analyze` → чисто.
- [ ] **Step 6: Підключити «Повторення» й «Історію»** до репозиторіїв (`watchOpenMistakes`, `watchHistory`) замість прямих запитів до бази з Task 4; тести з `app_test.dart` лишаються зеленими.
- [ ] **Step 7: Версія.** `pubspec.yaml` → `version: 0.1.0+1`; у `CHANGELOG.md` розділ `## [0.1.0] - <дата>`: app shell, Ukrainian UI, local database, repositories, CI.
- [ ] **Step 8: Коміт і push** `"Add interview and practice repositories, v0.1.0"`; зелений CI. Урок 3 для Alex: як подивитись історію комітів (`git log --oneline`) і що змінилось (`git diff`).
