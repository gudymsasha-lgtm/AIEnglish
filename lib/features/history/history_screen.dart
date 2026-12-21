import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../data/repositories/interview_repository.dart';
import '../../data/repositories/providers.dart';
import '../../data/sync/sync_providers.dart';
import '../../l10n/gen/app_localizations.dart';

/// Finished interviews with their mistake counts, newest first.
final historyProvider = StreamProvider<List<HistoryEntry>>(
  (ref) => ref.watch(interviewRepositoryProvider).watchHistorySummaries(),
);

/// Position id → Ukrainian title, from the phone's copy (works offline).
final positionTitlesProvider = StreamProvider<Map<String, String>>(
  (ref) => ref.watch(positionTitlesRepositoryProvider).watchUkTitles(),
);

/// When an interview started, in the phone's local time.
String formatInterviewDate(DateTime startedAt) =>
    DateFormat.yMMMd('uk').add_Hm().format(startedAt.toLocal());

/// "Помилок: N", or "Без помилок".
String mistakesText(AppLocalizations l10n, int count) =>
    count == 0 ? l10n.historyNoMistakes : l10n.historyMistakes(count);

/// List of past interviews. Pull down to sync with the server.
class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key});

  Future<void> _refresh(BuildContext context, WidgetRef ref) async {
    final ok = await ref.read(syncControllerProvider).syncNow();
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).syncFailed)),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final history = ref.watch(historyProvider);
    final titles = ref.watch(positionTitlesProvider).value ?? const {};
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.historyTitle)),
      body: switch (history) {
        AsyncData(:final value) => RefreshIndicator(
            onRefresh: () => _refresh(context, ref),
            child: ListView(
              // Scrollable even when empty, so the pull gesture works.
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                if (value.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 160),
                    child: Center(child: Text(l10n.historyEmpty)),
                  ),
                for (final entry in value)
                  ListTile(
                    title: Text(titles[entry.interview.positionId] ?? entry.interview.positionId),
                    subtitle: Text([
                      formatInterviewDate(entry.interview.startedAt),
                      entry.interview.level,
                      if (entry.interview.score != null) '${entry.interview.score}/10',
                    ].join(' · ')),
                    trailing: Text(
                      mistakesText(l10n, entry.mistakeCount),
                      style: entry.mistakeCount > 0 ? TextStyle(color: theme.colorScheme.error) : null,
                    ),
                    onTap: () => context.push('/history/${entry.interview.id}'),
                  ),
              ],
            ),
          ),
        AsyncError(:final error) => Center(child: Text('$error')),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}
