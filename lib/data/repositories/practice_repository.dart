import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../local/app_database.dart';

/// Mistakes and words for offline practice.
/// Every change sets `updatedAt` and `isDirty`, so sync can pick it up.
class PracticeRepository {
  PracticeRepository(
    this._db, {
    DateTime Function()? now,
    String Function()? newId,
  })  : _now = now ?? (() => DateTime.now().toUtc()),
        _newId = newId ?? const Uuid().v4;

  final AppDatabase _db;
  final DateTime Function() _now;
  final String Function() _newId;

  Future<String> addMistake({
    required String interviewId,
    required String turnId,
    required String original,
    required String corrected,
    required String explanation,
  }) async {
    final id = _newId();
    await _db.into(_db.mistakes).insert(MistakesCompanion.insert(
          id: id,
          interviewId: interviewId,
          turnId: turnId,
          original: original,
          corrected: corrected,
          explanation: explanation,
          updatedAt: _now(),
        ));
    return id;
  }

  Future<String> addWord({
    String? interviewId,
    required String word,
    required String translation,
    required String example,
  }) async {
    final id = _newId();
    await _db.into(_db.vocabularyItems).insert(VocabularyItemsCompanion.insert(
          id: id,
          interviewId: Value(interviewId),
          word: word,
          translation: translation,
          example: example,
          updatedAt: _now(),
        ));
    return id;
  }

  /// Every mistake found during one interview.
  Future<List<Mistake>> mistakesOf(String interviewId) {
    return (_db.select(_db.mistakes)
          ..where((m) => m.interviewId.equals(interviewId))
          ..orderBy([(m) => OrderingTerm.asc(m.updatedAt)]))
        .get();
  }

  /// Words that came from one interview's summary, learned or not.
  Future<List<VocabularyItem>> wordsOf(String interviewId) {
    return (_db.select(_db.vocabularyItems)
          ..where((w) => w.interviewId.equals(interviewId))
          ..orderBy([(w) => OrderingTerm.asc(w.word)]))
        .get();
  }

    Stream<List<Mistake>> watchOpenMistakes() {
    return (_db.select(_db.mistakes)
          ..where((m) => m.learned.equals(false))
          ..orderBy([(m) => OrderingTerm.asc(m.updatedAt)]))
        .watch();
  }

  Stream<List<VocabularyItem>> watchOpenWords() {
    return (_db.select(_db.vocabularyItems)
          ..where((w) => w.learned.equals(false))
          ..orderBy([(w) => OrderingTerm.asc(w.word)]))
        .watch();
  }

  Future<void> markMistakeLearned(String id) {
    return (_db.update(_db.mistakes)..where((m) => m.id.equals(id)))
        .write(MistakesCompanion(
      learned: const Value(true),
      updatedAt: Value(_now()),
      isDirty: const Value(true),
    ));
  }

  Future<void> markWordLearned(String id) {
    return (_db.update(_db.vocabularyItems)..where((w) => w.id.equals(id)))
        .write(VocabularyItemsCompanion(
      learned: const Value(true),
      updatedAt: Value(_now()),
      isDirty: const Value(true),
    ));
  }

  /// Undo for [markMistakeLearned]: the mistake is back in practice.
  Future<void> unmarkMistakeLearned(String id) {
    return (_db.update(_db.mistakes)..where((m) => m.id.equals(id)))
        .write(MistakesCompanion(
      learned: const Value(false),
      updatedAt: Value(_now()),
      isDirty: const Value(true),
    ));
  }

  /// Undo for [markWordLearned]: the word is back in practice.
  Future<void> unmarkWordLearned(String id) {
    return (_db.update(_db.vocabularyItems)..where((w) => w.id.equals(id)))
        .write(VocabularyItemsCompanion(
      learned: const Value(false),
      updatedAt: Value(_now()),
      isDirty: const Value(true),
    ));
  }
}
