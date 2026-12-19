import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_app.dart';

void main() {
  testWidgets('app starts on home screen in Ukrainian', (tester) async {
    final app = TestApp();
    await app.pump(tester);
    expect(find.text('Нова співбесіда'), findsWidgets);
    await app.dispose(tester);
  });

  testWidgets('empty practice shows empty state', (tester) async {
    final app = TestApp();
    await app.pump(tester);
    await app.tap(tester, find.text('Повторення'));
    expect(find.text('Помилок для повторення поки немає'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await app.dispose(tester);
  });

  testWidgets('empty history shows empty state', (tester) async {
    final app = TestApp();
    await app.pump(tester);
    await app.tap(tester, find.text('Історія'));
    expect(find.text("Тут з'являться твої співбесіди"), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await app.dispose(tester);
  });
}
