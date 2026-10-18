// What waits on the user's vote, oldest first.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/tokens.dart';
import '../../core/widgets/widgets.dart';
import '../requests/data.dart';
import '../requests/request_tile.dart';

class InboxScreen extends ConsumerWidget {
  const InboxScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inbox = ref.watch(inboxProvider);
    final t = Theme.of(context).textTheme;

    Future<void> refresh() => ref.refresh(inboxProvider.future);

    return Scaffold(
      appBar: AppBar(title: const Text('Inbox')),
      body: RefreshIndicator(
        onRefresh: refresh,
        child: inbox.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ErrorView(e, onRetry: () => ref.invalidate(inboxProvider), what: 'your inbox'),
          data: (box) {
            if (!box.approver) {
              return const EmptyState(
                title: 'Approvals show up here',
                body: 'You don\'t hold an approve permission. Your own requests are under Requests.',
              );
            }
            if (box.items.isEmpty) {
              return const EmptyState(
                title: 'Nothing waits on you',
                body: 'Requests that need your vote show up here. Pull down to check again.',
              );
            }
            return ListView(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(Sb.pad, 16, Sb.pad, 8),
                  child: Text(
                    box.items.length == 1
                        ? '1 request waits on your vote'
                        : '${box.items.length} requests wait on your vote',
                    style: t.titleSmall,
                  ),
                ),
                for (final r in box.items)
                  RequestTile(
                    r,
                    waiting: true,
                    trailing: Text(
                      r.isCrossTeam ? 'Verify' : 'Decide',
                      style: t.labelMedium!.copyWith(color: context.sb.accent),
                    ),
                  ),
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
