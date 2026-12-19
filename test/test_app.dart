import 'package:ai_english/app.dart';
import 'package:ai_english/data/local/app_database.dart';
import 'package:ai_english/data/local/database_provider.dart';
import 'package:ai_english/features/auth/auth_providers.dart';
import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'features/auth/fake_auth_repository.dart';

/// The whole app with an in-memory database and a fake sign-in.
class TestApp {
  TestApp({bool signedIn = true})
      : auth = FakeAuthRepository(
            signedIn: signedIn ? FakeAuthRepository.testUser : null),
        // closeStreamsSynchronously: stream cleanup must not rely on timers
        // that the widget test's fake clock never runs.
        db = AppDatabase(DatabaseConnection(NativeDatabase.memory(),
            closeStreamsSynchronously: true));

  final FakeAuthRepository auth;
  final AppDatabase db;

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        authRepositoryProvider.overrideWithValue(auth),
      ],
      child: const AiEnglishApp(),
    ));
    await settle(tester);
  }

  /// Drift and auth streams answer outside the test's fake clock, so let real
  /// time pass and redraw. (pumpAndSettle would spin forever on a spinner.)
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await settle(tester);
  }

  /// Unmount the app before closing the database, so no stream query is left
  /// waiting on a closed database.
  Future<void> dispose(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(db.close);
  }
}
