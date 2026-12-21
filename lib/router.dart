import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'features/auth/auth_providers.dart';
import 'features/auth/login_screen.dart';
import 'features/history/history_screen.dart';
import 'features/history/interview_review_screen.dart';
import 'features/home/home_screen.dart';
import 'features/interview/interview_screen.dart';
import 'features/practice/practice_screen.dart';
import 'l10n/gen/app_localizations.dart';

/// App routes: `/login`, and when signed in `/` (new interview), `/history`,
/// `/practice` as tabs of one bottom navigation bar.
final routerProvider = Provider<GoRouter>((ref) {
  final auth = ref.watch(authRepositoryProvider);

  // Re-run the redirect on every sign-in and sign-out.
  final authChanged = ValueNotifier<int>(0);
  final subscription =
      auth.authStateChanges().listen((_) => authChanged.value++);

  final router = GoRouter(
    initialLocation: '/',
    refreshListenable: authChanged,
    redirect: (context, state) {
      final signedIn = auth.currentUser != null;
      final onLogin = state.matchedLocation == '/login';
      if (!signedIn) return onLogin ? null : '/login';
      if (onLogin) return '/';
      return null;
    },
    routes: [
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      // Over the tabs: `/interview/new?position=..&level=..` or `/interview/<id>` to continue.
      GoRoute(
        path: '/interview/:id',
        builder: (_, state) {
          final id = state.pathParameters['id']!;
          final query = state.uri.queryParameters;
          return id == 'new'
              ? InterviewScreen.start(
                  positionId: query['position'] ?? '',
                  level: const {'A1', 'A2', 'B1', 'B2', 'C1'}.contains(query['level']) ? query['level']! : 'B1',
                )
              : InterviewScreen.resume(resumeId: id);
        },
      ),
      // A past interview, read-only, over the tabs.
      GoRoute(
        path: '/history/:id',
        builder: (_, state) => InterviewReviewScreen(interviewId: state.pathParameters['id']!),
      ),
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
  ref.onDispose(() {
    subscription.cancel();
    authChanged.dispose();
    router.dispose();
  });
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
