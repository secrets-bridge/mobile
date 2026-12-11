// Routes, guarded by the auth state: no control plane → connect,
// signed out → login, signed in → two tabs, Approve and My requests.
// Someone who can't approve gets My requests alone, without tabs.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/approve/approve_screen.dart';
import '../features/auth/link_screen.dart';
import '../features/auth/login_screen.dart';
import '../features/connect/connect_screen.dart';
import '../features/requests/new_request_screen.dart';
import '../features/requests/request_detail_screen.dart';
import '../features/requests/requests_screen.dart';
import '../features/requests/data.dart';
import 'session/auth.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier(0);
  ref.listen(authProvider, (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: '/approve',
    refreshListenable: refresh,
    redirect: (context, state) {
      final loc = state.matchedLocation;
      return switch (ref.read(authProvider)) {
        AuthBooting() => loc == '/boot' ? null : '/boot',
        // Scan to sign in is the front door; password sign-in sits one tap behind it.
        AuthNeedsServer() => loc == '/connect' || loc == '/link' ? null : '/link',
        AuthSignedOut() => loc == '/login' || loc == '/link' ? null : '/link',
        AuthSignedIn(:final me) =>
          const {'/boot', '/connect', '/login', '/link'}.contains(loc) || (loc == '/approve' && !me.approves)
              ? (me.approves ? '/approve' : '/requests')
              : null,
      };
    },
    routes: [
      GoRoute(path: '/boot', builder: (_, _) => const _Boot()),
      GoRoute(path: '/connect', builder: (_, _) => const ConnectScreen()),
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      GoRoute(path: '/link', builder: (_, _) => const LinkScreen()),
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => _Tabs(shell),
        branches: [
          StatefulShellBranch(
            routes: [GoRoute(path: '/approve', builder: (_, _) => const ApproveScreen())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: '/requests', builder: (_, _) => const RequestsScreen())],
          ),
        ],
      ),
      GoRoute(path: '/new', builder: (_, _) => const NewRequestScreen()),
      // Full screen, over the tabs; also the target for links into a request.
      GoRoute(
        path: '/r/:id',
        builder: (_, state) => RequestDetailScreen(id: state.pathParameters['id']!),
      ),
    ],
  );
});

class _Boot extends StatelessWidget {
  const _Boot();

  @override
  Widget build(BuildContext context) => const Scaffold(body: Center(child: CircularProgressIndicator()));
}

class _Tabs extends ConsumerWidget {
  const _Tabs(this.shell);
  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    if (auth is! AuthSignedIn || !auth.me.approves) return Scaffold(body: shell);
    final waiting = ref.watch(inboxProvider).value?.items.length ?? 0;

    return Scaffold(
      body: shell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: shell.currentIndex,
        onDestinationSelected: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex),
        destinations: [
          NavigationDestination(
            icon: Badge(
              isLabelVisible: waiting > 0,
              label: Text('$waiting'),
              child: const Icon(Icons.fact_check_outlined),
            ),
            selectedIcon: Badge(
              isLabelVisible: waiting > 0,
              label: Text('$waiting'),
              child: const Icon(Icons.fact_check),
            ),
            label: 'Approve',
          ),
          const NavigationDestination(
            icon: Icon(Icons.list_alt_outlined),
            selectedIcon: Icon(Icons.list_alt),
            label: 'My requests',
          ),
        ],
      ),
    );
  }
}
