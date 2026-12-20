import 'package:ai_english/data/local/app_database.dart';
import 'package:ai_english/data/repositories/interview_repository.dart';
import 'package:ai_english/data/repositories/practice_repository.dart';
import 'package:ai_english/data/sync/sync_engine.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_sync_remote.dart';

void main() {
  late AppDatabase db;
  late FakeSyncRemote remote;
  late SyncEngine engine;
  late DateTime clock;
  late InterviewRepository interviews;
  late PracticeRepository practice;
  var ids = 0;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    remote = FakeSyncRemote();
    engine = SyncEngine(db, remote, pushBatch: 2, pullPage: 2);
    clock = DateTime.utc(2026, 12, 20, 10);
    DateTime now() => clock;
    String newId() => 'id${ids++}';
    interviews = InterviewRepository(db, now: now, newId: newId);
    practice = PracticeRepository(db, now: now, newId: newId);
  });
  tearDown(() => db.close());

  Map<String, Object?> serverWord(String id,
          {String word = 'salary', bool learned = false, required DateTime updatedAt}) =>
      {
        'id': id,
        'interview_id': null,
        'word': word,
        'translation': 'зарплата',
        'example': 'What salary do you expect?',
        'learned': learned,
        'updated_at': updatedAt.toIso8601String(),
        'user_id': 'u1',
      };

  test('pushes dirty rows in dependency order and marks them clean', () async {
    final i = await interviews.startInterview(positionId: 'flutter_dev', level: 'B1');
    final t = await interviews.addTurn(interviewId: i, question: 'Why us?');
    await practice.addMistake(
        interviewId: i, turnId: t, original: 'a', corrected: 'b', explanation: 'c');
    for (var n = 0; n < 3; n++) {
      await practice.addWord(word: 'w$n', translation: 't', example: 'e');
    }

    await engine.sync(userId: 'u1');

    expect(remote.upsertCalls, [
      'interviews', 'interview_turns', 'mistakes',
      'vocabulary_items', 'vocabulary_items', // 3 words in batches of 2
    ]);
    expect(remote.tables['vocabulary_items'], hasLength(3));
    expect((await db.select(db.interviews).getSingle()).isDirty, isFalse);
    expect((await db.select(db.vocabularyItems).get()).every((w) => !w.isDirty), isTrue);
  });

  test('keeps a row dirty if it changed while being pushed', () async {
    final w = await practice.addWord(word: 'deadline', translation: 't', example: 'e');
    remote.onNextUpsert = () async {
      clock = clock.add(const Duration(minutes: 1));
      await practice.markWordLearned(w);
    };

    await engine.sync(userId: 'u1');

    final local = await db.select(db.vocabularyItems).getSingle();
    expect(local.learned, isTrue);
    expect(local.isDirty, isTrue, reason: 'the "learned" change was not sent yet');

    await engine.sync(userId: 'u1');
    expect(remote.tables['vocabulary_items']![w]!['learned'], isTrue);
    expect((await db.select(db.vocabularyItems).getSingle()).isDirty, isFalse);
  });

  test('pulls new rows from the server as clean, page by page', () async {
    for (var n = 0; n < 5; n++) {
      remote.seed('vocabulary_items', serverWord('s$n', updatedAt: clock));
    }

    await engine.sync(userId: 'u1');

    final words = await db.select(db.vocabularyItems).get();
    expect(words, hasLength(5));
    expect(words.every((w) => !w.isDirty), isTrue);
    final cursor = await db.readSyncValue('cursor:vocabulary_items');
    expect(cursor, endsWith('Z'));
    expect(DateTime.parse(cursor!),
        DateTime.parse(remote.tables['vocabulary_items']!['s4']!['synced_at']! as String));
  });

  test('next sync only asks for rows after the saved cursor', () async {
    remote.seed('vocabulary_items', serverWord('s1', updatedAt: clock));
    await engine.sync(userId: 'u1');
    remote.seed('vocabulary_items', serverWord('s2', updatedAt: clock));

    await engine.sync(userId: 'u1');

    expect((await db.select(db.vocabularyItems).get()).map((w) => w.id),
        unorderedEquals(['s1', 's2']));
  });

  test('newer server row wins over a clean local row', () async {
    remote.seed('vocabulary_items', serverWord('s1', updatedAt: clock));
    await engine.sync(userId: 'u1');
    remote.seed('vocabulary_items',
        serverWord('s1', learned: true, updatedAt: clock.add(const Duration(hours: 1))));

    await engine.sync(userId: 'u1');

    expect((await db.select(db.vocabularyItems).getSingle()).learned, isTrue);
  });

  test('unsent local change wins over an older server row', () async {
    remote.seed('vocabulary_items', serverWord('s1', updatedAt: clock));
    await engine.sync(userId: 'u1');
    // Offline: the user taps "Знаю".
    clock = clock.add(const Duration(hours: 2));
    await practice.markWordLearned('s1');
    // Meanwhile an older edit from another device reaches the server.
    remote.seed('vocabulary_items',
        serverWord('s1', word: 'old', updatedAt: clock.subtract(const Duration(hours: 1))));
    remote.failNext = true; // first try fails: no connection

    await expectLater(engine.sync(userId: 'u1'), throwsException);
    await engine.sync(userId: 'u1');

    final local = await db.select(db.vocabularyItems).getSingle();
    expect(local.learned, isTrue);
    expect(local.word, 'salary');
    expect(remote.tables['vocabulary_items']!['s1']!['learned'], isTrue);
  });

  test('a failed push marks nothing clean and keeps the cursor', () async {
    await practice.addWord(word: 'deadline', translation: 't', example: 'e');
    remote.failNext = true;

    await expectLater(engine.sync(userId: 'u1'), throwsException);

    expect((await db.select(db.vocabularyItems).getSingle()).isDirty, isTrue);
    expect(await db.readSyncValue('cursor:vocabulary_items'), isNull);
  });

  test("another user signing in clears the previous user's data first", () async {
    await practice.addWord(word: 'private', translation: 't', example: 'e');
    await engine.sync(userId: 'u1');
    await practice.addWord(word: 'unsent', translation: 't', example: 'e');
    final pushedBefore = remote.upsertCalls.length;

    await engine.sync(userId: 'u2');

    expect(remote.upsertCalls.length, pushedBefore, reason: 'nothing of u1 sent as u2');
    // The fake server is shared by both users, so u2 pulls u1's row back here;
    // only check that the unsent row of u1 is gone.
    expect((await db.select(db.vocabularyItems).get()).map((w) => w.word),
        isNot(contains('unsent')));
    expect(await db.readSyncValue('owner_user_id'), 'u2');
  });

  test('same user keeps unsent data', () async {
    await engine.sync(userId: 'u1');
    await practice.addWord(word: 'unsent', translation: 't', example: 'e');

    await engine.sync(userId: 'u1');

    expect(remote.tables['vocabulary_items']!.values.map((w) => w['word']),
        contains('unsent'));
  });
}
