# План 8: підготовка до Google Play

> **Для виконавця:** ОБОВ'ЯЗКОВО використати superpowers:subagent-driven-development або superpowers:executing-plans і виконувати план задача за задачею. Кроки позначені прапорцями (`- [ ]`).

**Мета:** довести застосунок до стану, коли його можна завантажити в Google Play на закрите тестування. Треба:
- виправити лічильник «сьогодні лишилось»;
- дати застосунку справжню назву й іконку;
- додати видалення акаунта (Google Play цього вимагає від застосунків із входом);
- підписати релізну збірку власним ключем;
- підготувати політику конфіденційності й тексти для сторінки в магазині.

**Як побудовано:**
- Лічильник оновлюється, коли застосунок повертається на екран і коли за UTC настає нова доба.
- Видалення акаунта робить нова Edge Function `delete-account`. Вона перевіряє користувача за його токеном і видаляє його з `auth.users` службовим ключем, який Supabase сам дає функції (у коді й у git його немає). Усі таблиці мають `on delete cascade`, тож дані зникають разом з акаунтом. Телефон потім чистить локальну базу й виходить.
- Ключ підпису створює Alex на своєму комп'ютері. Файли ключа й паролі ніколи не потрапляють у git чи в чат (`android/key.properties`, `*.jks` уже в `.gitignore`).

**Технології:** Flutter 3.47.8, Riverpod 3, Supabase Edge Functions (Deno), `flutter_launcher_icons`, Gradle (Kotlin DSL).

**Дизайн:** `docs/superpowers/specs/2026-12-19-ai-interview-trainer-design.md`. §3: лише Android у першій версії, секрети лише в секретах Supabase; §6a: перед публікацією для людей окремі кроки перед Google Play.

## Загальні обмеження

- Увесь текст екранів записується в `lib/l10n/app_uk.arb`.
- Ніяких секретів у коді, git чи чаті: ні пароля ключа, ні `service_role`.
- Ідентифікатор застосунку `com.aienglish.ai_english` лишається. Після першого завантаження в Google Play його вже не змінити.
- Git: гілка `feature/play-ready`. PR створює і зливає Alex.
- Версія 0.8.0+8.

## На що особливо звернути увагу

1. Видалення акаунта без інтернету. Нічого не видаляється, видно «Немає з'єднання з інтернетом», людина лишається в застосунку. Перевіряється в задачі 3.
2. Випадковий натиск «Видалити акаунт». Спершу діалог підтвердження з поясненням, що це назавжди. Перевіряється в задачі 3.
3. Запит до `delete-account` без токена чи з чужим токеном. 401, нічого не видалено. Перевіряється в задачі 3.
4. Застосунок відкритий через північ за UTC. Після повернення на екран лічильник знову 3 з 3. Перевіряється в задачі 1.
5. Релізна збірка з власним ключем ламає вхід через Google, бо Google знає лише відбиток ключа налагодження. Для релізного ключа треба додати його відбиток SHA-1 у Google Cloud (Android OAuth client). Перевіряється на телефоні в задачі 6.

---

### Задача 1: «Сьогодні лишилось» не застаріває

**Файли:** змінити `lib/features/home/home_screen.dart`; тест `test/features/home/remaining_today_test.dart` (новий; або доповнити наявний тест стартового екрана)

- `HomeScreen` слухає `AppLifecycleListener(onResume: ...)` і на повернення застосунку викликає `ref.invalidate(remainingTodayProvider)`.

- [ ] **Крок 1:** тест `coming back to the app refreshes today's count`: `app.remainingToday = 0`, відкрити, видно «0 з 3». Потім `app.remainingToday = 3`, `tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused)` і `resumed`. Видно «3 з 3».
- [ ] **Крок 2:** запустити, побачити, що падає.
- [ ] **Крок 3:** реалізувати.
- [ ] **Крок 4:** `flutter analyze`, `flutter test`: усе проходить.
- [ ] **Крок 5:** коміт `Home: refresh today's interviews when the app comes back`

### Задача 2: назва й іконка

**Файли:**
- `android/app/src/main/AndroidManifest.xml`: `android:label="AIEnglish"`.
- `pubspec.yaml`: `flutter_launcher_icons` у dev_dependencies і налаштування (adaptive icon: фон `#3F51B5`, передній план `assets/icon/foreground.png`, звичайна іконка `assets/icon/icon.png`).
- `tool/make_icon.dart`: малює обидва PNG 1024×1024 пакетом `image` (dev_dependency). Малюнок: біла бульбашка розмови з літерами «AI», без чужих логотипів.
- Згенеровані файли в `android/app/src/main/res/mipmap-*`.

- [ ] **Крок 1:** `dart run tool/make_icon.dart`, потім `dart run flutter_launcher_icons`.
- [ ] **Крок 2:** подивитися PNG (відкрити зображення) і переконатися, що іконку видно на темному й світлому фоні.
- [ ] **Крок 3:** `flutter build apk --debug`, встановити на телефон, перевірити назву й іконку на головному екрані.
- [ ] **Крок 4:** коміт `App name and launcher icon`

### Задача 3: видалення акаунта

**Файли:**
- Створити: `supabase/functions/delete-account/index.ts`, `handler.ts`, `handler_test.ts`, `deno.json`
- Змінити: `lib/features/auth/auth_repository.dart` (`Future<void> deleteAccount()`), фейк у `test/features/auth/fake_auth_repository.dart`
- Змінити: `lib/features/home/home_screen.dart` (меню в AppBar: «Вийти» і «Видалити акаунт»), `lib/l10n/app_uk.arb`
- Тести: Deno `handler_test.ts`, Flutter `test/features/auth/delete_account_test.dart`
- Змінити: `.github/workflows/*` (Deno-тести й для нової функції), `supabase/README.md`

**Сервер (`delete-account`):**
- `POST` з токеном користувача. `createHandler(deps)`, де `deps.userIdFor(authorization) → Promise<string | null>` (через `auth.getUser()` з токеном) і `deps.deleteUser(id) → Promise<void>` (через `auth.admin.deleteUser` зі `SUPABASE_SERVICE_ROLE_KEY`, який Supabase сам дає функції).
- Відповіді: 200 `{deleted: true}`; 401 без токена або з недійсним; 405 не POST; 500 помилка видалення.
- `verify_jwt` увімкнено.

**Телефон:**
- `AuthRepository.deleteAccount()` викликає функцію, потім `signOut()`. Локальна база чиститься тим самим шляхом, що й при зміні акаунта (`clearUserData`).
- У меню стартового екрана пункт «Видалити акаунт». Він відкриває діалог: «Видалити акаунт і всі твої співбесіди, помилки й слова? Це не можна скасувати.» з кнопками «Скасувати» і «Видалити».
- Без інтернету видно `errorNetwork`, і людина лишається в застосунку.

Нові рядки в arb: `deleteAccount` («Видалити акаунт»), `deleteAccountQuestion` (текст діалогу), `deleteAccountConfirm` («Видалити»), `cancel` («Скасувати»), `accountDeleted` («Акаунт видалено»).

- [ ] **Крок 1: написати тести, які падають**
  - Deno: `no token → 401`, `bad token → 401 and nothing deleted`, `good token deletes that user and returns 200`, `delete failure → 500`, `GET → 405`.
  - Flutter: `cancel keeps the account`, `confirm deletes, clears local data and shows the login screen`, `no internet shows the message and keeps the user signed in`.
- [ ] **Крок 2:** запустити, побачити, що падають.
- [ ] **Крок 3:** реалізувати.
- [ ] **Крок 4:** `deno test`, `deno lint`, `flutter analyze`, `flutter test`: усе проходить.
- [ ] **Крок 5:** розгорнути `delete-account` (`verify_jwt: true`). Перевірити: без токена 401, з публічним ключем 401.
- [ ] **Крок 6:** коміт `Delete account: Edge Function and menu item`

### Задача 4: підпис релізної збірки

**Файли:** змінити `android/app/build.gradle.kts`; створити `android/key.properties.example` (лише назви полів, без значень); розділ «Release build» у README.

- `build.gradle.kts` читає `android/key.properties`, якщо файл є, і підписує ним `release`. Якщо файлу немає, лишається підпис налагодження (щоб CI і чужі машини збирали).
- Ключ створює Alex сам (команда `keytool` для PowerShell у README; файл ключа — поза папкою проєкту, наприклад `C:\Users\<ім'я>\aienglish-upload.jks`). Паролі він вписує в `android/key.properties` сам і нікому не надсилає. Ключ і паролі треба зберегти в надійному місці: без них не можна буде оновити застосунок.

- [ ] **Крок 1:** змінити Gradle, перевірити `flutter build apk --release` без `key.properties` (збирається з підписом налагодження).
- [ ] **Крок 2:** Alex створює ключ і `key.properties`. Після цього `flutter build appbundle --release` збирає підписаний `.aab`.
- [ ] **Крок 3:** `keytool -list -v` показує відбиток SHA-1. Alex додає його в Google Cloud Console (Android OAuth client для `com.aienglish.ai_english`). Без цього вхід через Google у релізній збірці не працюватиме.
- [ ] **Крок 4:** коміт `Release signing from key.properties`

### Задача 5: політика конфіденційності й тексти для магазину

**Файли:** створити `docs/play/privacy-policy.md` (українською й англійською), `docs/play/store-listing.md`.

Політика каже, які дані збираються й навіщо:
- акаунт Google (ім'я, пошта) для входу;
- голос розпізнається на телефоні, на сервер іде лише текст відповідей;
- тексти відповідей надсилаються AI-провайдеру (Groq) для питань, виправлень і підсумку;
- історія, помилки й слова зберігаються в Supabase;
- як видалити акаунт (меню «Видалити акаунт»);
- контакт для питань (пошту Alex впише сам).

`store-listing.md`: назва, короткий опис (до 80 символів), повний опис, категорія «Освіта», список скріншотів, які треба зробити, відповіді для форми «Безпека даних».

- [ ] **Крок 1:** написати обидва файли.
- [ ] **Крок 2:** коміт `Play: privacy policy and store listing drafts`

Політиці потрібна публічна адреса. Варіанти для Alex: GitHub Pages (якщо репозиторій публічний) або Artifact-сторінка. Це рішення Alex, у плані його немає.

### Задача 6: версія 0.8.0 і перевірка

- [ ] **Крок 1:** `pubspec.yaml` → `0.8.0+8`, запис 0.8.0 у `CHANGELOG.md`, README.
- [ ] **Крок 2:** `flutter analyze`, `flutter test`, `deno test` (обидві функції), `flutter build apk --release`.
- [ ] **Крок 3:** коміт і push `Release 0.8.0: ready for Google Play testing`.
- [ ] **Крок 4:** перевірка на телефоні релізної збірки:
  - назва й іконка;
  - вхід через Google;
  - співбесіда;
  - лічильник після повернення в застосунок;
  - видалення тестового акаунта (не основного!).
- [ ] **Крок 5:** посилання для PR і список того, що Alex робить сам у Google Play Console:
  - акаунт розробника (разовий внесок $25);
  - створити застосунок;
  - завантажити `.aab` у закрите тестування;
  - вписати тексти й адресу політики;
  - форма «Безпека даних»;
  - скріншоти.
