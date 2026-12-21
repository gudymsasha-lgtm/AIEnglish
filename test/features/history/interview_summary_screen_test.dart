import 'package:ai_english/data/local/app_database.dart';
import 'package:ai_english/features/interview/interview_api.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

import '../../test_app.dart';
import 'history_list_test.dart' show cacheTitle;

final _t = DateTime.utc(2026, 12, 21, 7, 15);

/// A finished interview with one answered question (or none).
Future<void> addFinished(WidgetTester tester, TestApp app,
    {bool answered = true, int? score, String? feedback}) {
  return tester.runAsync(() async {
    final db = app.db;
    await db.into(db.interviews).insert(InterviewsCompanion.insert(
          id: 'i1', positionId: 'flutter_dev', level: 'B1', status: 'finished', startedAt: _t,
          score: Value(score), feedback: Value(feedback), updatedAt: _t));
    await db.into(db.interviewTurns).insert(InterviewTurnsCompanion.insert(
          id: 't0', interviewId: 'i1', orderIndex: 0, question: 'Tell me about yourself.',
          answer: Value(answered ? 'I am work as developer.' : null), updatedAt: _t));
  });
}

Future<void> openInterview(WidgetTester tester, TestApp app) async {
  await cacheTitle(tester, app, 'flutter_dev', 'Flutter-розробник');
  await app.pump(tester);
  await app.tap(tester, find.text('Історія'));
  await app.tap(tester, find.text('Flutter-розробник'));
  await app.settle(tester);
}

void main() {
  testWidgets('a finished interview without a summary gets one and shows it', (tester) async {
    final app = TestApp();
    await addFinished(tester, app);
    await openInterview(tester, app);

    expect(find.text('Оцінка: 7 з 10'), findsOneWidget);
    expect(find.text(app.api.summaryResult.feedback), findsOneWidget);
    expect(find.text('deadline — термін'), findsOneWidget);
    final words = await tester.runAsync(() => app.db.select(app.db.vocabularyItems).get());
    expect(words!.single.interviewId, 'i1');
    await app.dispose(tester);
  });

  testWidgets('a stored summary is shown without calling the AI', (tester) async {
    final app = TestApp();
    await addFinished(tester, app, score: 9, feedback: 'Чудово.');
    await openInterview(tester, app);

    expect(find.text('Оцінка: 9 з 10'), findsOneWidget);
    expect(find.text('Чудово.'), findsOneWidget);
    expect(app.api.summaryCalls, isEmpty);
    await app.dispose(tester);
  });

  testWidgets('no internet shows the offline message and retry works', (tester) async {
    final app = TestApp();
    app.api.failNext = InterviewApiError.network;
    await addFinished(tester, app);
    await openInterview(tester, app);

    expect(find.text("Підсумок з'явиться, коли буде інтернет"), findsOneWidget);
    expect(find.text('I am work as developer.'), findsOneWidget);
    await app.tap(tester, find.text('Спробувати ще раз'));
    await app.settle(tester);
    expect(find.text('Оцінка: 7 з 10'), findsOneWidget);
    await app.dispose(tester);
  });

  testWidgets('the AI call limit shows its message without retry', (tester) async {
    final app = TestApp();
    app.api.failNext = InterviewApiError.notAllowed;
    await addFinished(tester, app);
    await openInterview(tester, app);

    expect(find.text('Для цієї співбесіди вичерпано звернення до AI'), findsOneWidget);
    expect(find.text('Спробувати ще раз'), findsNothing);
    await app.dispose(tester);
  });

  testWidgets('an interview without answers shows no summary', (tester) async {
    final app = TestApp();
    await addFinished(tester, app, answered: false);
    await openInterview(tester, app);

    expect(find.text('Підсумок'), findsNothing);
    expect(find.text('Готую підсумок…'), findsNothing);
    expect(app.api.summaryCalls, isEmpty);
    await app.dispose(tester);
  });

  testWidgets('a summarized interview shows its score in the history list', (tester) async {
    final app = TestApp();
    await addFinished(tester, app, score: 8, feedback: 'Добре.');
    await cacheTitle(tester, app, 'flutter_dev', 'Flutter-розробник');
    await app.pump(tester);
    await app.tap(tester, find.text('Історія'));

    expect(find.textContaining('· B1 · 8/10'), findsOneWidget);
    await app.dispose(tester);
  });
}
