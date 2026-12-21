import 'dart:async';

import 'package:ai_english/app.dart';
import 'package:ai_english/data/local/app_database.dart';
import 'package:ai_english/data/local/database_provider.dart';
import 'package:ai_english/data/sync/sync_controller.dart';
import 'package:ai_english/data/sync/sync_providers.dart';
import 'package:ai_english/features/auth/auth_providers.dart';
import 'package:ai_english/features/interview/interview_providers.dart';
import 'package:ai_english/features/interview/positions_repository.dart';
import 'package:ai_english/features/interview/voice/voice_providers.dart';
import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'features/auth/fake_auth_repository.dart';
import 'features/interview/fake_interview_api.dart';
import 'features/interview/fake_voice.dart';

/// The whole app with an in-memory database, a fake sign-in and a fake sync.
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

  /// How many times the app asked to sync, and whether that sync fails.
  int syncCalls = 0;
  bool syncFails = false;

  /// The AI interviewer, the voice and the server lists the app sees.
  final api = FakeInterviewApi();
  final recognizer = FakeSpeechRecognizer();
  final speaker = FakeSpeaker();
  List<Position> positions = const [
    Position(id: 'flutter_dev', titleUk: 'Flutter-розробник', titleEn: 'Flutter developer'),
    Position(id: 'waiter', titleUk: 'Офіціант', titleEn: 'Waiter'),
  ];
  int remainingToday = 3;

  /// The server lists (positions, today's limit) cannot be loaded: no internet.
  bool serverListsFail = false;

  /// Network state the app sees: add `false` (offline) or `true` (online).
  final online = StreamController<bool>.broadcast();

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        authRepositoryProvider.overrideWithValue(auth),
        onlineChangesProvider.overrideWithValue(online.stream),
        interviewApiProvider.overrideWithValue(api),
        speechRecognizerProvider.overrideWithValue(recognizer),
        speakerProvider.overrideWithValue(speaker),
        positionsProvider.overrideWith((ref) async {
          if (serverListsFail) throw Exception('offline');
          return positions;
        }),
        remainingTodayProvider.overrideWith((ref) async {
          if (serverListsFail) throw Exception('offline');
          return remainingToday;
        }),
        syncControllerProvider.overrideWithValue(SyncController(
          sync: (_) async {
            syncCalls++;
            if (syncFails) throw Exception('sync failed');
          },
          currentUserId: () => auth.currentUser?.id,
        )),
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

  /// Taps and then lets an opening or closing menu or dialog finish its animation.
  Future<void> tapAndWait(WidgetTester tester, Finder finder) async {
    await tap(tester, finder);
    await tester.pump(const Duration(milliseconds: 400));
    await settle(tester);
  }

  /// Opens the menu on the start screen and picks [item].
  Future<void> openMenu(WidgetTester tester, String item) async {
    await tapAndWait(tester, find.byTooltip('Меню'));
    await tapAndWait(tester, find.text(item));
  }

  /// Unmount the app before closing the database, so no stream query is left
  /// waiting on a closed database.
  Future<void> dispose(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(db.close);
  }

  /// Opens the position list on the start screen and picks [title].
  Future<void> pickPosition(WidgetTester tester, String title) async {
    await tap(tester, find.byKey(const Key('position')));
    await tester.pump(const Duration(milliseconds: 300)); // menu opens
    await tap(tester, find.text(title).last);
    await tester.pump(const Duration(milliseconds: 300)); // menu closes
  }
}
