import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local/app_database.dart';
import '../../data/repositories/providers.dart';
import '../../l10n/gen/app_localizations.dart';
import '../interview/interview_api.dart';
import '../interview/interview_controller.dart';
import '../interview/widgets/chat_bubble.dart';
import 'history_screen.dart';

/// A past interview as it was: its turns with the mistakes of each answer.
class InterviewReview {
  const InterviewReview({required this.interview, required this.turns});

  final Interview interview;
  final List<TurnView> turns;

  int get mistakeCount => turns.fold(0, (sum, t) => sum + t.mistakes.length);
}

/// Reads one interview from the phone (works offline); null if it is not there.
final reviewProvider = FutureProvider.autoDispose.family<InterviewReview?, String>((ref, id) async {
  final interviews = ref.watch(interviewRepositoryProvider);
  final interview = await interviews.interviewById(id);
  if (interview == null) return null;
  final turns = await interviews.turnsOf(id);
  final mistakes = await ref.watch(practiceRepositoryProvider).mistakesOf(id);
  return InterviewReview(interview: interview, turns: [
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
  ]);
});

/// The whole conversation of a past interview, read from top to bottom.
class InterviewReviewScreen extends ConsumerWidget {
  const InterviewReviewScreen({super.key, required this.interviewId});

  final String interviewId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final titles = ref.watch(positionTitlesProvider).value ?? const {};
    final review = ref.watch(reviewProvider(interviewId));

    return switch (review) {
      AsyncData(value: null) => Scaffold(
          appBar: AppBar(title: Text(l10n.historyTitle)),
          body: Center(child: Text(l10n.interviewNotFound)),
        ),
      AsyncData(value: final InterviewReview r) => Scaffold(
          appBar: AppBar(title: Text(titles[r.interview.positionId] ?? r.interview.positionId)),
          body: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  '${formatInterviewDate(r.interview.startedAt)} · ${r.interview.level} · '
                  '${mistakesText(l10n, r.mistakeCount)}',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              for (final turn in r.turns) ...[
                ChatBubble(text: turn.question, fromUser: false),
                if (turn.answer != null) ChatBubble(text: turn.answer!, fromUser: true, mistakes: turn.mistakes),
              ],
            ],
          ),
        ),
      AsyncError(:final error) => Scaffold(appBar: AppBar(), body: Center(child: Text('$error'))),
      _ => Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator())),
    };
  }
}
