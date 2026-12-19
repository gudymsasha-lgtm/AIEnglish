import 'package:ai_english/data/local/app_database.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  InterviewsCompanion interview(String id, DateTime startedAt) =>
      InterviewsCompanion.insert(
        id: id,
        positionId: 'flutter_dev',
        level: 'B1',
        status: 'inProgress',
        startedAt: startedAt,
        updatedAt: startedAt,
      );

  test('new database is empty', () async {
    expect(await db.select(db.interviews).get(), isEmpty);
    expect(await db.select(db.mistakes).get(), isEmpty);
    expect(await db.select(db.vocabularyItems).get(), isEmpty);
  });

  test('inserted interview defaults to dirty', () async {
    await db.into(db.interviews).insert(interview('i1', DateTime.utc(2026)));
    final row = await db.select(db.interviews).getSingle();
    expect(row.isDirty, isTrue);
  });

  test('dates round-trip as UTC', () async {
    final when = DateTime.utc(2026, 12, 19, 10);
    await db.into(db.interviews).insert(interview('i1', when));
    final row = await db.select(db.interviews).getSingle();
    expect(row.startedAt.isUtc, isTrue);
    expect(row.startedAt, when);
  });

  test('mistakes and words default to not learned', () async {
    final now = DateTime.utc(2026);
    await db.into(db.mistakes).insert(MistakesCompanion.insert(
          id: 'm1',
          interviewId: 'i1',
          turnId: 't1',
          original: 'I am work',
          corrected: 'I work',
          explanation: 'No "am" before a verb in Present Simple.',
          updatedAt: now,
        ));
    await db.into(db.vocabularyItems).insert(VocabularyItemsCompanion.insert(
          word: 'deadline',
          translation: 'кінцевий термін',
          example: 'We met the deadline.',
          id: 'v1',
          updatedAt: now,
          interviewId: const Value(null),
        ));
    expect((await db.select(db.mistakes).getSingle()).learned, isFalse);
    expect((await db.select(db.vocabularyItems).getSingle()).learned, isFalse);
  });
}
