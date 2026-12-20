import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local/database_provider.dart';
import '../../data/repositories/providers.dart';
import '../../data/sync/sync_providers.dart';
import 'interview_api.dart';
import 'interview_providers.dart';
import 'voice/voice_providers.dart';

enum InterviewPhase {
  /// Nothing started yet.
  idle,

  /// Waiting for the first question.
  starting,

  /// The interviewer is reading a question aloud.
  speaking,

  /// The user can hold the mic and answer.
  waitingForAnswer,

  /// The mic is held.
  listening,

  /// The answer is saved and is being checked by the AI.
  sending,

  finished,

  /// A call failed; [InterviewState.error] says why. `retry` continues.
  failed,
}

/// One question on the screen, with the answer and its mistakes once known.
@immutable
class TurnView {
  const TurnView({
    required this.turnId,
    required this.question,
    this.answer,
    this.mistakes = const [],
  });

  final String turnId;
  final String question;
  final String? answer;
  final List<MistakeDraft> mistakes;

  TurnView copyWith({String? answer, List<MistakeDraft>? mistakes}) => TurnView(
        turnId: turnId,
        question: question,
        answer: answer ?? this.answer,
        mistakes: mistakes ?? this.mistakes,
      );
}

@immutable
class InterviewState {
  const InterviewState({
    this.interviewId,
    this.positionId = '',
    this.level = '',
    this.turns = const [],
    this.phase = InterviewPhase.idle,
    this.error,
    this.partialAnswer = '',
    this.emptyAnswer = false,
    this.micUnavailable = false,
  });

  final String? interviewId;
  final String positionId;
  final String level;
  final List<TurnView> turns;
  final InterviewPhase phase;
  final InterviewApiError? error;

  /// What the recognizer heard so far while the mic is held.
  final String partialAnswer;

  /// The last attempt to answer produced no text.
  final bool emptyAnswer;

  /// No microphone permission or no speech recognition on this phone.
  final bool micUnavailable;

  InterviewState copyWith({
    String? interviewId,
    String? positionId,
    String? level,
    List<TurnView>? turns,
    InterviewPhase? phase,
    InterviewApiError? error,
    bool clearError = false,
    String? partialAnswer,
    bool? emptyAnswer,
    bool? micUnavailable,
  }) {
    return InterviewState(
      interviewId: interviewId ?? this.interviewId,
      positionId: positionId ?? this.positionId,
      level: level ?? this.level,
      turns: turns ?? this.turns,
      phase: phase ?? this.phase,
      error: clearError ? null : (error ?? this.error),
      partialAnswer: partialAnswer ?? this.partialAnswer,
      emptyAnswer: emptyAnswer ?? this.emptyAnswer,
      micUnavailable: micUnavailable ?? this.micUnavailable,
    );
  }
}

/// Runs one interview: asks, listens, stores every step locally first, then
/// asks the AI. A network drop never loses an answer: it is saved before the
/// AI is called, and `retry` or `resume` continues from it.
class InterviewController extends Notifier<InterviewState> {
  /// The finger is on the mic button right now.
  bool _micHeld = false;

  /// `holdMicDown` is still getting the recognizer ready.
  bool _micStarting = false;

  /// Nobody shows this interview (the user went back); work in flight still
  /// finishes and is stored, but nothing is read aloud.
  bool _screenGone = false;

  @override
  InterviewState build() {
    final speaker = ref.read(speakerProvider);
    final recognizer = ref.read(speechRecognizerProvider);
    ref.onCancel(() {
      _screenGone = true;
      unawaited(speaker.stop());
    });
    ref.onResume(() => _screenGone = false);
    ref.onDispose(() {
      unawaited(speaker.stop());
      unawaited(recognizer.stop());
    });
    return const InterviewState();
  }

  void _update(InterviewState Function(InterviewState current) change) {
    if (ref.mounted) state = change(state);
  }

  /// Keeps the controller alive until [body] ends, even if the screen closes,
  /// so an answer the AI already checked is never thrown away.
  Future<void> _keepAliveDuring(Future<void> Function() body) async {
    final link = ref.keepAlive();
    try {
      await body();
    } finally {
      link.close();
    }
  }

  /// Starts a new interview for [positionId] at [level].
  Future<void> begin({required String positionId, required String level}) {
    if (state.phase != InterviewPhase.idle) return Future.value();
    state = InterviewState(positionId: positionId, level: level, phase: InterviewPhase.starting);
    return _keepAliveDuring(() async {
      final id = await ref.read(interviewRepositoryProvider)
          .startInterview(positionId: positionId, level: level);
      _update((s) => s.copyWith(interviewId: id));
      await _requestFirstQuestion();
    });
  }

  /// Continues an unfinished interview from where it stopped.
  Future<void> resume(String interviewId) {
    if (state.interviewId == interviewId && state.phase == InterviewPhase.waitingForAnswer) {
      // Still alive from before: just ask the open question again.
      return _keepAliveDuring(() => _ask(state.turns.last.question));
    }
    if (state.phase != InterviewPhase.idle) return Future.value();
    state = state.copyWith(phase: InterviewPhase.starting);
    return _keepAliveDuring(() async {
      final interviews = ref.read(interviewRepositoryProvider);
      final interview = await interviews.interviewById(interviewId);
      if (interview == null) {
        _update((s) => s.copyWith(phase: InterviewPhase.failed, error: InterviewApiError.notAllowed));
        return;
      }
      final turns = await interviews.turnsOf(interviewId);
      final mistakes = await ref.read(practiceRepositoryProvider).mistakesOf(interviewId);
      _update((_) => InterviewState(
            interviewId: interviewId,
            positionId: interview.positionId,
            level: interview.level,
            phase: InterviewPhase.starting,
            turns: [
              for (final turn in turns)
                TurnView(
                  turnId: turn.id,
                  question: turn.question,
                  answer: turn.answer,
                  mistakes: [
                    for (final m in mistakes.where((m) => m.turnId == turn.id))
                      MistakeDraft(original: m.original, corrected: m.corrected, explanation: m.explanation),
                  ],
                ),
            ],
          ));
      await _continue();
    });
  }

  /// After a failure: repeats the call that failed.
  Future<void> retry() {
    final error = state.error;
    if (state.phase != InterviewPhase.failed ||
        error == InterviewApiError.dailyLimit ||
        error == InterviewApiError.notAllowed) {
      return Future.value();
    }
    state = state.copyWith(clearError: true, phase: InterviewPhase.starting);
    return _keepAliveDuring(_continue);
  }

  Future<void> holdMicDown() async {
    if (state.phase != InterviewPhase.waitingForAnswer || _micStarting) return;
    _micStarting = true;
    _micHeld = true;
    try {
      final recognizer = ref.read(speechRecognizerProvider);
      if (!await recognizer.ensureReady()) {
        _update((s) => s.copyWith(micUnavailable: true));
        return;
      }
      // The finger may have left during the permission dialog.
      if (!_micHeld || !ref.mounted || state.phase != InterviewPhase.waitingForAnswer) return;
      state = state.copyWith(
        phase: InterviewPhase.listening,
        partialAnswer: '',
        emptyAnswer: false,
        micUnavailable: false,
      );
      await recognizer.start(onPartial: (text) {
        if (ref.mounted && state.phase == InterviewPhase.listening) {
          state = state.copyWith(partialAnswer: text);
        }
      });
    } finally {
      _micStarting = false;
    }
  }

  Future<void> holdMicUp() {
    _micHeld = false;
    if (state.phase != InterviewPhase.listening) return Future.value();
    // Leave `listening` at once, so a second finger cannot send the answer again.
    state = state.copyWith(phase: InterviewPhase.sending, partialAnswer: '');
    return _keepAliveDuring(() async {
      final answer = (await ref.read(speechRecognizerProvider).stop()).trim();
      if (answer.isEmpty) {
        _update((s) => s.copyWith(phase: InterviewPhase.waitingForAnswer, emptyAnswer: true));
        return;
      }
      final last = state.turns.last;
      await ref.read(interviewRepositoryProvider).saveAnswer(turnId: last.turnId, answer: answer);
      _update((s) => s.copyWith(
            turns: [...s.turns.sublist(0, s.turns.length - 1), last.copyWith(answer: answer)],
          ));
      _syncLater();
      await _sendAnswers();
    });
  }

  /// Picks the next step from what is already stored.
  Future<void> _continue() async {
    if (state.turns.isEmpty) return _requestFirstQuestion();
    final last = state.turns.last;
    if (last.answer == null) return _ask(last.question);
    return _sendAnswers();
  }

  /// The server will never continue this interview: close it locally too, so
  /// it does not stay "unfinished" forever.
  Future<void> _fail(InterviewApiError reason) async {
    if (reason == InterviewApiError.dailyLimit || reason == InterviewApiError.notAllowed) {
      await ref.read(interviewRepositoryProvider).abandonInterview(state.interviewId!);
      _syncLater();
    }
    _update((s) => s.copyWith(phase: InterviewPhase.failed, error: reason));
  }

  Future<void> _requestFirstQuestion() async {
    final id = state.interviewId!;
    final StartResult result;
    try {
      result = await ref.read(interviewApiProvider)
          .start(interviewId: id, positionId: state.positionId, level: state.level);
    } catch (error) {
      return _fail(mapInterviewError(error));
    }
    final turnId = await ref.read(interviewRepositoryProvider)
        .addTurn(interviewId: id, question: result.question);
    _update((s) => s.copyWith(turns: [...s.turns, TurnView(turnId: turnId, question: result.question)]));
    await _ask(result.question);
  }

  Future<void> _sendAnswers() async {
    _update((s) => s.copyWith(phase: InterviewPhase.sending));
    final id = state.interviewId!;
    final NextResult result;
    try {
      result = await ref.read(interviewApiProvider).next(
            interviewId: id,
            positionId: state.positionId,
            level: state.level,
            turns: [
              for (final turn in state.turns) QaPair(question: turn.question, answer: turn.answer!),
            ],
          );
    } catch (error) {
      return _fail(mapInterviewError(error));
    }

    // Mistakes and the next step are stored together or not at all, so a
    // re-sent answer can never store its mistakes twice.
    final last = state.turns.last;
    final interviews = ref.read(interviewRepositoryProvider);
    final practice = ref.read(practiceRepositoryProvider);
    final nextTurnId = await ref.read(appDatabaseProvider).transaction(() async {
      for (final m in result.mistakes) {
        await practice.addMistake(
          interviewId: id,
          turnId: last.turnId,
          original: m.original,
          corrected: m.corrected,
          explanation: m.explanation,
        );
      }
      if (result.done) {
        await interviews.finishInterview(id);
        return null;
      }
      return interviews.addTurn(interviewId: id, question: result.nextQuestion!);
    });

    _update((s) => s.copyWith(turns: [
          ...s.turns.sublist(0, s.turns.length - 1),
          last.copyWith(mistakes: result.mistakes),
          if (nextTurnId != null) TurnView(turnId: nextTurnId, question: result.nextQuestion!),
        ]));
    if (nextTurnId == null) {
      _update((s) => s.copyWith(phase: InterviewPhase.finished));
      _syncLater();
      return;
    }
    await _ask(result.nextQuestion!);
  }

  Future<void> _ask(String question) async {
    _update((s) => s.copyWith(phase: InterviewPhase.speaking));
    if (!_screenGone) {
      try {
        await ref.read(speakerProvider).speak(question);
      } catch (error) {
        // The question is on the screen anyway; silence is not a reason to stop.
        debugPrint('Speaking failed: $error');
      }
    }
    _update((s) => s.copyWith(phase: InterviewPhase.waitingForAnswer));
  }

  void _syncLater() => unawaited(ref.read(syncControllerProvider).syncNow());
}

final interviewControllerProvider =
    NotifierProvider.autoDispose<InterviewController, InterviewState>(InterviewController.new);
