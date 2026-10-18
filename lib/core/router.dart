// Routes, guarded by the auth state: no control plane → connect,
// signed out → login, signed in → the tabs.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/agents/agents_screen.dart';
import '../features/auth/login_screen.dart';
import '../features/connect/connect_screen.dart';
import '../features/inbox/inbox_screen.dart';
import '../features/requests/request_detail_screen.dart';
import '../features/requests/requests_screen.dart';
import '../features/settings/settings_screen.dart';
import 'session/auth.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier(0);
  ref.listen(authProvider, (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: '/inbox',
    refreshListenable: refresh,
    redirect: (context, state) {
      final loc = state.matchedLocation;
      return switch (ref.read(authProvider)) {
        AuthBooting() => loc == '/boot' ? null : '/boot',
        AuthNeedsServer() => loc == '/connect' ? null : '/connect',
        AuthSignedOut() => loc == '/login' ? null : '/login',
        AuthSignedIn() => const {'/boot', '/connect', '/login'}.contains(loc) ? '/inbox' : null,
      };
    },
    routes: [
      GoRoute(path: '/boot', builder: (_, _) => const _Boot()),
      GoRoute(path: '/connect', builder: (_, _) => const ConnectScreen()),
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => _Tabs(shell),
        branches: [
          StatefulShellBranch(
            routes: [GoRoute(path: '/inbox', builder: (_, _) => const InboxScreen())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: '/requests', builder: (_, _) => const RequestsScreen())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: '/agents', builder: (_, _) => const AgentsScreen())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: '/settings', builder: (_, _) => const SettingsScreen())],
          ),
        ],
      ),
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

class _Tabs extends StatelessWidget {
  const _Tabs(this.shell);
  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: shell,
    bottomNavigationBar: NavigationBar(
      selectedIndex: shell.currentIndex,
      onDestinationSelected: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex),
      destinations: const [
        NavigationDestination(icon: Icon(Icons.inbox_outlined), selectedIcon: Icon(Icons.inbox), label: 'Inbox'),
        NavigationDestination(
          icon: Icon(Icons.list_alt_outlined),
          selectedIcon: Icon(Icons.list_alt),
          label: 'Requests',
        ),
        NavigationDestination(icon: Icon(Icons.dns_outlined), selectedIcon: Icon(Icons.dns), label: 'Agents'),
        NavigationDestination(
          icon: Icon(Icons.settings_outlined),
          selectedIcon: Icon(Icons.settings),
          label: 'Settings',
        ),
      ],
    ),
  );
}
