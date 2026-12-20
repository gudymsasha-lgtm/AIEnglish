import 'dart:async';

import 'package:ai_english/features/interview/interview_api.dart';

/// Scripted AI interviewer for tests. Questions are "Q1?", "Q2?", ...;
/// after [questionsPerInterview] answers the interview is done.
class FakeInterviewApi implements InterviewApi {
  int questionsPerInterview = 6;
  int remainingToday = 2;

  /// Mistakes returned for an answer, by its text.
  final Map<String, List<MistakeDraft>> mistakesFor = {};

  /// The next call (start or next) fails with this error, once.
  InterviewApiError? failNext;

  /// When set, the next call waits for this before answering.
  Completer<void>? holdNext;

  final List<String> startCalls = [];
  final List<List<QaPair>> nextCalls = [];

  Future<void> _gate() async {
    final hold = holdNext;
    holdNext = null;
    if (hold != null) await hold.future;
    final error = failNext;
    failNext = null;
    if (error != null) throw InterviewApiException(error);
  }

  @override
  Future<StartResult> start({
    required String interviewId,
    required String positionId,
    required String level,
  }) async {
    startCalls.add(interviewId);
    await _gate();
    return StartResult(question: 'Q1?', remainingToday: remainingToday);
  }

  @override
  Future<NextResult> next({
    required String interviewId,
    required String positionId,
    required String level,
    required List<QaPair> turns,
  }) async {
    nextCalls.add(List.of(turns));
    await _gate();
    final mistakes = mistakesFor[turns.last.answer] ?? const [];
    if (turns.length >= questionsPerInterview) {
      return NextResult(mistakes: mistakes, nextQuestion: null, done: true);
    }
    return NextResult(mistakes: mistakes, nextQuestion: 'Q${turns.length + 1}?', done: false);
  }
}
