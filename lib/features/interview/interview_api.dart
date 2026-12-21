import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart' show FunctionException, FunctionsFetchException;

/// Why a call to the AI interviewer failed, in terms the screen can explain.
enum InterviewApiError { dailyLimit, network, aiUnavailable, notAllowed, unknown }

class InterviewApiException implements Exception {
  const InterviewApiException(this.error, [this.cause]);

  final InterviewApiError error;
  final Object? cause;

  @override
  String toString() => 'InterviewApiException($error, $cause)';
}

/// One question of the interview and the candidate's answer to it.
class QaPair {
  const QaPair({required this.question, required this.answer});

  final String question;
  final String answer;

  Map<String, String> toJson() => {'question': question, 'answer': answer};
}

/// A mistake the AI found in an answer.
class MistakeDraft {
  const MistakeDraft({
    required this.original,
    required this.corrected,
    required this.explanation,
  });

  factory MistakeDraft.fromJson(Object? json) {
    if (json case {
      'original': final String original,
      'corrected': final String corrected,
      'explanation': final String explanation,
    }) {
      return MistakeDraft(original: original, corrected: corrected, explanation: explanation);
    }
    throw const FormatException('bad mistake');
  }

  final String original;
  final String corrected;
  final String explanation;
}

class StartResult {
  const StartResult({required this.question, required this.remainingToday});

  factory StartResult.fromJson(Object? json) {
    if (json case {'question': final String question, 'remainingToday': final int remaining}) {
      return StartResult(question: question, remainingToday: remaining);
    }
    throw const FormatException('bad start reply');
  }

  final String question;
  final int remainingToday;
}

class NextResult {
  const NextResult({required this.mistakes, required this.nextQuestion, required this.done});

  factory NextResult.fromJson(Object? json) {
    if (json case {
      'mistakes': final List<Object?> mistakes,
      'nextQuestion': final String? nextQuestion,
      'done': final bool done,
    }) {
      if (!done && nextQuestion == null) throw const FormatException('no next question');
      return NextResult(
        mistakes: mistakes.map(MistakeDraft.fromJson).toList(),
        nextQuestion: nextQuestion,
        done: done,
      );
    }
    throw const FormatException('bad next reply');
  }

  final List<MistakeDraft> mistakes;
  final String? nextQuestion;
  final bool done;
}

/// A new word or phrase from the interview summary.
class SummaryWord {
  const SummaryWord({required this.word, required this.translation, required this.example});

  final String word;
  final String translation;
  final String example;
}

/// The AI's summary of a whole interview.
class SummaryResult {
  const SummaryResult({required this.score, required this.feedback, required this.words});

  factory SummaryResult.fromJson(Object? json) {
    if (json case {
      'score': final int score,
      'feedback': final String feedback,
      'words': final List<Object?> words,
    }) {
      return SummaryResult(score: score, feedback: feedback, words: [
        for (final w in words)
          if (w case {'word': final String word, 'translation': final String translation, 'example': final String example})
            SummaryWord(word: word, translation: translation, example: example)
          else
            throw const FormatException('bad word'),
      ]);
    }
    throw const FormatException('bad summary reply');
  }

  /// 1 to 10.
  final int score;

  /// Two or three sentences in Ukrainian.
  final String feedback;
  final List<SummaryWord> words;
}

/// The AI interviewer on the server (Edge Function `interview`).
abstract interface class InterviewApi {
  /// Starts the interview (counts it against the daily limit once) and
  /// returns the first question.
  Future<StartResult> start({
    required String interviewId,
    required String positionId,
    required String level,
  });

  /// Sends every question with its answer (the last one is the newest answer)
  /// and returns the mistakes in that answer and the next question.
  Future<NextResult> next({
    required String interviewId,
    required String positionId,
    required String level,
    required List<QaPair> turns,
  });

  /// Sends the whole finished conversation and returns its summary:
  /// score, feedback and new words. Counts as one AI call of the interview.
  Future<SummaryResult> summary({
    required String interviewId,
    required String positionId,
    required String level,
    required List<QaPair> turns,
  });
}

/// Turns any failure of a call into a reason the screen can explain.
InterviewApiError mapInterviewError(Object error) {
  if (error is InterviewApiException) return error.error;
  if (error is FunctionsFetchException || error is SocketException || error is TimeoutException) {
    return InterviewApiError.network;
  }
  if (error is FunctionException) {
    return switch (error.status) {
      429 => InterviewApiError.dailyLimit,
      502 || 503 || 504 => InterviewApiError.aiUnavailable,
      403 || 409 => InterviewApiError.notAllowed,
      _ => InterviewApiError.unknown,
    };
  }
  return InterviewApiError.unknown;
}
