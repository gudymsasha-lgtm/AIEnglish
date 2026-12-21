import 'package:ai_english/data/local/app_database.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../test_app.dart';

/// Two open mistakes: "I am work" (older, shown first) and "He go".
Future<void> addMistakes(WidgetTester tester, TestApp app) {
  return tester.runAsync(() async {
    final db = app.db;
    Future<void> add(String id, String original, String corrected, String why, int minute) =>
        db.into(db.mistakes).insert(MistakesCompanion.insert(
              id: id, interviewId: 'i1', turnId: 't1', original: original, corrected: corrected,
              explanation: why, updatedAt: DateTime.utc(2026, 12, 21, 8, minute)));
    await add('m1', 'I am work', 'I work', 'Після am не ставимо дієслово.', 0);
    await add('m2', 'He go', 'He goes', 'Після he додаємо -s.', 1);
  });
}

Future<void> openPractice(WidgetTester tester, TestApp app) async {
  await addMistakes(tester, app);
  await app.pump(tester);
  await app.tap(tester, find.text('Повторення'));
}

Future<bool?> learned(WidgetTester tester, TestApp app, String id) => tester.runAsync(() async =>
    (await (app.db.select(app.db.mistakes)..where((m) => m.id.equals(id))).getSingle()).learned);

void main() {
  testWidgets('the card shows the phrase first and hides the answer', (tester) async {
    final app = TestApp();
    await openPractice(tester, app);

    expect(find.text('I am work'), findsOneWidget);
    expect(find.text('1 з 2'), findsOneWidget);
    expect(find.text('Показати відповідь'), findsOneWidget);
    expect(find.text('I work'), findsNothing);
    await app.dispose(tester);
  });

  testWidgets('showing the answer reveals the better phrase and explanation', (tester) async {
    final app = TestApp();
    await openPractice(tester, app);
    await app.tap(tester, find.text('Показати відповідь'));

    expect(find.text('I work'), findsOneWidget);
    expect(find.text('Після am не ставимо дієслово.'), findsOneWidget);
    expect(find.text('Знаю'), findsOneWidget);
    expect(find.text('Ще повторю'), findsOneWidget);
    await app.dispose(tester);
  });

  testWidgets('Знаю removes the card and marks it learned', (tester) async {
    final app = TestApp();
    await openPractice(tester, app);
    await app.tap(tester, find.text('Показати відповідь'));
    await app.tap(tester, find.text('Знаю'));

    expect(find.text('He go'), findsOneWidget);
    expect(find.text('1 з 1'), findsOneWidget);
    expect(find.text('He goes'), findsNothing);
    expect(await learned(tester, app, 'm1'), isTrue);
    await app.dispose(tester);
  });

  testWidgets('Скасувати brings the card back', (tester) async {
    final app = TestApp();
    await openPractice(tester, app);
    await app.tap(tester, find.text('Показати відповідь'));
    await app.tap(tester, find.text('Знаю'));
    expect(find.text('Позначено як вивчене'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 500)); // let the message slide in
    await app.tap(tester, find.text('Скасувати'));

    expect(find.textContaining('з 2'), findsOneWidget);
    expect(await learned(tester, app, 'm1'), isFalse);
    await app.dispose(tester);
  });

  testWidgets('Ще повторю moves the card to the end and hides the answer', (tester) async {
    final app = TestApp();
    await openPractice(tester, app);
    await app.tap(tester, find.text('Показати відповідь'));
    await app.tap(tester, find.text('Ще повторю'));

    expect(find.text('He go'), findsOneWidget);
    expect(find.text('1 з 2'), findsOneWidget);
    expect(find.text('Показати відповідь'), findsOneWidget);
    await app.dispose(tester);
  });

  testWidgets('after the last card the empty message shows', (tester) async {
    final app = TestApp();
    await openPractice(tester, app);
    for (var i = 0; i < 2; i++) {
      await app.tap(tester, find.text('Показати відповідь'));
      await app.tap(tester, find.text('Знаю'));
    }

    expect(find.text('Помилок для повторення поки немає'), findsOneWidget);
    await app.dispose(tester);
  });
}
