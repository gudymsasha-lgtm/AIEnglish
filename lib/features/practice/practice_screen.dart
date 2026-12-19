import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local/app_database.dart';
import '../../data/repositories/providers.dart';
import '../../l10n/gen/app_localizations.dart';

/// Mistakes not yet marked as learned.
final openMistakesProvider = StreamProvider<List<Mistake>>(
  (ref) => ref.watch(practiceRepositoryProvider).watchOpenMistakes(),
);

/// Offline practice of mistakes and words.
class PracticeScreen extends ConsumerWidget {
  const PracticeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final mistakes = ref.watch(openMistakesProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.practiceTitle)),
      body: switch (mistakes) {
        AsyncData(:final value) when value.isEmpty =>
          Center(child: Text(l10n.practiceEmpty)),
        AsyncData(:final value) => ListView(
            children: [
              for (final mistake in value)
                ListTile(
                  title: Text(mistake.original),
                  subtitle: Text(mistake.corrected),
                ),
            ],
          ),
        AsyncError(:final error) => Center(child: Text('$error')),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}
