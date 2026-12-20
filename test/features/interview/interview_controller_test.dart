import 'dart:async';

import 'package:ai_english/data/local/app_database.dart';
import 'package:ai_english/data/local/database_provider.dart';
import 'package:ai_english/data/sync/sync_controller.dart';
import 'package:ai_english/data/sync/sync_providers.dart';
import 'package:ai_english/features/interview/interview_api.dart';
import 'package:ai_english/features/interview/interview_controller.dart';
import 'package:ai_english/features/interview/interview_providers.dart';
import 'package:ai_english/features/interview/voice/voice_providers.dart';
import 'package:drift/drift.dart' show DatabaseConnection, OrderingTerm;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_interview_api.dart';
import 'fake_voice.dart';

class Harness {
  Harness()
      : db = AppDatabase(DatabaseConnection(NativeDatabase.memory(),
            closeStreamsSynchronously: true)) {
    container = ProviderContainer(overrides: [
      appDatabaseProvider.overrideWithValue(db),
      interviewApiProvider.overrideWithValue(api),
      speechRecognizerProvider.overrideWithValue(recognizer),
      speakerProvider.overrideWithValue(speaker),
      syncControllerProvider.overrideWithValue(SyncController(
        sync: (_) async => syncCalls++,
        currentUserId: () => 'user-1',
      )),
    ]);
    // Keep the auto-disposed controller alive, like an open screen.
    openScreen();
  }

  final AppDatabase db;
  final api = FakeInterviewApi();
  final recognizer = FakeSpeechRecognizer();
  final speaker = FakeSpeaker();
  int syncCalls = 0;
  late final ProviderContainer container;
  ProviderSubscription<InterviewState>? _screen;

  void openScreen() => _screen = container.listen(interviewControllerProvider, (_, _) {});

  /// Like pressing Back: nobody watches the controller any more.
  void closeScreen() {
    _screen?.close();
    _screen = null;
  }

  InterviewController get controller => container.read(interviewControllerProvider.notifier);
  InterviewState get state => container.read(interviewControllerProvider);

  Future<void> say(String answer) async {
    recognizer.nextAnswer = answer;
    await controller.holdMicDown();
    await controller.holdMicUp();
  }

  Future<Interview> interview() => db.select(db.interviews).getSingle();
  Future<List<InterviewTurn>> turns() =>
      (db.select(db.interviewTurns)..orderBy([(t) => OrderingTerm.asc(t.orderIndex)])).get();

  Future<void> dispose() async {
    container.dispose();
    await db.close();
  }
}

void main() {
  late Harness h;
  setUp(() => h = Harness());
  tearDown(() => h.dispose());

  test('a full interview: questions, answers and mistakes are stored, then finished', () async {
    h.api.mistakesFor['I am work as developer'] = const [
      MistakeDraft(original: 'I am work', corrected: 'I work', explanation: 'Зайве am.'),
    ];

    await h.controller.begin(positionId: 'flutter_dev', level: 'B1');
    expect(h.state.phase, InterviewPhase.waitingForAnswer);
    expect(h.speaker.spoken, ['Q1?']);

    await h.say('I am work as developer');
    for (var i = 2; i <= 6; i++) {
      expect(h.state.phase, InterviewPhase.waitingForAnswer, reason: 'before answer $i');
      await h.say('Answer $i.');
    }

    expect(h.state.phase, InterviewPhase.finished);
    expect(h.speaker.spoken, ['Q1?', 'Q2?', 'Q3?', 'Q4?', 'Q5?', 'Q6?']);
    expect(h.state.turns.first.mistakes.single.corrected, 'I work');

    final interview = await h.interview();
    expect(interview.status, 'finished');
    expect(interview.positionId, 'flutter_dev');
    final turns = await h.turns();
    expect(turns.map((t) => t.question), ['Q1?', 'Q2?', 'Q3?', 'Q4?', 'Q5?', 'Q6?']);
    expect(turns.first.answer, 'I am work as developer');
    final mistakes = await h.db.select(h.db.mistakes).get();
    expect(mistakes.single.turnId, turns.first.id);
    expect(mistakes.single.explanation, 'Зайве am.');
    expect(h.syncCalls, greaterThan(0));
    // The AI got every earlier question with its answer each time.
    expect(h.api.nextCalls.last.length, 6);
  });

  test('daily limit: the interview is abandoned and the reason is shown', () async {
    h.api.failNext = InterviewApiError.dailyLimit;

    await h.controller.begin(positionId: 'flutter_dev', level: 'B1');

    expect(h.state.phase, InterviewPhase.failed);
    expect(h.state.error, InterviewApiError.dailyLimit);
    expect((await h.interview()).status, 'abandoned');
    expect(h.speaker.spoken, isEmpty);
  });

  test('network drop on an answer: the answer is kept and retry continues', () async {
    await h.controller.begin(positionId: 'flutter_dev', level: 'B1');
    await h.say('First answer.');
    await h.say('Second answer.');

    h.api.failNext = InterviewApiError.network;
    await h.say('Third answer.');

    expect(h.state.phase, InterviewPhase.failed);
    expect(h.state.error, InterviewApiError.network);
    expect((await h.interview()).status, 'inProgress');
    expect((await h.turns())[2].answer, 'Third answer.');

    await h.controller.retry();

    expect(h.state.phase, InterviewPhase.waitingForAnswer);
    expect(h.state.error, isNull);
    expect(h.api.nextCalls.last.last.answer, 'Third answer.');
    expect(h.speaker.spoken.last, 'Q4?');
  });

  test('failure on start can be retried with the same interview', () async {
    h.api.failNext = InterviewApiError.aiUnavailable;
    await h.controller.begin(positionId: 'flutter_dev', level: 'B1');
    expect(h.state.phase, InterviewPhase.failed);
    expect(h.state.error, InterviewApiError.aiUnavailable);
    expect((await h.interview()).status, 'inProgress');

    await h.controller.retry();

    expect(h.state.phase, InterviewPhase.waitingForAnswer);
    expect(h.api.startCalls, hasLength(2));
    expect(h.api.startCalls.toSet(), hasLength(1), reason: 'same interview id');
  });

  test('resume: an unanswered question is asked again', () async {
    await h.controller.begin(positionId: 'flutter_dev', level: 'B1');
    await h.say('First answer.');
    final id = h.state.interviewId!;
    h.container.invalidate(interviewControllerProvider);
    h.speaker.spoken.clear();

    await h.controller.resume(id);

    expect(h.state.phase, InterviewPhase.waitingForAnswer);
    expect(h.state.turns.map((t) => t.question), ['Q1?', 'Q2?']);
    expect(h.state.turns.first.answer, 'First answer.');
    expect(h.speaker.spoken, ['Q2?']);
    expect(h.api.startCalls, hasLength(1), reason: 'resuming does not start again');
  });

  test('resume: an answer that was saved but not sent is sent', () async {
    await h.controller.begin(positionId: 'flutter_dev', level: 'B1');
    h.api.failNext = InterviewApiError.network;
    await h.say('First answer.');
    final id = h.state.interviewId!;
    h.container.invalidate(interviewControllerProvider);

    await h.controller.resume(id);

    expect(h.state.phase, InterviewPhase.waitingForAnswer);
    expect(h.state.turns.map((t) => t.question), ['Q1?', 'Q2?']);
    expect(h.speaker.spoken.last, 'Q2?');
  });

  test('resume shows the mistakes found earlier', () async {
    h.api.mistakesFor['He go.'] = const [
      MistakeDraft(original: 'He go', corrected: 'He goes', explanation: 'e'),
    ];
    await h.controller.begin(positionId: 'flutter_dev', level: 'B1');
    await h.say('He go.');
    final id = h.state.interviewId!;
    h.container.invalidate(interviewControllerProvider);

    await h.controller.resume(id);

    expect(h.state.turns.first.mistakes.single.corrected, 'He goes');
  });

  test('an empty answer is not sent', () async {
    await h.controller.begin(positionId: 'flutter_dev', level: 'B1');
    await h.say('   ');

    expect(h.state.phase, InterviewPhase.waitingForAnswer);
    expect(h.state.emptyAnswer, isTrue);
    expect(h.api.nextCalls, isEmpty);
    expect((await h.turns()).single.answer, isNull);

    await h.say('Now I said something.');
    expect(h.state.emptyAnswer, isFalse);
    expect(h.api.nextCalls, hasLength(1));
  });

  test('no microphone permission: nothing is recorded, a hint is shown', () async {
    await h.controller.begin(positionId: 'flutter_dev', level: 'B1');
    h.recognizer.ready = false;

    await h.say('Hello.');

    expect(h.state.micUnavailable, isTrue);
    expect(h.state.phase, InterviewPhase.waitingForAnswer);
    expect(h.recognizer.listening, isFalse);
    expect(h.api.nextCalls, isEmpty);
  });

  test('the partial text is shown while the mic is held', () async {
    await h.controller.begin(positionId: 'flutter_dev', level: 'B1');
    h.recognizer.nextAnswer = 'I have five';
    await h.controller.holdMicDown();

    expect(h.state.phase, InterviewPhase.listening);
    expect(h.state.partialAnswer, 'I have five');
    await h.controller.holdMicUp();
  });

  test('the mic does nothing while the interviewer is still busy', () async {
    final hold = Completer<void>();
    h.api.holdNext = hold;
    final starting = h.controller.begin(positionId: 'flutter_dev', level: 'B1');

    await h.controller.holdMicDown();
    expect(h.recognizer.listening, isFalse);

    hold.complete();
    await starting;
    expect(h.state.phase, InterviewPhase.waitingForAnswer);
  });

  test('leaving the screen while the AI answers loses nothing and does not crash', () async {
    await h.controller.begin(positionId: 'flutter_dev', level: 'B1');
    h.api.mistakesFor['He go.'] = const [
      MistakeDraft(original: 'He go', corrected: 'He goes', explanation: 'e'),
    ];
    final hold = Completer<void>();
    h.api.holdNext = hold;
    h.recognizer.nextAnswer = 'He go.';
    final controller = h.controller;
    await controller.holdMicDown();
    final answering = controller.holdMicUp();
    await pumpEventQueue();

    h.closeScreen();
    await pumpEventQueue();
    hold.complete();
    await answering;

    expect((await h.turns()).map((t) => t.question), ['Q1?', 'Q2?']);
    expect(await h.db.select(h.db.mistakes).get(), hasLength(1));

    h.openScreen();
    final id = (await h.interview()).id;
    await h.controller.resume(id);
    expect(h.state.phase, InterviewPhase.waitingForAnswer);
    expect(h.api.nextCalls, hasLength(1), reason: 'the answer is not sent twice');
    expect(await h.db.select(h.db.mistakes).get(), hasLength(1));
  });

  test('two fingers on the mic send the answer once', () async {
    await h.controller.begin(positionId: 'flutter_dev', level: 'B1');
    h.recognizer.nextAnswer = 'One answer.';
    await Future.wait([h.controller.holdMicDown(), h.controller.holdMicDown()]);
    await Future.wait([h.controller.holdMicUp(), h.controller.holdMicUp()]);

    expect(h.recognizer.startCalls, 1);
    expect(h.api.nextCalls, hasLength(1));
    expect(await h.turns(), hasLength(2));
  });

  test('releasing the mic during the permission dialog does not start listening', () async {
    await h.controller.begin(positionId: 'flutter_dev', level: 'B1');
    final dialog = Completer<void>();
    h.recognizer.readyGate = dialog;

    final down = h.controller.holdMicDown();
    await h.controller.holdMicUp();
    dialog.complete();
    await down;

    expect(h.recognizer.listening, isFalse);
    expect(h.state.phase, InterviewPhase.waitingForAnswer);
  });

  test('text heard after the mic is released does not reappear', () async {
    await h.controller.begin(positionId: 'flutter_dev', level: 'B1');
    h.recognizer.nextAnswer = 'Answer.';
    await h.controller.holdMicDown();
    await h.controller.holdMicUp();
    h.recognizer.onPartial!('late words');
    expect(h.state.partialAnswer, isEmpty);
  });

  test('closing the screen while listening stops the microphone', () async {
    await h.controller.begin(positionId: 'flutter_dev', level: 'B1');
    await h.controller.holdMicDown();
    h.closeScreen();
    await pumpEventQueue();
    expect(h.recognizer.listening, isFalse);
  });

  test('an interview the server will not continue is closed', () async {
    await h.controller.begin(positionId: 'flutter_dev', level: 'B1');
    h.api.failNext = InterviewApiError.notAllowed;
    await h.say('Answer.');

    expect(h.state.error, InterviewApiError.notAllowed);
    expect((await h.interview()).status, 'abandoned');
  });

  test('resuming an interview that does not exist shows an error', () async {
    await h.controller.resume('no-such-id');
    expect(h.state.phase, InterviewPhase.failed);
    expect(h.state.error, InterviewApiError.notAllowed);
  });
}