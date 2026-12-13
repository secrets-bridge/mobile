// What waits on the user's vote, oldest first.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/widgets.dart';
import '../account/account_button.dart';
import '../requests/data.dart';
import '../requests/request_tile.dart';

class ApproveScreen extends ConsumerWidget {
  const ApproveScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inbox = ref.watch(inboxProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('To approve'), actions: const [AccountButton()]),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(inboxProvider.future),
        child: inbox.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ErrorView(e, onRetry: () => ref.invalidate(inboxProvider), what: 'your approvals'),
          data: (box) {
            if (!box.approver) {
              return const EmptyState(
                title: 'Nothing for you here yet',
                body: 'This app is for approvers. Ask for access, and follow your requests, in the console.',
              );
            }
            if (box.items.isEmpty) {
              return const EmptyState(title: 'Nothing to approve', body: 'Pull down to check again.');
            }
            return ListView(
              children: [
                for (final r in box.items) RequestTile(r, forApprover: true),
                if (box.truncated)
                  Padding(
                    padding: const EdgeInsets.all(Sb.pad),
                    child: Notice(
                      tone: Tone.info,
                      child: Text('Showing the oldest $inboxDetailCap. Open the console to see the rest.'),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
