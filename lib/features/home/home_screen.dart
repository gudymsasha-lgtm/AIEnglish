import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/local/database_provider.dart';
import '../../l10n/gen/app_localizations.dart';
import '../auth/auth_providers.dart';
import '../auth/auth_repository.dart';
import '../interview/interview_providers.dart';
import '../interview/positions_repository.dart';

const _levels = ['A1', 'A2', 'B1', 'B2', 'C1'];

enum _MenuAction { signOut, deleteAccount }

/// Start of a new interview: position, level, today's limit; or continue an
/// unfinished one.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  String? _positionId;
  String _level = 'B1';

  /// The count is per UTC day: when the app comes back (maybe on a new day),
  /// ask the server again.
  late final AppLifecycleListener _lifecycle = AppLifecycleListener(
    onResume: () => ref.invalidate(remainingTodayProvider),
  );

  @override
  void initState() {
    super.initState();
    _lifecycle; // start listening
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _openInterview(String location) async {
    await context.push(location);
    // The interview may have used up a start or hit the limit.
    ref.invalidate(remainingTodayProvider);
  }

  Future<void> _signOut() async {
    try {
      await ref.read(authRepositoryProvider).signOut();
    } on AuthFailure {
      // Already signed out locally or offline: nothing to show.
    }
  }

  Future<void> _deleteAccount() async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.deleteAccount),
        content: Text(l10n.deleteAccountQuestion),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.cancel)),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.deleteAccountConfirm),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final db = ref.read(appDatabaseProvider);
    try {
      await ref.read(authRepositoryProvider).deleteAccount();
    } on AuthFailure catch (failure) {
      messenger.showSnackBar(SnackBar(
        content: Text(failure.code == AuthFailureCode.network ? l10n.errorNetwork : l10n.errorUnknown),
      ));
      return;
    }
    await db.clearUserData();
  }

  void _reload() {
    ref.invalidate(positionsProvider);
    ref.invalidate(remainingTodayProvider);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final positions = ref.watch(positionsProvider);
    final remaining = ref.watch(remainingTodayProvider);
    final unfinished = ref.watch(unfinishedInterviewProvider).value;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.homeTitle),
        actions: [
          PopupMenuButton<_MenuAction>(
            tooltip: l10n.menuTooltip,
            onSelected: (action) => switch (action) {
              _MenuAction.signOut => _signOut(),
              _MenuAction.deleteAccount => _deleteAccount(),
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: _MenuAction.signOut,
                child: ListTile(leading: const Icon(Icons.logout), title: Text(l10n.signOutButton)),
              ),
              PopupMenuItem(
                value: _MenuAction.deleteAccount,
                child: ListTile(leading: const Icon(Icons.delete_forever), title: Text(l10n.deleteAccount)),
              ),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (unfinished != null)
            Card(
              child: ListTile(
                leading: const Icon(Icons.play_circle_outline),
                title: Text(l10n.resumeTitle),
                subtitle: Text(_titleOf(positions.value, unfinished.positionId)),
                trailing: FilledButton.tonal(
                  onPressed: () => _openInterview('/interview/${unfinished.id}'),
                  child: Text(l10n.resumeButton),
                ),
              ),
            ),
          if (positions.hasError || remaining.hasError)
            _NeedInternet(onRetry: _reload)
          else if (!positions.hasValue || !remaining.hasValue)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            )
          else ..._form(l10n, positions.requireValue, remaining.requireValue),
        ],
      ),
    );
  }

  List<Widget> _form(AppLocalizations l10n, List<Position> positions, int remaining) {
    final theme = Theme.of(context);
    final canStart = _positionId != null && remaining > 0;
    return [
      const SizedBox(height: 8),
      Text(l10n.positionLabel, style: theme.textTheme.titleMedium),
      const SizedBox(height: 8),
      DropdownMenu<String>(
        key: const Key('position'),
        expandedInsets: EdgeInsets.zero,
        hintText: l10n.positionHint,
        initialSelection: _positionId,
        requestFocusOnTap: false,
        menuHeight: 320,
        dropdownMenuEntries: [
          for (final position in positions) DropdownMenuEntry(value: position.id, label: position.titleUk),
        ],
        onSelected: (id) => setState(() => _positionId = id),
      ),
      const SizedBox(height: 24),
      Text(l10n.levelLabel, style: theme.textTheme.titleMedium),
      const SizedBox(height: 8),
      SegmentedButton<String>(
        segments: [for (final level in _levels) ButtonSegment(value: level, label: Text(level))],
        selected: {_level},
        onSelectionChanged: (selection) => setState(() => _level = selection.single),
      ),
      const SizedBox(height: 24),
      Text(
        l10n.todayLeft(remaining, dailyInterviewLimit),
        style: theme.textTheme.bodyLarge,
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 12),
      FilledButton(
        onPressed: canStart
            ? () => _openInterview(Uri(
                  path: '/interview/new',
                  queryParameters: {'position': _positionId!, 'level': _level},
                ).toString())
            : null,
        child: Text(l10n.startButton),
      ),
    ];
  }

  static String _titleOf(List<Position>? positions, String id) {
    for (final position in positions ?? const <Position>[]) {
      if (position.id == id) return position.titleUk;
    }
    return id;
  }
}

class _NeedInternet extends StatelessWidget {
  const _NeedInternet({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        children: [
          const Icon(Icons.wifi_off, size: 48),
          const SizedBox(height: 12),
          Text(l10n.needInternet, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: onRetry, child: Text(l10n.retryButton)),
        ],
      ),
    );
  }
}
