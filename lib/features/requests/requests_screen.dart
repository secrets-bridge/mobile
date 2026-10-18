// The user's own requests: open ones first, closed ones on a tab.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/widgets/widgets.dart';
import 'data.dart';
import 'request_tile.dart';

class RequestsScreen extends ConsumerStatefulWidget {
  const RequestsScreen({super.key});

  @override
  ConsumerState<RequestsScreen> createState() => _RequestsScreenState();
}

class _RequestsScreenState extends ConsumerState<RequestsScreen> {
  bool _open = true;

  @override
  Widget build(BuildContext context) {
    final mine = ref.watch(myRequestsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('My requests'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(52),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: true, label: Text('Open')),
                  ButtonSegment(value: false, label: Text('Closed')),
                ],
                selected: {_open},
                onSelectionChanged: (s) => setState(() => _open = s.first),
              ),
            ),
          ),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(myRequestsProvider.future),
        child: mine.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ErrorView(e, onRetry: () => ref.invalidate(myRequestsProvider), what: 'your requests'),
          data: (all) {
            final rows = all.where((r) => r.isOpen == _open).toList();
            if (rows.isEmpty) {
              return EmptyState(
                title: _open ? 'No open requests' : 'No closed requests',
                body: _open
                    ? 'Ask for access in the console. Its progress shows up here.'
                    : 'Requests you made that finished, were rejected or expired show up here.',
              );
            }
            return ListView(children: [for (final r in rows) RequestTile(r, showNext: true)]);
          },
        ),
      ),
    );
  }
}
