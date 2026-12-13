// Routes, guarded by the auth state: not signed in → Scan to sign in
// (QR only), signed in → the approver inbox and request details. Per ADR
// 0003 (G5) the phone approves and rejects; asking for access, and
// revealing anything, stay in the console.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/approve/approve_screen.dart';
import '../features/auth/link_screen.dart';
import '../features/requests/request_detail_screen.dart';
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
        // QR only (ADR 0003): no password or typed code on the phone.
        AuthNeedsServer() || AuthSignedOut() => loc == '/link' ? null : '/link',
        AuthSignedIn() => const {'/boot', '/link'}.contains(loc) ? '/approve' : null,
      };
    },
    routes: [
      GoRoute(path: '/boot', builder: (_, _) => const _Boot()),
      GoRoute(path: '/link', builder: (_, _) => const LinkScreen()),
      GoRoute(path: '/approve', builder: (_, _) => const ApproveScreen()),
      // Full screen, over the inbox; also the target for links into a request.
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
