import 'package:ai_english/data/local/app_database.dart';
import 'package:ai_english/data/repositories/interview_repository.dart';
import 'package:ai_english/data/repositories/practice_repository.dart';
import 'package:ai_english/features/history/interview_summarizer.dart';
import 'package:ai_english/features/interview/interview_api.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import '../interview/fake_interview_api.dart';

void main() {
  late AppDatabase db;
  late FakeInterviewApi api;
  late InterviewSummarizer summarizer;
  final t = DateTime.utc(2026, 12, 21, 9);

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    api = FakeInterviewApi();
    summarizer = InterviewSummarizer(
      db: db,
      interviews: InterviewRepository(db, now: () => t),
      practice: PracticeRepository(db, now: () => t),
      api: api,
    );
  });
  tearDown(() => db.close());

  Future<void> addInterview({String status = 'finished', bool answered = true}) async {
    await db.into(db.interviews).insert(InterviewsCompanion.insert(
        id: 'i1', positionId: 'flutter_dev', level: 'B1', status: status, startedAt: t, updatedAt: t));
    await db.into(db.interviewTurns).insert(InterviewTurnsCompanion.insert(
        id: 't0', interviewId: 'i1', orderIndex: 0, question: 'Tell me about yourself.',
        answer: Value(answered ? 'I am work as developer.' : null), updatedAt: t));
    await db.into(db.interviewTurns).insert(InterviewTurnsCompanion.insert(
        id: 't1', interviewId: 'i1', orderIndex: 1, question: 'Why Flutter?', updatedAt: t));
  }

  test('summarize saves score, feedback and words of the interview', () async {
    await addInterview();
    await summarizer.summarize('i1');

    final interview = await db.select(db.interviews).getSingle();
    expect(interview.score, 7);
    expect(interview.feedback, api.summaryResult.feedback);
    expect(interview.isDirty, isTrue);
    final words = await db.select(db.vocabularyItems).get();
    expect(words.map((w) => (w.word, w.translation, w.interviewId)), [('deadline', 'термін', 'i1')]);
    expect(api.summaryCalls.single.map((p) => p.question), ['Tell me about yourself.']);
  });

  test('summarize twice calls the AI once and keeps one set of words', () async {
    await addInterview();
    await summarizer.summarize('i1');
    await summarizer.summarize('i1');

    expect(api.summaryCalls, hasLength(1));
    expect(await db.select(db.vocabularyItems).get(), hasLength(1));
  });

  test('an interview without answers is not summarized', () async {
    await addInterview(answered: false);
    await summarizer.summarize('i1');

    expect(api.summaryCalls, isEmpty);
    expect((await db.select(db.interviews).getSingle()).score, isNull);
  });

  test('an unfinished interview is not summarized', () async {
    await addInterview(status: 'inProgress');
    await summarizer.summarize('i1');

    expect(api.summaryCalls, isEmpty);
  });

  test('a failed call saves nothing and throws InterviewApiException', () async {
    await addInterview();
    api.failNext = InterviewApiError.network;

    await expectLater(summarizer.summarize('i1'), throwsA(isA<InterviewApiException>()));
    expect((await db.select(db.interviews).getSingle()).score, isNull);
    expect(await db.select(db.vocabularyItems).get(), isEmpty);
  });
}
