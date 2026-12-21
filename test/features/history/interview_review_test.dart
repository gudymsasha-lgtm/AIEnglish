import 'package:ai_english/data/local/app_database.dart';
import 'package:drift/drift.dart' show Value;
import 'package:ai_english/router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../test_app.dart';
import 'history_list_test.dart' show cacheTitle;

const _mark = 'Є помилка: натисни, щоб побачити, як краще';

/// A finished interview: two questions, the first answered with one mistake,
/// the second left without an answer.
Future<void> addConversation(WidgetTester tester, TestApp app) {
  final t = DateTime.utc(2026, 12, 21, 7, 15);
  return tester.runAsync(() async {
    final db = app.db;
    await db.into(db.interviews).insert(InterviewsCompanion.insert(
          id: 'i1', positionId: 'flutter_dev', level: 'B1', status: 'finished', startedAt: t, updatedAt: t));
    await db.into(db.interviewTurns).insert(InterviewTurnsCompanion.insert(
          id: 't0', interviewId: 'i1', orderIndex: 0, question: 'Tell me about yourself.',
          answer: const Value('I am work as developer.'), updatedAt: t));
    await db.into(db.interviewTurns).insert(InterviewTurnsCompanion.insert(
          id: 't1', interviewId: 'i1', orderIndex: 1, question: 'Why Flutter?', updatedAt: t));
    await db.into(db.mistakes).insert(MistakesCompanion.insert(
          id: 'm0', interviewId: 'i1', turnId: 't0', original: 'I am work', corrected: 'I work',
          explanation: 'Після am не ставимо дієслово work.', updatedAt: t));
  });
}

Future<void> openFromHistory(WidgetTester tester, TestApp app) async {
  await cacheTitle(tester, app, 'flutter_dev', 'Flutter-розробник');
  await addConversation(tester, app);
  await app.pump(tester);
  await app.tap(tester, find.text('Історія'));
  await app.tap(tester, find.text('Flutter-розробник'));
}

void main() {
  testWidgets('tapping a history item opens the whole conversation', (tester) async {
    final app = TestApp();
    await openFromHistory(tester, app);

    expect(find.text('Tell me about yourself.'), findsOneWidget);
    expect(find.text('I am work as developer.'), findsOneWidget);
    expect(find.text('Why Flutter?'), findsOneWidget);
    expect(find.byTooltip(_mark), findsOneWidget);
    expect(find.widgetWithText(AppBar, 'Flutter-розробник'), findsOneWidget);
    await app.dispose(tester);
  });

  testWidgets('the ⚠ mark opens the better phrase', (tester) async {
    final app = TestApp();
    await openFromHistory(tester, app);
    await app.tap(tester, find.byTooltip(_mark));

    expect(find.text('Як краще'), findsOneWidget);
    expect(find.text('I work'), findsOneWidget);
    expect(find.text('Після am не ставимо дієслово work.'), findsOneWidget);
    await app.dispose(tester);
  });

  testWidgets('an interview that does not exist shows a message', (tester) async {
    final app = TestApp();
    await app.pump(tester);
    final context = tester.element(find.byType(Scaffold).first);
    ProviderScope.containerOf(context).read(routerProvider).push('/history/nope');
    await app.settle(tester);

    expect(find.text('Співбесіду не знайдено'), findsOneWidget);
    await app.dispose(tester);
  });
}
