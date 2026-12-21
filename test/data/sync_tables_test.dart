import 'package:ai_english/data/local/app_database.dart';
import 'package:ai_english/data/sync/sync_tables.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  final t = DateTime.utc(2026, 12, 20, 10, 30);

  Future<void> seed() async {
    await db.into(db.interviews).insert(InterviewsCompanion.insert(
          id: 'i1',
          positionId: 'flutter_dev',
          level: 'B1',
          status: 'finished',
          startedAt: t,
          finishedAt: Value(t.add(const Duration(minutes: 9))),
          score: const Value(7),
          feedback: const Value('Добре. Попрацюй над часами.'),
          updatedAt: t,
        ));
    await db.into(db.interviewTurns).insert(InterviewTurnsCompanion.insert(
          id: 't1',
          interviewId: 'i1',
          orderIndex: 0,
          question: 'Tell me about yourself.',
          answer: const Value('I am developer.'),
          updatedAt: t,
        ));
    await db.into(db.mistakes).insert(MistakesCompanion.insert(
          id: 'm1',
          interviewId: 'i1',
          turnId: 't1',
          original: 'I am developer.',
          corrected: 'I am a developer.',
          explanation: 'Use "a" before a job title.',
          updatedAt: t,
        ));
    await db.into(db.vocabularyItems).insert(VocabularyItemsCompanion.insert(
          id: 'w1',
          word: 'deadline',
          translation: 'термін',
          example: 'We met the deadline.',
          updatedAt: t,
        ));
  }

  test('tables are listed parents first', () {
    expect(syncTables(db).map((s) => s.serverName),
        ['interviews', 'interview_turns', 'mistakes', 'vocabulary_items']);
  });

  test('interview goes to the server without local-only columns', () async {
    await seed();
    final table = syncTables(db).first;
    final row = await db.select(table.info).getSingle();
    expect(table.toRemote(row).keys.toSet(), {
      'id', 'position_id', 'level', 'status', 'started_at', 'finished_at',
      'score', 'feedback', 'updated_at',
    });
    expect(table.toRemote(row)['started_at'], '2026-12-20T10:30:00.000Z');
  });

  test('every table round-trips to the server and back as a clean row',
      () async {
    await seed();
    for (final table in syncTables(db)) {
      final original = await db.select(table.info).getSingle();
      expect(table.isDirtyOf(original), isTrue);

      final json = table.toRemote(original)
        ..['user_id'] = 'u1'
        ..['synced_at'] = '2026-12-20T11:00:00+00:00';
      await db.into(table.info).insertOnConflictUpdate(table.fromRemote(json));

      final back = await db.select(table.info).getSingle();
      expect(table.isDirtyOf(back), isFalse, reason: table.serverName);
      expect(table.toRemote(back), table.toRemote(original),
          reason: table.serverName);
    }
  });

  test('an interview without feedback round-trips as null', () async {
    await db.into(db.interviews).insert(InterviewsCompanion.insert(
        id: 'i2', positionId: 'qa', level: 'B1', status: 'finished', startedAt: t, updatedAt: t));
    final table = syncTables(db).first;
    final json = table.toRemote(await db.select(table.info).getSingle());
    expect(json['feedback'], isNull);
    await db.into(table.info).insertOnConflictUpdate(table.fromRemote(json));
    expect((await db.select(db.interviews).getSingle()).feedback, isNull);
  });

  test('a time with an offset is read as the same moment in UTC', () async {
    final table = syncTables(db)[3];
    await db.into(table.info).insert(table.fromRemote({
          'id': 'w2',
          'interview_id': null,
          'word': 'salary',
          'translation': 'зарплата',
          'example': 'What salary do you expect?',
          'learned': true,
          'updated_at': '2026-12-20T12:30:00+02:00',
        }));
    final row = await db.select(table.info).getSingle();
    expect(table.updatedAtOf(row), t);
    expect(table.updatedAtOf(row).isUtc, isTrue);
  });
}
