import 'package:ai_english/data/sync/sync_remote.dart';

/// In-memory server. Like the real one, it stamps `synced_at` on every write
/// and keeps the newer `updated_at` when an older change arrives later.
class FakeSyncRemote implements SyncRemote {
  final tables = <String, Map<String, Map<String, Object?>>>{};
  final upsertCalls = <String>[];
  int _clock = 0;

  /// Runs inside the next [upsert], before it is stored (e.g. edit a row).
  Future<void> Function()? onNextUpsert;

  /// Makes the next call throw, like a lost connection.
  bool failNext = false;

  String _tick() => '2026-12-20T00:00:${(_clock++).toString().padLeft(2, '0')}.000000+00:00';

  /// Puts a row on the "server" as if another device had sent it.
  void seed(String table, Map<String, Object?> row) {
    tables.putIfAbsent(table, () => {})[row['id']! as String] = {
      ...row,
      'synced_at': _tick(),
    };
  }

  void _maybeFail() {
    if (failNext) {
      failNext = false;
      throw Exception('network down');
    }
  }

  @override
  Future<void> upsert(String table, List<Map<String, Object?>> rows) async {
    _maybeFail();
    upsertCalls.add(table);
    final hook = onNextUpsert;
    onNextUpsert = null;
    if (hook != null) await hook();
    final stored = tables.putIfAbsent(table, () => {});
    for (final row in rows) {
      final old = stored[row['id']];
      if (old != null &&
          DateTime.parse(row['updated_at']! as String)
              .isBefore(DateTime.parse(old['updated_at']! as String))) {
        continue;
      }
      stored[row['id']! as String] = {...row, 'synced_at': _tick()};
    }
  }

  @override
  Future<List<Map<String, Object?>>> changedSince(
    String table,
    String? cursor, {
    int limit = 500,
  }) async {
    _maybeFail();
    final rows = (tables[table]?.values.toList() ?? [])
      ..sort((a, b) =>
          (a['synced_at']! as String).compareTo(b['synced_at']! as String));
    return rows
        .where((r) =>
            cursor == null ||
            DateTime.parse(r['synced_at']! as String)
                .isAfter(DateTime.parse(cursor)))
        .take(limit)
        .map((r) => {...r})
        .toList();
  }
}
