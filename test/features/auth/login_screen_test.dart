import 'package:ai_english/features/auth/auth_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../test_app.dart';

void main() {
  Future<void> fillForm(WidgetTester tester, String email, String password) async {
    await tester.enterText(find.widgetWithText(TextFormField, 'Пошта'), email);
    await tester.enterText(find.widgetWithText(TextFormField, 'Пароль'), password);
  }

  testWidgets('no user opens login screen', (tester) async {
    final app = TestApp(signedIn: false);
    await app.pump(tester);
    expect(find.text('Вхід'), findsOneWidget);
    expect(find.text('Нова співбесіда'), findsNothing);
    await app.dispose(tester);
  });

  testWidgets('successful sign in opens home', (tester) async {
    final app = TestApp(signedIn: false);
    await app.pump(tester);
    await fillForm(tester, 'alex@test.local', 'password123');
    await app.tap(tester, find.text('Увійти'));
    expect(find.text('Нова співбесіда'), findsWidgets);
    expect(find.text('Вхід'), findsNothing);
    await app.dispose(tester);
  });

  testWidgets('wrong password shows Ukrainian message', (tester) async {
    final app = TestApp(signedIn: false);
    await app.pump(tester);
    app.auth.nextFailure = const AuthFailure(AuthFailureCode.invalidCredentials);
    await fillForm(tester, 'alex@test.local', 'password123');
    await app.tap(tester, find.text('Увійти'));
    expect(find.text('Неправильна пошта або пароль'), findsOneWidget);

    app.auth.nextFailure = const AuthFailure(AuthFailureCode.network);
    await app.tap(tester, find.text('Увійти'));
    expect(find.text("Немає з'єднання з інтернетом. Спробуй ще раз"),
        findsOneWidget);
    expect(find.text('Вхід'), findsOneWidget);
    await app.dispose(tester);
  });

  testWidgets('email already in use on sign up', (tester) async {
    final app = TestApp(signedIn: false);
    await app.pump(tester);
    app.auth.nextFailure = const AuthFailure(AuthFailureCode.emailInUse);
    await fillForm(tester, 'alex@test.local', 'password123');
    await app.tap(tester, find.text('Створити акаунт'));
    expect(find.text('Акаунт з такою поштою вже є'), findsOneWidget);
    await app.dispose(tester);
  });

  testWidgets('invalid email is rejected before calling server', (tester) async {
    final app = TestApp(signedIn: false);
    await app.pump(tester);
    await fillForm(tester, 'abc', 'password123');
    await app.tap(tester, find.text('Увійти'));
    expect(find.text('Введи правильну пошту'), findsOneWidget);
    expect(app.auth.calls, 0);

    await fillForm(tester, 'alex@test.local', '123');
    await app.tap(tester, find.text('Увійти'));
    expect(find.text('Мінімум 8 символів'), findsOneWidget);
    expect(app.auth.calls, 0);
    await app.dispose(tester);
  });

  testWidgets('cancelled Google sign in shows nothing', (tester) async {
    final app = TestApp(signedIn: false);
    await app.pump(tester);
    app.auth.googleCancels = true;
    await app.tap(tester, find.text('Увійти через Google'));
    expect(app.auth.calls, 1);
    expect(find.text('Вхід'), findsOneWidget);
    expect(find.text('Щось пішло не так. Спробуй ще раз'), findsNothing);
    await app.dispose(tester);
  });

  testWidgets('sign out returns to login from practice', (tester) async {
    final app = TestApp();
    await app.pump(tester);
    await app.tap(tester, find.text('Повторення'));
    await app.auth.signOut();
    await app.settle(tester);
    expect(find.text('Вхід'), findsOneWidget);
    await app.dispose(tester);
  });

  testWidgets('sign out button on home', (tester) async {
    final app = TestApp();
    await app.pump(tester);
    await app.tap(tester, find.byTooltip('Вийти'));
    expect(find.text('Вхід'), findsOneWidget);
    await app.dispose(tester);
  });
}
