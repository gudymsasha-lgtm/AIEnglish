import 'package:ai_english/features/auth/auth_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../test_app.dart';

void main() {
  const google = 'Увійти через Google';

  testWidgets('no user opens login screen with Google only', (tester) async {
    final app = TestApp(signedIn: false);
    await app.pump(tester);
    expect(find.text('Вхід'), findsNothing, reason: 'no title bar on the login screen');
    expect(find.text(google), findsOneWidget);
    expect(find.byKey(const Key('google-logo')), findsOneWidget);
    expect(find.byType(TextField), findsNothing, reason: 'no email or password');
    expect(find.text('Нова співбесіда'), findsNothing);
    await app.dispose(tester);
  });

  testWidgets('Google sign in opens home', (tester) async {
    final app = TestApp(signedIn: false);
    await app.pump(tester);
    await app.tap(tester, find.text(google));
    expect(find.text('Нова співбесіда'), findsWidgets);
    expect(find.text(google), findsNothing);
    await app.dispose(tester);
  });

  testWidgets('no connection shows Ukrainian message', (tester) async {
    final app = TestApp(signedIn: false);
    await app.pump(tester);
    app.auth.nextFailure = const AuthFailure(AuthFailureCode.network);
    await app.tap(tester, find.text(google));
    expect(find.text("Немає з'єднання з інтернетом. Спробуй ще раз"),
        findsOneWidget);
    expect(find.text(google), findsOneWidget);
    await app.dispose(tester);
  });

  testWidgets('cancelled Google sign in shows nothing', (tester) async {
    final app = TestApp(signedIn: false);
    await app.pump(tester);
    app.auth.googleCancels = true;
    await app.tap(tester, find.text(google));
    expect(app.auth.calls, 1);
    expect(find.text(google), findsOneWidget);
    expect(find.text('Щось пішло не так. Спробуй ще раз'), findsNothing);
    await app.dispose(tester);
  });

  testWidgets('sign out returns to login from practice', (tester) async {
    final app = TestApp();
    await app.pump(tester);
    await app.tap(tester, find.text('Повторення'));
    await app.auth.signOut();
    await app.settle(tester);
    expect(find.text(google), findsOneWidget);
    await app.dispose(tester);
  });

  testWidgets('sign out button on home', (tester) async {
    final app = TestApp();
    await app.pump(tester);
    await app.tap(tester, find.byTooltip('Вийти'));
    expect(find.text(google), findsOneWidget);
    await app.dispose(tester);
  });
}
