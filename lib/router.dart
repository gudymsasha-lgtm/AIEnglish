import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'features/history/history_screen.dart';
import 'features/home/home_screen.dart';
import 'features/practice/practice_screen.dart';
import 'l10n/gen/app_localizations.dart';

/// App routes: `/` (new interview), `/history`, `/practice`,
/// shown as tabs of one bottom navigation bar.
final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: '/',
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => _MainShell(shell: shell),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(path: '/', builder: (_, _) => const HomeScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/history', builder: (_, _) => const HistoryScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
                path: '/practice', builder: (_, _) => const PracticeScreen()),
          ]),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

class _MainShell extends StatelessWidget {
  const _MainShell({required this.shell});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      body: shell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: shell.currentIndex,
        onDestinationSelected: (index) =>
            shell.goBranch(index, initialLocation: index == shell.currentIndex),
        destinations: [
          NavigationDestination(
              icon: const Icon(Icons.mic_none), label: l10n.homeTitle),
          NavigationDestination(
              icon: const Icon(Icons.history), label: l10n.historyTitle),
          NavigationDestination(
              icon: const Icon(Icons.school_outlined),
              label: l10n.practiceTitle),
        ],
      ),
    );
  }
}
