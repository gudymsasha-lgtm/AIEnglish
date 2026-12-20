import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
  @override
  InterviewState build() {
    final speaker = ref.read(speakerProvider);
    ref.onDispose(() => unawaited(speaker.stop()));
    return const InterviewState();
  }

  void _set(InterviewState next) {
    if (ref.mounted) state = next;
  }

  /// Starts a new interview for [positionId] at [level].
  Future<void> begin({required String positionId, required String level}) async {
    if (state.phase != InterviewPhase.idle) return;
    _set(InterviewState(positionId: positionId, level: level, phase: InterviewPhase.starting));
    final id = await ref.read(interviewRepositoryProvider)
        .startInterview(positionId: positionId, level: level);
    _set(state.copyWith(interviewId: id));
    await _requestFirstQuestion();
  }

  /// Continues an unfinished interview from where it stopped.
  Future<void> resume(String interviewId) async {
    if (state.phase != InterviewPhase.idle) return;
    final interviews = ref.read(interviewRepositoryProvider);
    final interview = await interviews.interviewById(interviewId);
    if (interview == null) return;
    final turns = await interviews.turnsOf(interviewId);
    final mistakes = await ref.read(practiceRepositoryProvider).mistakesOf(interviewId);
    _set(InterviewState(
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
  }

  /// After a failure: repeats the call that failed.
  Future<void> retry() async {
    if (state.phase != InterviewPhase.failed || state.error == InterviewApiError.dailyLimit) return;
    _set(state.copyWith(clearError: true, phase: InterviewPhase.starting));
    await _continue();
  }

  Future<void> holdMicDown() async {
    if (state.phase != InterviewPhase.waitingForAnswer) return;
    final recognizer = ref.read(speechRecognizerProvider);
    if (!await recognizer.ensureReady()) {
      _set(state.copyWith(micUnavailable: true));
      return;
    }
    _set(state.copyWith(
      phase: InterviewPhase.listening,
      partialAnswer: '',
      emptyAnswer: false,
      micUnavailable: false,
    ));
    await recognizer.start(onPartial: (text) => _set(state.copyWith(partialAnswer: text)));
  }

  Future<void> holdMicUp() async {
    if (state.phase != InterviewPhase.listening) return;
    final answer = (await ref.read(speechRecognizerProvider).stop()).trim();
    if (answer.isEmpty) {
      _set(state.copyWith(phase: InterviewPhase.waitingForAnswer, partialAnswer: '', emptyAnswer: true));
      return;
    }
    final last = state.turns.last;
    await ref.read(interviewRepositoryProvider).saveAnswer(turnId: last.turnId, answer: answer);
    _set(state.copyWith(
      partialAnswer: '',
      turns: [...state.turns.sublist(0, state.turns.length - 1), last.copyWith(answer: answer)],
    ));
    _syncLater();
    await _sendAnswers();
  }

  /// Picks the next step from what is already stored.
  Future<void> _continue() async {
    if (state.turns.isEmpty) return _requestFirstQuestion();
    final last = state.turns.last;
    if (last.answer == null) return _ask(last.question);
    return _sendAnswers();
  }

  Future<void> _requestFirstQuestion() async {
    final id = state.interviewId!;
    final StartResult result;
    try {
      result = await ref.read(interviewApiProvider)
          .start(interviewId: id, positionId: state.positionId, level: state.level);
    } catch (error) {
      final reason = mapInterviewError(error);
      if (reason == InterviewApiError.dailyLimit) {
        await ref.read(interviewRepositoryProvider).abandonInterview(id);
        _syncLater();
      }
      _set(state.copyWith(phase: InterviewPhase.failed, error: reason));
      return;
    }
    await _addQuestion(result.question);
  }

  Future<void> _sendAnswers() async {
    _set(state.copyWith(phase: InterviewPhase.sending));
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
      _set(state.copyWith(phase: InterviewPhase.failed, error: mapInterviewError(error)));
      return;
    }

    final last = state.turns.last;
    final practice = ref.read(practiceRepositoryProvider);
    for (final m in result.mistakes) {
      await practice.addMistake(
        interviewId: id,
        turnId: last.turnId,
        original: m.original,
        corrected: m.corrected,
        explanation: m.explanation,
      );
    }
    _set(state.copyWith(turns: [
      ...state.turns.sublist(0, state.turns.length - 1),
      last.copyWith(mistakes: result.mistakes),
    ]));

    if (result.done) {
      await ref.read(interviewRepositoryProvider).finishInterview(id);
      _set(state.copyWith(phase: InterviewPhase.finished));
      _syncLater();
      return;
    }
    await _addQuestion(result.nextQuestion!);
  }

  Future<void> _addQuestion(String question) async {
    final turnId = await ref.read(interviewRepositoryProvider)
        .addTurn(interviewId: state.interviewId!, question: question);
    _set(state.copyWith(turns: [...state.turns, TurnView(turnId: turnId, question: question)]));
    await _ask(question);
  }

  Future<void> _ask(String question) async {
    _set(state.copyWith(phase: InterviewPhase.speaking));
    try {
      await ref.read(speakerProvider).speak(question);
    } catch (error) {
      // The question is on the screen anyway; silence is not a reason to stop.
      debugPrint('Speaking failed: $error');
    }
    _set(state.copyWith(phase: InterviewPhase.waitingForAnswer));
  }

  void _syncLater() => unawaited(ref.read(syncControllerProvider).syncNow());
}

final interviewControllerProvider =
    NotifierProvider.autoDispose<InterviewController, InterviewState>(InterviewController.new);
