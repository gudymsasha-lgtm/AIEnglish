import 'package:ai_english/data/local/app_database.dart';
import 'package:ai_english/features/auth/auth_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../test_app.dart';

const question = 'Видалити акаунт і всі твої співбесіди, помилки й слова? Це не можна скасувати.';

Future<void> openDeleteDialog(WidgetTester tester, TestApp app) async {
  await app.openMenu(tester, 'Видалити акаунт');
}

Future<void> addInterview(WidgetTester tester, TestApp app) async {
  await tester.runAsync(() => app.db.into(app.db.interviews).insert(InterviewsCompanion.insert(
        id: 'i1',
        positionId: 'flutter_dev',
        level: 'B1',
        status: 'finished',
        startedAt: DateTime.utc(2026, 12, 21),
        updatedAt: DateTime.utc(2026, 12, 21),
      )));
}

Future<int> interviewCount(WidgetTester tester, TestApp app) async =>
    (await tester.runAsync(() => app.db.select(app.db.interviews).get()))!.length;

void main() {
  testWidgets('cancel keeps the account', (tester) async {
    final app = TestApp();
    await app.pump(tester);
    await openDeleteDialog(tester, app);
    expect(find.text(question), findsOneWidget);
    await app.tapAndWait(tester, find.text('Скасувати'));
    expect(app.auth.deleteCalls, 0);
    expect(find.text('Нова співбесіда'), findsWidgets);
    await app.dispose(tester);
  });

  testWidgets('confirm deletes, clears local data and shows the login screen', (tester) async {
    final app = TestApp();
    await app.pump(tester);
    await addInterview(tester, app);
    await openDeleteDialog(tester, app);
    await app.tapAndWait(tester, find.text('Видалити'));
    await app.settle(tester);
    expect(app.auth.deleteCalls, 1);
    expect(await interviewCount(tester, app), 0);
    expect(find.text('Увійти через Google'), findsOneWidget);
    await app.dispose(tester);
  });

  testWidgets('no internet shows the message and keeps the user signed in', (tester) async {
    final app = TestApp();
    await app.pump(tester);
    await addInterview(tester, app);
    app.auth.nextDeleteFailure = const AuthFailure(AuthFailureCode.network);
    await openDeleteDialog(tester, app);
    await app.tapAndWait(tester, find.text('Видалити'));
    await app.settle(tester);
    expect(find.text("Немає з'єднання з інтернетом. Спробуй ще раз"), findsOneWidget);
    expect(await interviewCount(tester, app), 1);
    expect(find.text('Нова співбесіда'), findsWidgets);
    await app.dispose(tester);
  });
}
