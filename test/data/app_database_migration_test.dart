import 'package:ai_english/data/local/app_database.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

/// Version 1 of the schema, as the app shipped in 0.1.0 / 0.2.0.
const _v1Tables = [
  'CREATE TABLE interviews (id TEXT NOT NULL, updated_at TEXT NOT NULL, '
      'is_dirty INTEGER NOT NULL DEFAULT 1 CHECK (is_dirty IN (0, 1)), '
      'position_id TEXT NOT NULL, level TEXT NOT NULL, status TEXT NOT NULL, '
      'started_at TEXT NOT NULL, finished_at TEXT NULL, score INTEGER NULL, '
      'PRIMARY KEY (id))',
  'CREATE TABLE interview_turns (id TEXT NOT NULL, updated_at TEXT NOT NULL, '
      'is_dirty INTEGER NOT NULL DEFAULT 1 CHECK (is_dirty IN (0, 1)), '
      'interview_id TEXT NOT NULL REFERENCES interviews (id), '
      'order_index INTEGER NOT NULL, question TEXT NOT NULL, answer TEXT NULL, '
      'PRIMARY KEY (id))',
  'CREATE TABLE mistakes (id TEXT NOT NULL, updated_at TEXT NOT NULL, '
      'is_dirty INTEGER NOT NULL DEFAULT 1 CHECK (is_dirty IN (0, 1)), '
      'interview_id TEXT NOT NULL, turn_id TEXT NOT NULL, original TEXT NOT NULL, '
      'corrected TEXT NOT NULL, explanation TEXT NOT NULL, '
      'learned INTEGER NOT NULL DEFAULT 0 CHECK (learned IN (0, 1)), '
      'PRIMARY KEY (id))',
  'CREATE TABLE vocabulary_items (id TEXT NOT NULL, updated_at TEXT NOT NULL, '
      'is_dirty INTEGER NOT NULL DEFAULT 1 CHECK (is_dirty IN (0, 1)), '
      'interview_id TEXT NULL, word TEXT NOT NULL, translation TEXT NOT NULL, '
      'example TEXT NOT NULL, '
      'learned INTEGER NOT NULL DEFAULT 0 CHECK (learned IN (0, 1)), '
      'PRIMARY KEY (id))',
];

void main() {
  test('upgrades a version 1 database and keeps its data', () async {
    final db = AppDatabase(NativeDatabase.memory(setup: (raw) {
      for (final sql in _v1Tables) {
        raw.execute(sql);
      }
      raw.execute("INSERT INTO interviews (id, updated_at, position_id, level, "
          "status, started_at) VALUES ('i1', '2026-12-19T10:00:00.000Z', "
          "'flutter_dev', 'B1', 'finished', '2026-12-19T09:00:00.000Z')");
      raw.execute('PRAGMA user_version = 1');
    }));
    addTearDown(db.close);

    await db.writeSyncValue('owner_user_id', 'u1');
    expect(await db.readSyncValue('owner_user_id'), 'u1');
    final interview = await db.select(db.interviews).getSingle();
    expect(interview.id, 'i1');
  });

  test('upgrades a version 2 database: position titles table exists and old data stays', () async {
    final db = AppDatabase(NativeDatabase.memory(setup: (raw) {
      for (final sql in _v1Tables) {
        raw.execute(sql);
      }
      raw.execute('CREATE TABLE sync_state (key TEXT NOT NULL, value TEXT NOT NULL, PRIMARY KEY (key))');
      raw.execute("INSERT INTO interviews (id, updated_at, position_id, level, "
          "status, started_at) VALUES ('i1', '2026-12-19T10:00:00.000Z', "
          "'flutter_dev', 'B1', 'finished', '2026-12-19T09:00:00.000Z')");
      raw.execute('PRAGMA user_version = 2');
    }));
    addTearDown(db.close);

    await db.into(db.positionTitles).insert(
        PositionTitlesCompanion.insert(id: 'qa', titleUk: 'Тестувальник', titleEn: 'QA'));
    expect((await db.select(db.positionTitles).getSingle()).titleUk, 'Тестувальник');
    expect((await db.select(db.interviews).getSingle()).id, 'i1');
  });

  test('upgrades a version 3 database: interviews get a feedback column and keep data', () async {
    final db = AppDatabase(NativeDatabase.memory(setup: (raw) {
      for (final sql in _v1Tables) {
        raw.execute(sql);
      }
      raw.execute('CREATE TABLE sync_state (key TEXT NOT NULL, value TEXT NOT NULL, PRIMARY KEY (key))');
      raw.execute('CREATE TABLE position_titles (id TEXT NOT NULL, title_uk TEXT NOT NULL, '
          'title_en TEXT NOT NULL, PRIMARY KEY (id))');
      raw.execute("INSERT INTO interviews (id, updated_at, position_id, level, "
          "status, started_at) VALUES ('i1', '2026-12-19T10:00:00.000Z', "
          "'flutter_dev', 'B1', 'finished', '2026-12-19T09:00:00.000Z')");
      raw.execute('PRAGMA user_version = 3');
    }));
    addTearDown(db.close);

    final interview = await db.select(db.interviews).getSingle();
    expect(interview.id, 'i1');
    expect(interview.feedback, isNull);
    await (db.update(db.interviews)..where((i) => i.id.equals('i1')))
        .write(const InterviewsCompanion(feedback: Value('Добре.')));
    expect((await db.select(db.interviews).getSingle()).feedback, 'Добре.');
  });

    group('sync state', () {
    late AppDatabase db;
    setUp(() => db = AppDatabase(NativeDatabase.memory()));
    tearDown(() => db.close());

    test('missing key reads as null, writing twice keeps the last value',
        () async {
      expect(await db.readSyncValue('cursor:interviews'), isNull);
      await db.writeSyncValue('cursor:interviews', 'a');
      await db.writeSyncValue('cursor:interviews', 'b');
      expect(await db.readSyncValue('cursor:interviews'), 'b');
    });

    test('clearUserData removes data and sync state', () async {
      final now = DateTime.utc(2026, 12, 20);
      await db.into(db.interviews).insert(InterviewsCompanion.insert(
            id: 'i1',
            positionId: 'flutter_dev',
            level: 'B1',
            status: 'finished',
            startedAt: now,
            updatedAt: now,
          ));
      await db.into(db.vocabularyItems).insert(VocabularyItemsCompanion.insert(
            id: 'w1',
            word: 'deadline',
            translation: 'термін',
            example: 'We met the deadline.',
            updatedAt: now,
            interviewId: const Value(null),
          ));
      await db.writeSyncValue('owner_user_id', 'u1');

      await db.clearUserData();

      expect(await db.select(db.interviews).get(), isEmpty);
      expect(await db.select(db.vocabularyItems).get(), isEmpty);
      expect(await db.readSyncValue('owner_user_id'), isNull);
    });
  });
}
