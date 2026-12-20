import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

/// Interviews per user per UTC day. The server enforces it; the app only shows it.
const dailyInterviewLimit = 3;

/// A job position the user can train for (list lives on the server).
class Position {
  const Position({required this.id, required this.titleUk, required this.titleEn});

  final String id;
  final String titleUk;
  final String titleEn;
}

/// Positions and today's remaining interviews, read from Supabase.
/// Both need the network; the start screen explains when it is missing.
class PositionsRepository {
  PositionsRepository(this._client, {DateTime Function()? now})
      : _now = now ?? DateTime.now;

  final SupabaseClient _client;
  final DateTime Function() _now;

  Future<List<Position>> fetch() async {
    final rows = await _client
        .from('positions')
        .select('id, title_uk, title_en')
        .order('sort_order', ascending: true);
    return [
      for (final row in rows)
        Position(
          id: row['id'] as String,
          titleUk: row['title_uk'] as String,
          titleEn: row['title_en'] as String,
        ),
    ];
  }

  /// How many interviews can still be started today (UTC day, as the server counts).
  Future<int> remainingToday() async {
    final row = await _client
        .from('usage_daily')
        .select('interviews_started')
        .eq('day', _utcDay(_now()))
        .maybeSingle();
    final started = (row?['interviews_started'] as int?) ?? 0;
    return (dailyInterviewLimit - started).clamp(0, dailyInterviewLimit);
  }

  static String _utcDay(DateTime time) {
    final utc = time.toUtc();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${utc.year}-${two(utc.month)}-${two(utc.day)}';
  }
}
