import 'package:ai_english/data/local/app_database.dart';
import 'package:ai_english/data/repositories/practice_repository.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late PracticeRepository repo;
  var idCounter = 0;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    idCounter = 0;
    repo = PracticeRepository(db,
        now: () => DateTime.utc(2026, 12, 19), newId: () => 'id${idCounter++}');
  });
  tearDown(() => db.close());

  Future<String> addMistake(String original) => repo.addMistake(
        interviewId: 'i1',
        turnId: 't1',
        original: original,
        corrected: 'corrected',
        explanation: 'why',
      );

  test('open mistakes exclude learned', () async {
    final first = await addMistake('I am work');
    await addMistake('He go');
    await repo.markMistakeLearned(first);

    final open = await repo.watchOpenMistakes().first;
    expect(open.map((m) => m.original), ['He go']);
  });

  test('marking learned twice is harmless', () async {
    final id = await addMistake('I am work');
    await repo.markMistakeLearned(id);
    await repo.markMistakeLearned(id);

    final rows = await db.select(db.mistakes).get();
    expect(rows, hasLength(1));
    expect(rows.single.learned, isTrue);
    expect(rows.single.isDirty, isTrue);
  });

  test('open words exclude learned', () async {
    final deadline = await repo.addWord(
        word: 'deadline', translation: 'кінцевий термін', example: 'We met it.');
    await repo.addWord(
        interviewId: 'i1',
        word: 'team player',
        translation: 'командний гравець',
        example: 'I am a team player.');
    await repo.markWordLearned(deadline);

    final open = await repo.watchOpenWords().first;
    expect(open.map((w) => w.word), ['team player']);
  });

  test('unmarkMistakeLearned brings the mistake back and marks it for sync', () async {
    final id = await addMistake('I am work');
    await repo.markMistakeLearned(id);
    await (db.update(db.mistakes)..where((m) => m.id.equals(id)))
        .write(const MistakesCompanion(isDirty: Value(false)));

    await repo.unmarkMistakeLearned(id);

    final open = await repo.watchOpenMistakes().first;
    expect(open.map((m) => m.id), [id]);
    expect(open.single.isDirty, isTrue);
    expect(open.single.updatedAt, DateTime.utc(2026, 12, 19));
  });

  test('unmarkWordLearned brings the word back', () async {
    final id = await repo.addWord(word: 'deadline', translation: 'термін', example: 'We met it.');
    await repo.markWordLearned(id);
    await (db.update(db.vocabularyItems)..where((w) => w.id.equals(id)))
        .write(const VocabularyItemsCompanion(isDirty: Value(false)));

    await repo.unmarkWordLearned(id);

    final open = await repo.watchOpenWords().first;
    expect(open.map((w) => w.id), [id]);
    expect(open.single.isDirty, isTrue);
  });
}
