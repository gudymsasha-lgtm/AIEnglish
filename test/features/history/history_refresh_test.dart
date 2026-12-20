import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../test_app.dart';

void main() {
  Future<void> openHistory(WidgetTester tester, TestApp app) async {
    await app.pump(tester);
    await app.tap(tester, find.text('Історія'));
  }

  Future<void> pullDown(WidgetTester tester, TestApp app) async {
    await tester.fling(find.byType(Scrollable).first, const Offset(0, 400), 1000);
    await tester.pump(); // start the refresh
    await app.settle(tester);
    await tester.pump(const Duration(seconds: 1)); // finish the indicator
  }

  testWidgets('sync runs once when the app opens signed in', (tester) async {
    final app = TestApp();
    await app.pump(tester);

    expect(app.syncCalls, 1);
    await app.dispose(tester);
  });

  testWidgets('pulling the history list down syncs', (tester) async {
    final app = TestApp();
    await openHistory(tester, app);
    final before = app.syncCalls;

    await pullDown(tester, app);

    expect(app.syncCalls, before + 1);
    expect(find.text('Не вдалося синхронізувати. Спробуємо пізніше'), findsNothing);
    await app.dispose(tester);
  });

  testWidgets('a failed sync shows a short message', (tester) async {
    final app = TestApp();
    await openHistory(tester, app);
    app.syncFails = true;

    await pullDown(tester, app);

    expect(find.text('Не вдалося синхронізувати. Спробуємо пізніше'), findsOneWidget);
    await app.dispose(tester);
  });

  testWidgets('sync runs again when the network comes back', (tester) async {
    final app = TestApp();
    await app.pump(tester);
    final before = app.syncCalls;

    app.online.add(false);
    await app.settle(tester);
    expect(app.syncCalls, before, reason: 'going offline does not sync');
    app.online.add(true);
    await app.settle(tester);

    expect(app.syncCalls, before + 1);
    await app.dispose(tester);
  });
}
