/// The server side of sync, kept behind an interface so tests can use a fake.
abstract interface class SyncRemote {
  /// Inserts or updates [rows] of [table] by `id`.
  Future<void> upsert(String table, List<Map<String, Object?>> rows);

  /// The signed-in user's rows of [table] that reached the server after
  /// [cursor] (a `synced_at` value from an earlier page; `null` = from the
  /// start), oldest first, at most [limit]. Every row includes `synced_at`.
  Future<List<Map<String, Object?>>> changedSince(
    String table,
    String? cursor, {
    int limit = 500,
  });
}
