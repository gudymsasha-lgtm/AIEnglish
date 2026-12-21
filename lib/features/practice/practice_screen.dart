import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local/app_database.dart';
import '../../data/repositories/providers.dart';
import '../../l10n/gen/app_localizations.dart';
import 'practice_card.dart';
import 'practice_queue.dart';

/// Mistakes not yet marked as learned.
final openMistakesProvider = StreamProvider<List<Mistake>>(
  (ref) => ref.watch(practiceRepositoryProvider).watchOpenMistakes(),
);

/// Words not yet marked as learned.
final openWordsProvider = StreamProvider<List<VocabularyItem>>(
  (ref) => ref.watch(practiceRepositoryProvider).watchOpenWords(),
);

enum _Section { mistakes, words }

/// Offline practice: one card at a time, mistakes and words.
class PracticeScreen extends ConsumerStatefulWidget {
  const PracticeScreen({super.key});

  @override
  ConsumerState<PracticeScreen> createState() => _PracticeScreenState();
}

class _PracticeScreenState extends ConsumerState<PracticeScreen> {
  _Section _section = _Section.mistakes;

  /// Cards put off with "Ще повторю" in this visit (no spaced repetition).
  final List<String> _postponedMistakes = [];
  final List<String> _postponedWords = [];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.practiceTitle)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: SegmentedButton<_Section>(
              segments: [
                ButtonSegment(value: _Section.mistakes, label: Text(l10n.practiceMistakes)),
                ButtonSegment(value: _Section.words, label: Text(l10n.practiceWords)),
              ],
              selected: {_section},
              onSelectionChanged: (s) => setState(() => _section = s.single),
            ),
          ),
          Expanded(
            child: switch (_section) {
              _Section.mistakes => _mistakes(l10n),
              _Section.words => _words(l10n),
            },
          ),
        ],
      ),
    );
  }

  Widget _mistakes(AppLocalizations l10n) {
    return switch (ref.watch(openMistakesProvider)) {
      AsyncData(:final value) when value.isEmpty => Center(child: Text(l10n.practiceEmpty)),
      AsyncData(:final value) => () {
          final queue = practiceQueue(value, _postponedMistakes, (m) => m.id);
          final card = queue.first;
          return PracticeCard(
            key: ValueKey('mistake-${card.id}-${_postponedMistakes.length}'),
            hint: l10n.practiceTryFirst,
            front: card.original,
            back: card.corrected,
            note: card.explanation,
            counter: l10n.practiceCounter(1, queue.length),
            onKnow: () => _know(
              learn: () => ref.read(practiceRepositoryProvider).markMistakeLearned(card.id),
              undo: () => ref.read(practiceRepositoryProvider).unmarkMistakeLearned(card.id),
            ),
            onAgain: () => setState(() => _postponedMistakes
              ..remove(card.id)
              ..add(card.id)),
          );
        }(),
      AsyncError(:final error) => Center(child: Text('$error')),
      _ => const Center(child: CircularProgressIndicator()),
    };
  }

  Widget _words(AppLocalizations l10n) {
    return switch (ref.watch(openWordsProvider)) {
      AsyncData(:final value) when value.isEmpty => Center(child: Text(l10n.practiceWordsEmpty)),
      AsyncData(:final value) => () {
          final queue = practiceQueue(value, _postponedWords, (w) => w.id);
          final card = queue.first;
          return PracticeCard(
            key: ValueKey('word-${card.id}-${_postponedWords.length}'),
            hint: l10n.practiceWordHint,
            front: card.word,
            back: card.translation,
            note: card.example,
            counter: l10n.practiceCounter(1, queue.length),
            onKnow: () => _know(
              learn: () => ref.read(practiceRepositoryProvider).markWordLearned(card.id),
              undo: () => ref.read(practiceRepositoryProvider).unmarkWordLearned(card.id),
            ),
            onAgain: () => setState(() => _postponedWords
              ..remove(card.id)
              ..add(card.id)),
          );
        }(),
      AsyncError(:final error) => Center(child: Text('$error')),
      _ => const Center(child: CircularProgressIndicator()),
    };
  }

  Future<void> _know({required Future<void> Function() learn, required Future<void> Function() undo}) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    await learn();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(l10n.practiceLearned),
        action: SnackBarAction(label: l10n.practiceUndo, onPressed: undo),
      ));
  }
}
