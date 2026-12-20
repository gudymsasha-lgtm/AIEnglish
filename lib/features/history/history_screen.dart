import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local/app_database.dart';
import '../../data/repositories/providers.dart';
import '../../data/sync/sync_providers.dart';
import '../../l10n/gen/app_localizations.dart';

/// Finished interviews, newest first.
final historyProvider = StreamProvider<List<Interview>>(
  (ref) => ref.watch(interviewRepositoryProvider).watchHistory(),
);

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
                for (final interview in value)
                  ListTile(
                    title: Text(interview.positionId),
                    subtitle: Text(interview.level),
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
