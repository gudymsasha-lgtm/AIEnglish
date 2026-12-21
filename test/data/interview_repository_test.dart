import 'package:ai_english/data/local/app_database.dart';
import 'package:ai_english/data/repositories/interview_repository.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late DateTime clock;
  late int idCounter;

  InterviewRepository repo() => InterviewRepository(
        db,
        now: () => clock,
        newId: () => 'id${idCounter++}',
      );

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    clock = DateTime.utc(2026, 12, 19, 10);
    idCounter = 0;
  });
  tearDown(() => db.close());

  test('startInterview creates in-progress interview', () async {
    final id = await repo().startInterview(positionId: 'flutter_dev', level: 'B1');
    final row = await (db.select(db.interviews)..where((i) => i.id.equals(id)))
        .getSingle();
    expect(row.status, 'inProgress');
    expect(row.positionId, 'flutter_dev');
    expect(row.level, 'B1');
    expect(row.startedAt, clock);
    expect(row.isDirty, isTrue);
  });

  test('turns keep orderIndex order', () async {
    final r = repo();
    final id = await r.startInterview(positionId: 'qa', level: 'B2');
    for (final q in ['Q1', 'Q2', 'Q3']) {
      clock = clock.subtract(const Duration(minutes: 1)); // clock goes back
      await r.addTurn(interviewId: id, question: q);
    }
    final turns = await r.turnsOf(id);
    expect(turns.map((t) => t.question), ['Q1', 'Q2', 'Q3']);
    expect(turns.map((t) => t.orderIndex), [0, 1, 2]);
  });

  test('unfinished interview survives restart', () async {
    final id = await repo().startInterview(positionId: 'qa', level: 'A2');
    await repo().addTurn(interviewId: id, question: 'Tell me about yourself.');

    final afterRestart = repo();
    final unfinished = await afterRestart.findUnfinished();
    expect(unfinished?.id, id);
    expect(await afterRestart.turnsOf(id), hasLength(1));
  });

  test('starting a new interview abandons the unfinished one', () async {
    final r = repo();
    final first = await r.startInterview(positionId: 'qa', level: 'B1');
    clock = clock.add(const Duration(minutes: 1));
    final second = await r.startInterview(positionId: 'qa', level: 'B1');

    final rows = await db.select(db.interviews).get();
    final old = rows.singleWhere((i) => i.id == first);
    expect(old.status, 'abandoned');
    expect(old.isDirty, isTrue);
    expect(old.updatedAt, clock);
    expect((await r.findUnfinished())?.id, second);
    expect(rows.where((i) => i.status == 'inProgress'), hasLength(1));
  });

  test('finishInterview moves it to history', () async {
    final r = repo();
    final id = await r.startInterview(positionId: 'qa', level: 'C1');
    await r.finishInterview(id, score: 7);

    final history = await r.watchHistory().first;
    expect(history.single.id, id);
    expect(history.single.score, 7);
    expect(history.single.finishedAt, clock);
    expect(await r.findUnfinished(), isNull);
  });

  test('every change marks record dirty with new updatedAt', () async {
    final r = repo();
    final interviewId = await r.startInterview(positionId: 'qa', level: 'B1');
    final turnId = await r.addTurn(interviewId: interviewId, question: 'Why us?');
    await db.update(db.interviewTurns).write(
        const InterviewTurnsCompanion(isDirty: Value(false)));

    clock = clock.add(const Duration(minutes: 5));
    await r.saveAnswer(turnId: turnId, answer: 'Because I like Flutter.');

    final turn = (await r.turnsOf(interviewId)).single;
    expect(turn.answer, 'Because I like Flutter.');
    expect(turn.isDirty, isTrue);
    expect(turn.updatedAt, clock);
  });

  test('watchHistorySummaries counts mistakes per interview, finished only, newest first', () async {
    Future<void> add(String id, String status, DateTime started, int mistakes) async {
      await db.into(db.interviews).insert(InterviewsCompanion.insert(
            id: id, positionId: 'qa', level: 'B1', status: status, startedAt: started, updatedAt: started));
      for (var m = 0; m < mistakes; m++) {
        await db.into(db.mistakes).insert(MistakesCompanion.insert(
              id: '$id-m$m', interviewId: id, turnId: 't', original: 'a', corrected: 'b',
              explanation: 'e', updatedAt: started));
      }
    }

    await add('old', 'finished', DateTime.utc(2026, 12, 19), 2);
    await add('new', 'finished', DateTime.utc(2026, 12, 20), 0);
    await add('open', 'inProgress', DateTime.utc(2026, 12, 21), 1);
    await add('gone', 'abandoned', DateTime.utc(2026, 12, 18), 1);

    final entries = await repo().watchHistorySummaries().first;
    expect(entries.map((e) => e.interview.id), ['new', 'old']);
    expect(entries.map((e) => e.mistakeCount), [0, 2]);
  });

  test('saveSummary sets score and feedback and marks for sync', () async {
    final r = repo();
    final id = await r.startInterview(positionId: 'qa', level: 'B1');
    await r.finishInterview(id);
    await (db.update(db.interviews)..where((i) => i.id.equals(id)))
        .write(const InterviewsCompanion(isDirty: Value(false)));
    clock = clock.add(const Duration(minutes: 5));

    await r.saveSummary(id, score: 8, feedback: 'Добре.');

    final row = await r.interviewById(id);
    expect(row!.score, 8);
    expect(row.feedback, 'Добре.');
    expect(row.isDirty, isTrue);
    expect(row.updatedAt, clock);
  });
}
