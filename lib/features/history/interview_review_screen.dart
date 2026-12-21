import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local/app_database.dart';
import '../../data/repositories/providers.dart';
import '../../l10n/gen/app_localizations.dart';
import '../interview/interview_api.dart';
import '../interview/interview_controller.dart';
import '../interview/widgets/chat_bubble.dart';
import 'history_screen.dart';
import 'interview_summarizer.dart';

/// A past interview as it was: its turns with the mistakes of each answer.
class InterviewReview {
  const InterviewReview({required this.interview, required this.turns, this.words = const []});

  final Interview interview;
  final List<TurnView> turns;

  /// New words from this interview's summary.
  final List<VocabularyItem> words;

  bool get hasAnswers => turns.any((t) => t.answer != null);

  int get mistakeCount => turns.fold(0, (sum, t) => sum + t.mistakes.length);
}

/// Reads one interview from the phone (works offline); null if it is not there.
final reviewProvider = FutureProvider.autoDispose.family<InterviewReview?, String>((ref, id) async {
  final interviews = ref.watch(interviewRepositoryProvider);
  final interview = await interviews.interviewById(id);
  if (interview == null) return null;
  final turns = await interviews.turnsOf(id);
  final practice = ref.watch(practiceRepositoryProvider);
  final mistakes = await practice.mistakesOf(id);
  final words = await practice.wordsOf(id);
  return InterviewReview(interview: interview, words: words, turns: [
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
              if (r.hasAnswers && (r.interview.score != null || InterviewSummarizer.needsSummary(r.interview)))
                _SummaryCard(review: r),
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

/// Score, feedback and new words of the interview. When the summary is still
/// missing, asks for it once (needs internet) and shows why it did not work.
class _SummaryCard extends ConsumerStatefulWidget {
  const _SummaryCard({required this.review});

  final InterviewReview review;

  @override
  ConsumerState<_SummaryCard> createState() => _SummaryCardState();
}

class _SummaryCardState extends ConsumerState<_SummaryCard> {
  bool _loading = false;
  InterviewApiError? _error;

  @override
  void initState() {
    super.initState();
    if (widget.review.interview.score == null) _summarize();
  }

  Future<void> _summarize() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ref.read(interviewSummarizerProvider).summarize(widget.review.interview.id);
      if (!mounted) return;
      ref.invalidate(reviewProvider(widget.review.interview.id));
    } on InterviewApiException catch (e) {
      if (mounted) setState(() => _error = e.error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final interview = widget.review.interview;
    final score = interview.score;

    final List<Widget> body;
    if (score != null) {
      body = [
        Text(l10n.summaryScore(score), style: theme.textTheme.titleLarge),
        if (interview.feedback != null) ...[
          const SizedBox(height: 8),
          Text(interview.feedback!),
        ],
        if (widget.review.words.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(l10n.summaryWords, style: theme.textTheme.titleSmall),
          const SizedBox(height: 4),
          for (final w in widget.review.words) Text('${w.word} — ${w.translation}'),
        ],
      ];
    } else if (_loading) {
      body = [
        Row(children: [
          const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
          const SizedBox(width: 12),
          Text(l10n.summaryLoading),
        ]),
      ];
    } else {
      final error = _error ?? InterviewApiError.unknown;
      final canRetry = error != InterviewApiError.notAllowed;
      body = [
        Text(switch (error) {
          InterviewApiError.network => l10n.summaryOffline,
          InterviewApiError.notAllowed => l10n.summaryLimit,
          _ => l10n.summaryFailed,
        }),
        if (canRetry) ...[
          const SizedBox(height: 8),
          OutlinedButton(onPressed: _summarize, child: Text(l10n.summaryRetry)),
        ],
      ];
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.summaryTitle, style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            ...body,
          ],
        ),
      ),
    );
  }
}
