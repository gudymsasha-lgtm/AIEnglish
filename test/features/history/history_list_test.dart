import 'package:ai_english/data/local/app_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';

import '../../test_app.dart';

/// Puts a finished interview with [mistakes] mistakes into the phone's database.
Future<void> addFinished(
  WidgetTester tester,
  TestApp app, {
  String id = 'i1',
  String positionId = 'flutter_dev',
  DateTime? startedAt,
  int mistakes = 0,
}) async {
  final started = startedAt ?? DateTime.utc(2026, 12, 21, 7, 15);
  await tester.runAsync(() async {
    final db = app.db;
    await db.into(db.interviews).insert(InterviewsCompanion.insert(
          id: id, positionId: positionId, level: 'B1', status: 'finished',
          startedAt: started, updatedAt: started));
    await db.into(db.interviewTurns).insert(InterviewTurnsCompanion.insert(
          id: '$id-t0', interviewId: id, orderIndex: 0, question: 'Tell me about yourself.',
          updatedAt: started));
    for (var m = 0; m < mistakes; m++) {
      await db.into(db.mistakes).insert(MistakesCompanion.insert(
            id: '$id-m$m', interviewId: id, turnId: '$id-t0', original: 'I am work',
            corrected: 'I work', explanation: 'Пояснення $m', updatedAt: started));
    }
  });
}

Future<void> cacheTitle(WidgetTester tester, TestApp app, String id, String titleUk) {
  return tester.runAsync(() => app.db.into(app.db.positionTitles).insert(
        PositionTitlesCompanion.insert(id: id, titleUk: titleUk, titleEn: id)));
}

void main() {
  testWidgets('a finished interview shows date, Ukrainian title, level and mistake count', (tester) async {
    final app = TestApp();
    await cacheTitle(tester, app, 'flutter_dev', 'Flutter-розробник');
    final started = DateTime.utc(2026, 12, 21, 7, 15);
    await addFinished(tester, app, startedAt: started, mistakes: 2);
    await app.pump(tester);
    await app.tap(tester, find.text('Історія'));

    expect(find.text('Flutter-розробник'), findsOneWidget);
    final date = DateFormat.yMMMd('uk').add_Hm().format(started.toLocal());
    expect(find.text('$date · B1'), findsOneWidget);
    expect(find.text('Помилок: 2'), findsOneWidget);
    await app.dispose(tester);
  });

  testWidgets('no mistakes reads "Без помилок"', (tester) async {
    final app = TestApp();
    await addFinished(tester, app);
    await app.pump(tester);
    await app.tap(tester, find.text('Історія'));

    expect(find.text('Без помилок'), findsOneWidget);
    await app.dispose(tester);
  });

  testWidgets('a position not in the cache shows its id', (tester) async {
    final app = TestApp();
    await addFinished(tester, app, positionId: 'sales_manager');
    await app.pump(tester);
    await app.tap(tester, find.text('Історія'));

    expect(find.text('sales_manager'), findsOneWidget);
    await app.dispose(tester);
  });
}
