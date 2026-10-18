// The user's own requests, open ones first, and the way to ask for
// access.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/session/auth.dart';
import '../../core/widgets/widgets.dart';
import '../account/account_button.dart';
import 'data.dart';
import 'request_tile.dart';

class RequestsScreen extends ConsumerWidget {
  const RequestsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    final mine = ref.watch(myRequestsProvider);
    final canRequest = auth is AuthSignedIn && auth.me.can('secret.request');

    return Scaffold(
      appBar: AppBar(title: const Text('My requests'), actions: const [AccountButton()]),
      floatingActionButton: canRequest
          ? FloatingActionButton.extended(
              onPressed: () => context.push('/new'),
              icon: const Icon(Icons.add),
              label: const Text('Request access'),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(myRequestsProvider.future),
        child: mine.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ErrorView(e, onRetry: () => ref.invalidate(myRequestsProvider), what: 'your requests'),
          data: (all) {
            if (all.isEmpty) {
              return EmptyState(
                title: 'No requests yet',
                body: canRequest ? 'Tap Request access to ask for a secret.' : null,
              );
            }
            final open = all.where((r) => r.isOpen).toList();
            final closed = all.where((r) => !r.isOpen).toList();
            return ListView(
              padding: const EdgeInsets.only(bottom: 88),
              children: [
                for (final r in open) RequestTile(r),
                if (closed.isNotEmpty) ...[const SectionLabel('Closed'), for (final r in closed) RequestTile(r)],
              ],
            );
          },
        ),
      ),
    );
  }
}
