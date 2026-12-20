import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/auth/auth_providers.dart';
import '../local/database_provider.dart';
import 'supabase_sync_remote.dart';
import 'sync_controller.dart';
import 'sync_engine.dart';

/// Starts sync for the signed-in user. Tests override it with a fake.
final syncControllerProvider = Provider<SyncController>((ref) {
  final engine = SyncEngine(
    ref.watch(appDatabaseProvider),
    SupabaseSyncRemote(Supabase.instance.client),
  );
  return SyncController(
    sync: (userId) => engine.sync(userId: userId),
    currentUserId: () => ref.read(authRepositoryProvider).currentUser?.id,
  );
});

/// `true` when the phone has a network connection, `false` when not.
/// Tests override it with their own stream.
final onlineChangesProvider = Provider<Stream<bool>>(
  (ref) => Connectivity().onConnectivityChanged.map(
        (results) => results.any((r) => r != ConnectivityResult.none),
      ),
);

/// Runs sync when a user signs in (also at app start, signed in), when the
/// network comes back and when the app returns to the screen.
final syncTriggersProvider = Provider<void>((ref) {
  void sync() => unawaited(ref.read(syncControllerProvider).syncNow());

  String? lastUserId;
  final authSub =
      ref.watch(authRepositoryProvider).authStateChanges().listen((user) {
    if (user != null && user.id != lastUserId) sync();
    lastUserId = user?.id;
  });

  var wasOnline = true;
  final onlineSub = ref.watch(onlineChangesProvider).listen((online) {
    if (online && !wasOnline) sync();
    wasOnline = online;
  });

  final lifecycle = AppLifecycleListener(onResume: sync);

  ref.onDispose(() {
    authSub.cancel();
    onlineSub.cancel();
    lifecycle.dispose();
  });
});
