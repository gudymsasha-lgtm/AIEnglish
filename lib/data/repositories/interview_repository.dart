import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../local/app_database.dart';

/// Interviews and their question/answer turns in the local database.
/// Every change sets `updatedAt` and `isDirty`, so sync can pick it up.
class InterviewRepository {
  InterviewRepository(
    this._db, {
    DateTime Function()? now,
    String Function()? newId,
  })  : _now = now ?? (() => DateTime.now().toUtc()),
        _newId = newId ?? const Uuid().v4;

  final AppDatabase _db;
  final DateTime Function() _now;
  final String Function() _newId;

  /// Starts a new interview. Only one interview can be in progress: an
  /// unfinished one is marked `abandoned` first, so it never stays hidden.
  Future<String> startInterview({
    required String positionId,
    required String level,
  }) {
    return _db.transaction(() async {
      final id = _newId();
      final now = _now();
      await (_db.update(_db.interviews)
            ..where((i) => i.status.equals('inProgress')))
          .write(InterviewsCompanion(
        status: const Value('abandoned'),
        updatedAt: Value(now),
        isDirty: const Value(true),
      ));
      await _db.into(_db.interviews).insert(InterviewsCompanion.insert(
            id: id,
            positionId: positionId,
            level: level,
            status: 'inProgress',
            startedAt: now,
            updatedAt: now,
          ));
      return id;
    });
  }

  /// Adds the interviewer's next question; its place is after all others.
  Future<String> addTurn({
    required String interviewId,
    required String question,
  }) {
    return _db.transaction(() async {
      final count = _db.interviewTurns.id.count();
      final existing = await (_db.selectOnly(_db.interviewTurns)
            ..addColumns([count])
            ..where(_db.interviewTurns.interviewId.equals(interviewId)))
          .map((row) => row.read(count)!)
          .getSingle();
      final id = _newId();
      await _db.into(_db.interviewTurns).insert(InterviewTurnsCompanion.insert(
            id: id,
            interviewId: interviewId,
            orderIndex: existing,
            question: question,
            updatedAt: _now(),
          ));
      return id;
    });
  }

  Future<void> saveAnswer({required String turnId, required String answer}) {
    return (_db.update(_db.interviewTurns)..where((t) => t.id.equals(turnId)))
        .write(InterviewTurnsCompanion(
      answer: Value(answer),
      updatedAt: Value(_now()),
      isDirty: const Value(true),
    ));
  }

  Future<void> finishInterview(String interviewId, {int? score}) {
    final now = _now();
    return (_db.update(_db.interviews)..where((i) => i.id.equals(interviewId)))
        .write(InterviewsCompanion(
      status: const Value('finished'),
      finishedAt: Value(now),
      score: Value(score),
      updatedAt: Value(now),
      isDirty: const Value(true),
    ));
  }

  /// Stores the AI summary of a finished interview.
  Future<void> saveSummary(String interviewId, {required int score, required String feedback}) {
    return (_db.update(_db.interviews)..where((i) => i.id.equals(interviewId)))
        .write(InterviewsCompanion(
      score: Value(score),
      feedback: Value(feedback),
      updatedAt: Value(_now()),
      isDirty: const Value(true),
    ));
  }

    /// Marks an interview as given up (for example, the daily limit was reached).
  Future<void> abandonInterview(String interviewId) {
    return (_db.update(_db.interviews)..where((i) => i.id.equals(interviewId)))
        .write(InterviewsCompanion(
      status: const Value('abandoned'),
      updatedAt: Value(_now()),
      isDirty: const Value(true),
    ));
  }

  Future<Interview?> interviewById(String interviewId) {
    return (_db.select(_db.interviews)..where((i) => i.id.equals(interviewId)))
        .getSingleOrNull();
  }

  /// The most recently started interview that was not finished, if any.
  Future<Interview?> findUnfinished() {
    return (_db.select(_db.interviews)
          ..where((i) => i.status.equals('inProgress'))
          ..orderBy([(i) => OrderingTerm.desc(i.startedAt)])
          ..limit(1))
        .getSingleOrNull();
  }

  /// Like [findUnfinished], but updates whenever interviews change.
  Stream<Interview?> watchUnfinished() {
    return (_db.select(_db.interviews)
          ..where((i) => i.status.equals('inProgress'))
          ..orderBy([(i) => OrderingTerm.desc(i.startedAt)])
          ..limit(1))
        .watchSingleOrNull();
  }

  Future<List<InterviewTurn>> turnsOf(String interviewId) {
    return (_db.select(_db.interviewTurns)
          ..where((t) => t.interviewId.equals(interviewId))
          ..orderBy([(t) => OrderingTerm.asc(t.orderIndex)]))
        .get();
  }

  /// Finished interviews, newest first.
  Stream<List<Interview>> watchHistory() {
    return (_db.select(_db.interviews)
          ..where((i) => i.status.equals('finished'))
          ..orderBy([(i) => OrderingTerm.desc(i.startedAt)]))
        .watch();
  }

  /// Finished interviews with how many mistakes each had, newest first.
  Stream<List<HistoryEntry>> watchHistorySummaries() {
    final count = _db.mistakes.id.count();
    final query = _db.select(_db.interviews).join([
      leftOuterJoin(_db.mistakes, _db.mistakes.interviewId.equalsExp(_db.interviews.id)),
    ])
      ..where(_db.interviews.status.equals('finished'))
      ..addColumns([count])
      ..groupBy([_db.interviews.id])
      ..orderBy([OrderingTerm.desc(_db.interviews.startedAt)]);
    return query.watch().map((rows) => [
          for (final row in rows)
            HistoryEntry(interview: row.readTable(_db.interviews), mistakeCount: row.read(count) ?? 0),
        ]);
  }
}

/// One line of the history list.
class HistoryEntry {
  const HistoryEntry({required this.interview, required this.mistakeCount});

  final Interview interview;
  final int mistakeCount;
}
