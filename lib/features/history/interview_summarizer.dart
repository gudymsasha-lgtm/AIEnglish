import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local/app_database.dart';
import '../../data/local/database_provider.dart';
import '../../data/repositories/interview_repository.dart';
import '../../data/repositories/practice_repository.dart';
import '../../data/repositories/providers.dart';
import '../interview/interview_api.dart';
import '../interview/interview_providers.dart';

/// Asks the AI for the summary of a finished interview and stores it:
/// score and feedback on the interview, new words for practice.
/// Does nothing when there is nothing to do, so calling it twice is safe.
class InterviewSummarizer {
  InterviewSummarizer({
    required this.db,
    required this.interviews,
    required this.practice,
    required this.api,
  });

  final AppDatabase db;
  final InterviewRepository interviews;
  final PracticeRepository practice;
  final InterviewApi api;

  /// Throws [InterviewApiException] when the AI call fails; then nothing is stored.
  Future<void> summarize(String interviewId) async {
    final interview = await interviews.interviewById(interviewId);
    if (interview == null || !needsSummary(interview)) return;
    final turns = [
      for (final turn in await interviews.turnsOf(interviewId))
        if (turn.answer != null) QaPair(question: turn.question, answer: turn.answer!),
    ];
    if (turns.isEmpty) return;

    final result = await api.summary(
      interviewId: interviewId,
      positionId: interview.positionId,
      level: interview.level,
      turns: turns,
    );

    await db.transaction(() async {
      // Another call may have finished first: keep the first summary only.
      final now = await interviews.interviewById(interviewId);
      if (now == null || now.score != null) return;
      await interviews.saveSummary(interviewId, score: result.score, feedback: result.feedback);
      for (final w in result.words) {
        await practice.addWord(
          interviewId: interviewId,
          word: w.word,
          translation: w.translation,
          example: w.example,
        );
      }
    });
  }

  /// A finished interview without a summary yet.
  static bool needsSummary(Interview interview) =>
      interview.status == 'finished' && interview.score == null;
}

final interviewSummarizerProvider = Provider<InterviewSummarizer>(
  (ref) => InterviewSummarizer(
    db: ref.watch(appDatabaseProvider),
    interviews: ref.watch(interviewRepositoryProvider),
    practice: ref.watch(practiceRepositoryProvider),
    api: ref.watch(interviewApiProvider),
  ),
);
