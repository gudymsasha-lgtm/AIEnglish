import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../test_app.dart';

void main() {
  testWidgets("coming back to the app refreshes today's count", (tester) async {
    final app = TestApp();
    app.remainingToday = 0;
    await app.pump(tester);
    expect(find.text('Сьогодні лишилось: 0 з 3'), findsOneWidget);

    app.remainingToday = 3; // a new UTC day started while the app was in the background
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await app.settle(tester);

    expect(find.text('Сьогодні лишилось: 3 з 3'), findsOneWidget);
    await app.dispose(tester);
  });
}
