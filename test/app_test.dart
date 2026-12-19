import 'package:ai_english/app.dart';
import 'package:ai_english/data/local/app_database.dart';
import 'package:ai_english/data/local/database_provider.dart';
import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;

  // closeStreamsSynchronously: stream cleanup must not rely on timers that the
  // widget test's fake clock never runs.
  setUp(() => db = AppDatabase(DatabaseConnection(NativeDatabase.memory(),
      closeStreamsSynchronously: true)));

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [appDatabaseProvider.overrideWithValue(db)],
      child: const AiEnglishApp(),
    ));
    await tester.pumpAndSettle();
  }

  // Opens a tab. Drift answers queries outside the test's fake clock, so the
  // test lets real time pass for the first stream result, then redraws.
  // (pumpAndSettle would spin forever on the loading indicator.)
  Future<void> openTab(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
  }

  // Unmount the app before closing the database, so no stream query is left
  // waiting on a closed database.
  Future<void> tearDownApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(db.close);
  }

  testWidgets('app starts on home screen in Ukrainian', (tester) async {
    await pumpApp(tester);
    expect(find.text('Нова співбесіда'), findsWidgets);
    await tearDownApp(tester);
  });

  testWidgets('empty practice shows empty state', (tester) async {
    await pumpApp(tester);
    await openTab(tester, 'Повторення');
    expect(find.text('Помилок для повторення поки немає'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tearDownApp(tester);
  });

  testWidgets('empty history shows empty state', (tester) async {
    await pumpApp(tester);
    await openTab(tester, 'Історія');
    expect(find.text("Тут з'являться твої співбесіди"), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tearDownApp(tester);
  });
}
