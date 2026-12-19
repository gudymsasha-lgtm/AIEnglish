# AIEnglish — План 2: Supabase і вхід

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Окремий проєкт Supabase для AIEnglish з таблицями (RLS) як файли міграцій, і вхід у застосунок поштою з паролем або через Google; без входу застосунок показує лише екран входу.

**Architecture:** Схема бази живе в `supabase/migrations/*.sql` і застосовується до хмарного проєкту (через Supabase MCP `apply_migration` з тим самим SQL або `supabase db push`). Таблиці сервера дзеркалять локальні (план 1) у snake_case плюс `user_id`. У застосунку вхід схований за інтерфейсом `AuthRepository`; реалізація на `supabase_flutter`, у тестах — фальшива. go_router перенаправляє на `/login`, коли користувача немає.

**Tech Stack:** Supabase (Postgres 17, Auth), supabase_flutter, google_sign_in, flutter_riverpod, go_router.

**Spec:** `docs/superpowers/specs/2026-12-19-ai-interview-trainer-design.md`

## Global Constraints

- Новий окремий проєкт Supabase `aienglish`, регіон `eu-central-1` (Франкфурт), той самий org, що й `gin`.
- Зміни бази лише файлами в `supabase/migrations/`; нічого не міняти лише в панелі.
- У коді застосунку лише URL проєкту і публічний (publishable) ключ. `service_role`, пароль бази, секрети Google — ніколи в коді, git чи чаті.
- RLS увімкнений на кожній таблиці; людина бачить і змінює лише свої рядки; `positions` читають усі залогінені.
- Усі часи `timestamptz` (UTC). `id` — `uuid`, створюється на телефоні (без `default`), щоб синхронізація (план 3) робила upsert за `id`.
- Тексти інтерфейсу лише через `app_uk.arb`.
- Гілки `feature/<назва>`, PR, Merge робить Alex; коміти англійською з рядком `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- Версія `0.2.0+2` і запис у `CHANGELOG.md` наприкінці.

## Review Focus

1. Людина A не бачить і не може змінити рядки людини B в жодній таблиці → SQL-перевірка в Task 2.
2. Неправильний пароль, зайнята пошта, немає інтернету: зрозуміле українське повідомлення, а не текст винятку → тест у Task 4.
3. Запуск без збереженого входу відкриває `/login`; після виходу (`signOut`) застосунок повертається на `/login`, навіть з глибокого екрана → тест у Task 4.
4. Людина скасувала вікно Google: без повідомлення про помилку, лишається на екрані входу → тест у Task 4.
5. Користувач не може сам змінити свій денний лічильник `usage_daily` (лише читати) → SQL-перевірка в Task 2.

---

### Task 1: Проєкт Supabase і папка `supabase/` (урок 4)

**Files:**
- Create: `supabase/README.md` (як застосовувати міграції), `lib/config/supabase_config.dart`

**Interfaces:**
- Produces: `const supabaseUrl = 'https://<ref>.supabase.co';`, `const supabasePublishableKey = '<publishable key>';` у `lib/config/supabase_config.dart`.

- [ ] **Step 1 (Alex):** звільнити місце на безкоштовному тарифі (рішення Alex) і створити проєкт `aienglish` у регіоні `eu-central-1`. Пароль бази зберігає сам Alex (менеджер паролів), у чат не пише.
- [ ] **Step 2:** отримати URL і publishable key (Supabase MCP `get_project_url`, `get_publishable_keys`), записати в `supabase_config.dart`.
- [ ] **Step 3:** `supabase/README.md`: міграції — файли `supabase/migrations/<YYYYMMDDHHMMSS>_<name>.sql`; як застосувати.
- [ ] **Step 4:** коміт у гілці `feature/supabase-schema` (разом із Task 2).

---

### Task 2: Схема бази з RLS (міграція)

**Files:**
- Create: `supabase/migrations/20261219140000_initial_schema.sql`, `supabase/migrations/20261219140100_seed_positions.sql`, `supabase/tests/rls_check.sql`

**Interfaces:**
- Produces таблиці (усі в `public`, RLS on):
  - `positions(id text pk, title_uk text not null, title_en text not null, sort_order int not null)` — select для `authenticated`.
  - `profiles(id uuid pk references auth.users on delete cascade, created_at timestamptz default now())` — створюється тригером `on auth.users insert`; select/update своє.
  - `interviews(id uuid pk, user_id uuid not null default auth.uid() references auth.users on delete cascade, position_id text not null references positions, level text not null check (level in ('A2','B1','B2','C1')), status text not null check (status in ('inProgress','finished','abandoned')), started_at timestamptz not null, finished_at timestamptz, score int, updated_at timestamptz not null)`.
  - `interview_turns(id uuid pk, user_id …, interview_id uuid not null references interviews on delete cascade, order_index int not null, question text not null, answer text, updated_at timestamptz not null, unique (interview_id, order_index))`.
  - `mistakes(id uuid pk, user_id …, interview_id uuid not null references interviews on delete cascade, turn_id uuid not null references interview_turns on delete cascade, original text not null, corrected text not null, explanation text not null, learned bool not null default false, updated_at timestamptz not null)`.
  - `vocabulary_items(id uuid pk, user_id …, interview_id uuid references interviews on delete set null, word text not null, translation text not null, example text not null, learned bool not null default false, updated_at timestamptz not null)`.
  - `usage_daily(user_id uuid references auth.users on delete cascade, day date not null, interviews_started int not null default 0, primary key (user_id, day))` — лише select своє; запис тільки серверна функція (план 4).
  - Для таблиць даних людини: політики select/insert/update/delete з `(select auth.uid()) = user_id`; індекс на `user_id` і `(user_id, updated_at)` (для синхронізації).
- Посади (seed, `sort_order` за порядком): `flutter_dev` Flutter-розробник / Flutter Developer; `qa_engineer` Тестувальник (QA) / QA Engineer; `frontend_dev` Frontend-розробник / Frontend Developer; `project_manager` Менеджер проєктів / Project Manager; `sales_manager` Менеджер з продажів / Sales Manager; `customer_support` Підтримка клієнтів / Customer Support Specialist; `waiter` Офіціант / Waiter; `barista` Бариста / Barista; `hotel_receptionist` Адміністратор готелю / Hotel Receptionist; `warehouse_worker` Працівник складу / Warehouse Worker.

- [ ] **Step 1: Написати `supabase/tests/rls_check.sql`** (перевірка RLS, Review Focus 1 і 5): у транзакції створити двох користувачів у `auth.users`, від імені A (`set local role authenticated; set local request.jwt.claims = '{"sub":"<A>"}'`) вставити інтерв'ю; від імені B: `select count(*) from interviews` = 0, `update interviews set score = 1` змінює 0 рядків, `insert into usage_daily ...` → помилка RLS; `select count(*) from positions` = 10; в кінці `rollback`.
- [ ] **Step 2: Запустити перевірку до міграції** (Supabase MCP `execute_sql`) → помилка «relation does not exist».
- [ ] **Step 3: Написати обидві міграції** за Interfaces.
- [ ] **Step 4: Застосувати** (MCP `apply_migration` з тим самим SQL і тим самим ім'ям) і запустити `rls_check.sql` знову → усі перевірки як очікується, `rollback` нічого не залишає.
- [ ] **Step 5:** Supabase MCP `get_advisors` (security) → без попереджень про RLS.
- [ ] **Step 6: Коміт, push `feature/supabase-schema`, PR (Alex).**

---

### Task 3: `AuthRepository` і підключення Supabase у застосунку

**Files:**
- Modify: `pubspec.yaml`, `lib/main.dart`
- Create: `lib/features/auth/auth_repository.dart`, `lib/features/auth/supabase_auth_repository.dart`, `lib/features/auth/auth_providers.dart`, `test/features/auth/fake_auth_repository.dart`
- Test: `test/features/auth/auth_failure_test.dart`

**Interfaces:**
- Produces:
  - `class AuthUser { const AuthUser({required this.id, this.email}); final String id; final String? email; }`
  - `enum AuthFailureCode { invalidCredentials, emailInUse, weakPassword, network, cancelled, unknown }` і `class AuthFailure implements Exception { AuthFailure(this.code); final AuthFailureCode code; }`
  - `abstract interface class AuthRepository { AuthUser? get currentUser; Stream<AuthUser?> authStateChanges(); Future<void> signInWithEmail({required String email, required String password}); Future<void> signUpWithEmail({required String email, required String password}); Future<void> signInWithGoogle(); Future<void> signOut(); }` — усі помилки кидаються лише як `AuthFailure`.
  - `AuthFailureCode mapAuthError(Object error)` (у `supabase_auth_repository.dart`): `AuthApiException` з кодом `invalid_credentials` → `invalidCredentials`; `user_already_exists` / `email_exists` → `emailInUse`; `weak_password` → `weakPassword`; `AuthRetryableFetchException` або `SocketException` → `network`; інше → `unknown`.
  - `final authRepositoryProvider = Provider<AuthRepository>(...)` (реалізація Supabase), `final authStateProvider = StreamProvider<AuthUser?>(...)`.
  - `main()`: `WidgetsFlutterBinding.ensureInitialized(); await Supabase.initialize(url: supabaseUrl, anonKey: supabasePublishableKey);` потім `runApp`.
  - Тестова `FakeAuthRepository implements AuthRepository` з `StreamController<AuthUser?>.broadcast()`, полями `AuthFailure? nextFailure`, `bool googleCancels`.

- [ ] **Step 1:** `flutter pub add supabase_flutter google_sign_in`.
- [ ] **Step 2: Тест `auth_failure_test.dart`:** `mapAuthError(AuthApiException('x', code: 'invalid_credentials'))` → `invalidCredentials`; `code: 'user_already_exists'` → `emailInUse`; `code: 'weak_password'` → `weakPassword`; `AuthRetryableFetchException()` → `network`; `Exception('?')` → `unknown`.
- [ ] **Step 3: Запустити** → FAIL.
- [ ] **Step 4: Реалізувати** інтерфейс, `mapAuthError`, `SupabaseAuthRepository` (email — `signInWithPassword` / `signUp`; Google — `google_sign_in` на Android, потім `signInWithIdToken(provider: OAuthProvider.google, idToken:, accessToken:)`; скасування вікна → `AuthFailure(cancelled)`), провайдери, `FakeAuthRepository`.
- [ ] **Step 5:** `flutter test`, `flutter analyze` → зелене.

---

### Task 4: Екран входу і захист маршрутів

**Files:**
- Create: `lib/features/auth/login_screen.dart`
- Modify: `lib/router.dart`, `lib/l10n/app_uk.arb`, `lib/features/home/home_screen.dart` (кнопка «Вийти» в AppBar), `test/app_test.dart` (перевизначити `authRepositoryProvider` фальшивим зі входом)
- Test: `test/features/auth/login_screen_test.dart`

**Interfaces:**
- Consumes: `AuthRepository`, `authStateProvider`, `FakeAuthRepository` (Task 3).
- Produces: маршрут `/login`; `routerProvider` з `redirect`: немає користувача → `/login`; є користувач і шлях `/login` → `/`; `refreshListenable`, що спрацьовує на кожну подію `authStateChanges()`.
- Нові ключі `app_uk.arb`: `loginTitle` «Вхід», `emailLabel` «Пошта», `passwordLabel` «Пароль», `signInButton` «Увійти», `signUpButton` «Створити акаунт», `googleButton` «Увійти через Google», `signOutButton` «Вийти», `errorInvalidCredentials` «Неправильна пошта або пароль», `errorEmailInUse` «Акаунт з такою поштою вже є», `errorWeakPassword` «Пароль занадто простий: мінімум 8 символів», `errorNetwork` «Немає з'єднання з інтернетом. Спробуй ще раз», `errorUnknown` «Щось пішло не так. Спробуй ще раз», `errorEmailInvalid` «Введи правильну пошту», `errorPasswordShort` «Мінімум 8 символів».

- [ ] **Step 1: Тести `login_screen_test.dart`** (з `FakeAuthRepository`):
  - `'no user opens login screen'` (Review Focus 3): старт без користувача → видно «Вхід», не видно «Нова співбесіда».
  - `'successful sign in opens home'`: ввести пошту й пароль, «Увійти» → видно «Нова співбесіда».
  - `'wrong password shows Ukrainian message'` (Review Focus 2): `nextFailure = AuthFailure(invalidCredentials)` → «Неправильна пошта або пароль»; так само `network` → «Немає з'єднання з інтернетом. Спробуй ще раз».
  - `'invalid email is rejected before calling server'`: пошта `abc` → «Введи правильну пошту», репозиторій не викликано.
  - `'cancelled Google sign in shows nothing'` (Review Focus 4): `googleCancels = true`, «Увійти через Google» → жодного тексту помилки, лишається «Вхід».
  - `'sign out returns to login from practice'` (Review Focus 3): залогінений, відкрити «Повторення», «Вийти» на головній (або подія `signOut` з фальшивки) → видно «Вхід».
- [ ] **Step 2: Запустити** → FAIL.
- [ ] **Step 3: Реалізувати** екран (`Form` з валідацією, кнопки блокуються під час запиту, `AuthFailureCode` → рядок l10n; `cancelled` нічого не показує), redirect у роутері, кнопку «Вийти».
- [ ] **Step 4:** `flutter test`, `flutter analyze` → зелене.
- [ ] **Step 5:** Коміт, push `feature/auth`, PR (Alex).

---

### Task 5: Налаштування Google-входу і перевірка на телефоні (урок 5)

**Files:**
- Modify: `android/app/build.gradle.kts` (за потреби `minSdk`), `lib/config/supabase_config.dart` (додати `googleWebClientId`), `CHANGELOG.md`, `pubspec.yaml`

**Interfaces:**
- Produces: `const googleWebClientId = '<id>.apps.googleusercontent.com';` (публічний ідентифікатор, не секрет).

- [ ] **Step 1 (Alex, за кроками від Claude):** у Google Cloud Console створити проєкт, OAuth-екран згоди, OAuth Client «Web application» і «Android» (пакет `com.aienglish.ai_english`, SHA-1 з `cd android; .\gradlew signingReport`). Client secret вписати лише в Supabase → Authentication → Providers → Google (сам Alex), увімкнути Google.
- [ ] **Step 1a:** підтвердження пошти. Вбудована пошта Supabase відправляє лише кілька листів на годину, тож поки користувач лише Alex, у `supabase/config` / панелі вимкнути «Confirm email» і записати це в `supabase/README.md` як тимчасове рішення до публікації (тоді — власний SMTP і знову ввімкнути).
- [ ] **Step 2:** записати `googleWebClientId`; `SupabaseAuthRepository` передає його в `google_sign_in` як `serverClientId`.
- [ ] **Step 3: Перевірка на телефоні Alex:** `flutter run` → створити акаунт поштою, вийти, увійти; увійти через Google. Expected: обидва способи відкривають «Нова співбесіда»; у Supabase → Authentication → Users з'являються користувачі, а в `profiles` — їхні рядки.
- [ ] **Step 4:** версія `0.2.0+2`, запис у `CHANGELOG.md`; коміт, push `feature/google-sign-in`, PR (Alex).
