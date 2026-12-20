import 'package:drift/drift.dart';

import '../local/app_database.dart';
import '../local/tables.dart';
import 'sync_remote.dart';
import 'sync_tables.dart';

/// Sends local changes to the server and brings server changes back.
///
/// 1. If another user's data is on the phone, it is removed first.
/// 2. Push: rows with `isDirty` are upserted, parents first. A row is marked
///    clean only if it did not change while it was being sent.
/// 3. Pull: rows the server received after the saved cursor, page by page.
///    A local row is replaced unless it has an unsent change that is at least
///    as new as the server's version (newer `updated_at` wins).
///
/// Errors (no network, server error) are thrown to the caller; whatever was
/// done before the error stays correct and the next run continues from there.
class SyncEngine {
  SyncEngine(this._db, this._remote, {this.pushBatch = 200, this.pullPage = 500});

  final AppDatabase _db;
  final SyncRemote _remote;
  final int pushBatch;
  final int pullPage;

  static const ownerKey = 'owner_user_id';
  static String cursorKey(String serverTable) => 'cursor:$serverTable';

  Future<void> sync({required String userId}) async {
    final owner = await _db.readSyncValue(ownerKey);
    if (owner != userId) {
      if (owner != null) await _db.clearUserData();
      await _db.writeSyncValue(ownerKey, userId);
    }

    final tables = syncTables(_db);
    for (final table in tables) {
      await _push(table);
    }
    for (final table in tables) {
      await _pull(table);
    }
  }

  Future<void> _push(SyncTable<SyncColumns, DataClass> table) async {
    final dirty = await (_db.select(table.info)
          ..where((t) => t.isDirty.equals(true)))
        .get();
    for (var start = 0; start < dirty.length; start += pushBatch) {
      final batch = dirty.skip(start).take(pushBatch).toList();
      await _remote.upsert(table.serverName, batch.map(table.toRemote).toList());
      await _db.transaction(() async {
        for (final row in batch) {
          await (_db.update(table.info)
                ..where((t) =>
                    t.id.equals(table.idOf(row)) &
                    t.updatedAt.equals(table.updatedAtOf(row))))
              .write(table.markClean());
        }
      });
    }
  }

  Future<void> _pull(SyncTable<SyncColumns, DataClass> table) async {
    final key = cursorKey(table.serverName);
    var cursor = await _db.readSyncValue(key);
    while (true) {
      final rows =
          await _remote.changedSince(table.serverName, cursor, limit: pullPage);
      if (rows.isEmpty) return;
      await _db.transaction(() async {
        for (final json in rows) {
          final local = await (_db.select(table.info)
                ..where((t) => t.id.equals(json['id']! as String)))
              .getSingleOrNull();
          final serverUpdated =
              DateTime.parse(json['updated_at']! as String).toUtc();
          final keepLocal = local != null &&
              table.isDirtyOf(local) &&
              !serverUpdated.isAfter(table.updatedAtOf(local));
          if (!keepLocal) {
            await _db
                .into(table.info)
                .insertOnConflictUpdate(table.fromRemote(json));
          }
        }
        // Saved as UTC with 'Z' (no '+' to get lost in a URL query).
        cursor = DateTime.parse(rows.last['synced_at']! as String)
            .toUtc()
            .toIso8601String();
        await _db.writeSyncValue(key, cursor!);
      });
      if (rows.length < pullPage) return;
    }
  }
}
