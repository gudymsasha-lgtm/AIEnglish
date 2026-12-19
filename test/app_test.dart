import 'package:ai_english/app.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('app starts on home screen in Ukrainian', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: AiEnglishApp()));
    await tester.pumpAndSettle();
    expect(find.text('Нова співбесіда'), findsWidgets);
  });

  testWidgets('bottom navigation opens Practice', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: AiEnglishApp()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Повторення'));
    await tester.pumpAndSettle();
    expect(find.text('Помилок для повторення поки немає'), findsOneWidget);
  });

  testWidgets('bottom navigation opens History', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: AiEnglishApp()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Історія'));
    await tester.pumpAndSettle();
    expect(find.text("Тут з'являться твої співбесіди"), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
}
