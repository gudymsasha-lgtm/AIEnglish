import 'package:drift/drift.dart';

import '../local/app_database.dart';
import '../local/tables.dart';

/// How one local table maps to its Supabase table.
///
/// [toRemote] leaves out `user_id` (the server fills it from the sign-in),
/// `is_dirty` (local only) and `synced_at` (set by the server).
/// [fromRemote] marks the row clean: it already is on the server.
class SyncTable<T extends SyncColumns, R extends DataClass> {
  const SyncTable({
    required this.serverName,
    required this.info,
    required this._toRemote,
    required this._fromRemote,
    required this._idOf,
    required this._updatedAtOf,
    required this._isDirtyOf,
  });

  final String serverName;
  final TableInfo<T, R> info;
  final Map<String, Object?> Function(R row) _toRemote;
  final Insertable<R> Function(Map<String, Object?> json) _fromRemote;
  final String Function(R row) _idOf;
  final DateTime Function(R row) _updatedAtOf;
  final bool Function(R row) _isDirtyOf;

  // Methods (not function fields), so the list of mixed tables can be used
  // through the common SyncTable<SyncColumns, DataClass> type.
  Map<String, Object?> toRemote(R row) => _toRemote(row);
  Insertable<R> fromRemote(Map<String, Object?> json) => _fromRemote(json);
  String idOf(R row) => _idOf(row);
  DateTime updatedAtOf(R row) => _updatedAtOf(row);
  bool isDirtyOf(R row) => _isDirtyOf(row);

  /// The change that marks a row as already on the server.
  Insertable<R> markClean() =>
      RawValuesInsertable<R>({'is_dirty': const Variable(false)});
}

String _time(DateTime t) => t.toUtc().toIso8601String();
String? _timeOrNull(DateTime? t) => t == null ? null : _time(t);
DateTime _parse(Object? v) => DateTime.parse(v! as String).toUtc();
DateTime? _parseOrNull(Object? v) => v == null ? null : _parse(v);

/// All synced tables, parents before children, so the server's foreign keys
/// are satisfied when rows are pushed in this order.
List<SyncTable<SyncColumns, DataClass>> syncTables(AppDatabase db) => [
      SyncTable<$InterviewsTable, Interview>(
        serverName: 'interviews',
        info: db.interviews,
        idOf: (r) => r.id,
        updatedAtOf: (r) => r.updatedAt,
        isDirtyOf: (r) => r.isDirty,
        toRemote: (r) => {
          'id': r.id,
          'position_id': r.positionId,
          'level': r.level,
          'status': r.status,
          'started_at': _time(r.startedAt),
          'finished_at': _timeOrNull(r.finishedAt),
          'score': r.score,
          'feedback': r.feedback,
          'updated_at': _time(r.updatedAt),
        },
        fromRemote: (j) => InterviewsCompanion.insert(
          id: j['id']! as String,
          positionId: j['position_id']! as String,
          level: j['level']! as String,
          status: j['status']! as String,
          startedAt: _parse(j['started_at']),
          finishedAt: Value(_parseOrNull(j['finished_at'])),
          score: Value(j['score'] as int?),
          feedback: Value(j['feedback'] as String?),
          updatedAt: _parse(j['updated_at']),
          isDirty: const Value(false),
        ),
      ),
      SyncTable<$InterviewTurnsTable, InterviewTurn>(
        serverName: 'interview_turns',
        info: db.interviewTurns,
        idOf: (r) => r.id,
        updatedAtOf: (r) => r.updatedAt,
        isDirtyOf: (r) => r.isDirty,
        toRemote: (r) => {
          'id': r.id,
          'interview_id': r.interviewId,
          'order_index': r.orderIndex,
          'question': r.question,
          'answer': r.answer,
          'updated_at': _time(r.updatedAt),
        },
        fromRemote: (j) => InterviewTurnsCompanion.insert(
          id: j['id']! as String,
          interviewId: j['interview_id']! as String,
          orderIndex: j['order_index']! as int,
          question: j['question']! as String,
          answer: Value(j['answer'] as String?),
          updatedAt: _parse(j['updated_at']),
          isDirty: const Value(false),
        ),
      ),
      SyncTable<$MistakesTable, Mistake>(
        serverName: 'mistakes',
        info: db.mistakes,
        idOf: (r) => r.id,
        updatedAtOf: (r) => r.updatedAt,
        isDirtyOf: (r) => r.isDirty,
        toRemote: (r) => {
          'id': r.id,
          'interview_id': r.interviewId,
          'turn_id': r.turnId,
          'original': r.original,
          'corrected': r.corrected,
          'explanation': r.explanation,
          'learned': r.learned,
          'updated_at': _time(r.updatedAt),
        },
        fromRemote: (j) => MistakesCompanion.insert(
          id: j['id']! as String,
          interviewId: j['interview_id']! as String,
          turnId: j['turn_id']! as String,
          original: j['original']! as String,
          corrected: j['corrected']! as String,
          explanation: j['explanation']! as String,
          learned: Value(j['learned']! as bool),
          updatedAt: _parse(j['updated_at']),
          isDirty: const Value(false),
        ),
      ),
      SyncTable<$VocabularyItemsTable, VocabularyItem>(
        serverName: 'vocabulary_items',
        info: db.vocabularyItems,
        idOf: (r) => r.id,
        updatedAtOf: (r) => r.updatedAt,
        isDirtyOf: (r) => r.isDirty,
        toRemote: (r) => {
          'id': r.id,
          'interview_id': r.interviewId,
          'word': r.word,
          'translation': r.translation,
          'example': r.example,
          'learned': r.learned,
          'updated_at': _time(r.updatedAt),
        },
        fromRemote: (j) => VocabularyItemsCompanion.insert(
          id: j['id']! as String,
          interviewId: Value(j['interview_id'] as String?),
          word: j['word']! as String,
          translation: j['translation']! as String,
          example: j['example']! as String,
          learned: Value(j['learned']! as bool),
          updatedAt: _parse(j['updated_at']),
          isDirty: const Value(false),
        ),
      ),
    ];
