import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local/app_database.dart';
import '../../data/repositories/providers.dart';
import '../../l10n/gen/app_localizations.dart';

/// Finished interviews, newest first.
final historyProvider = StreamProvider<List<Interview>>(
  (ref) => ref.watch(interviewRepositoryProvider).watchHistory(),
);

/// List of past interviews.
class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final history = ref.watch(historyProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.historyTitle)),
      body: switch (history) {
        AsyncData(:final value) when value.isEmpty =>
          Center(child: Text(l10n.historyEmpty)),
        AsyncData(:final value) => ListView(
            children: [
              for (final interview in value)
                ListTile(
                  title: Text(interview.positionId),
                  subtitle: Text(interview.level),
                ),
            ],
          ),
        AsyncError(:final error) => Center(child: Text('$error')),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}
