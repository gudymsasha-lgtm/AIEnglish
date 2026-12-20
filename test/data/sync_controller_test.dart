import 'dart:async';

import 'package:ai_english/data/sync/sync_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('does nothing when signed out', () async {
    var runs = 0;
    final controller = SyncController(
      sync: (_) async => runs++,
      currentUserId: () => null,
    );

    expect(await controller.syncNow(), isFalse);
    expect(runs, 0);
  });

  test('syncs as the signed-in user', () async {
    final users = <String>[];
    final controller = SyncController(
      sync: (id) async => users.add(id),
      currentUserId: () => 'u1',
    );

    expect(await controller.syncNow(), isTrue);
    expect(users, ['u1']);
  });

  test('a second call while syncing waits and runs once more after', () async {
    final gate = Completer<void>();
    var runs = 0;
    final controller = SyncController(
      sync: (_) async {
        runs++;
        if (runs == 1) await gate.future;
      },
      currentUserId: () => 'u1',
    );

    final first = controller.syncNow();
    final second = controller.syncNow();
    final third = controller.syncNow();
    expect(runs, 1);
    gate.complete();

    expect(await Future.wait([first, second, third]), [true, true, true]);
    expect(runs, 2, reason: 'changes made during the first run go in one more run');
  });

  test('returns false and keeps working after an error', () async {
    var fail = true;
    final controller = SyncController(
      sync: (_) async {
        if (fail) throw Exception('network down');
      },
      currentUserId: () => 'u1',
    );

    expect(await controller.syncNow(), isFalse);
    fail = false;
    expect(await controller.syncNow(), isTrue);
  });
}
