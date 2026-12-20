import 'package:supabase_flutter/supabase_flutter.dart';

import 'sync_remote.dart';

/// [SyncRemote] on Supabase. Row Level Security limits every query to the
/// signed-in user's rows, so no `user_id` filter is needed here.
class SupabaseSyncRemote implements SyncRemote {
  SupabaseSyncRemote(this._client);

  final SupabaseClient _client;

  @override
  Future<void> upsert(String table, List<Map<String, Object?>> rows) async {
    if (rows.isEmpty) return;
    await _client.from(table).upsert(rows, onConflict: 'id');
  }

  @override
  Future<List<Map<String, Object?>>> changedSince(
    String table,
    String? cursor, {
    int limit = 500,
  }) async {
    var query = _client.from(table).select();
    if (cursor != null) query = query.gt('synced_at', cursor);
    final rows = await query.order('synced_at', ascending: true).limit(limit);
    return rows;
  }
}
