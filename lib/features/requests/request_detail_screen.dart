// One request: what is asked for, where, by whom and why, the votes so
// far, the trail, and the decision when it's the user's turn.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_error.dart';
import '../../core/format.dart';
import '../../core/session/auth.dart';
import '../../core/session/me.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/widgets.dart';
import 'data.dart';
import 'decision.dart';
import 'models.dart';
import 'request_tile.dart';

class RequestDetailScreen extends ConsumerWidget {
  const RequestDetailScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    if (auth is! AuthSignedIn) return const SizedBox.shrink();
    final req = ref.watch(requestProvider(id));

    Future<void> refresh() async {
      ref.invalidate(requestEventsProvider(id));
      final _ = await ref.refresh(requestProvider(id).future);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Request')),
      body: req.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => e is ApiError && (e.status == 404 || e.status == 400)
            ? const EmptyState(
                title: 'Request not found',
                body: 'It doesn\'t exist, or it\'s outside the projects you can see.',
              )
            : ErrorView(e, onRetry: () => ref.invalidate(requestProvider(id)), what: 'this request'),
        data: (r) => RefreshIndicator(
          onRefresh: refresh,
          child: _Body(r: r, me: auth.me),
        ),
      ),
      bottomNavigationBar: req.whenOrNull(data: (r) => r.canAct(auth.me) ? _Decide(r) : null),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.r, required this.me});
  final AccessRequest r;
  final Me me;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final c = context.sb;
    final scope = scopeOf(me, r);
    final st = statusOf(r.status);
    final events = ref.watch(requestEventsProvider(r.id)).value;
    final workflow = r.workflowId == null ? null : ref.watch(workflowsProvider).value?[r.workflowId];
    final keys = r.shownKeys;

    String person(String userId, {String? fallback}) {
      if (userId == me.id) return 'You';
      final named = events
          ?.where((e) => e.actor == 'user:$userId' && e.actorDisplay.isNotEmpty)
          .map((e) => e.actorDisplay)
          .firstOrNull;
      return named ?? fallback ?? 'User ${userId.length > 8 ? userId.substring(0, 8) : userId}';
    }

    Widget fact(String label, Widget value) => Padding(
      padding: const EdgeInsets.fromLTRB(Sb.pad, 6, Sb.pad, 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 108, child: Text(label, style: t.bodySmall)),
          Expanded(
            child: DefaultTextStyle(style: t.bodyMedium!, child: value),
          ),
        ],
      ),
    );

    final votes = r.approvals ?? const <Approval>[];
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Sb.pad, 16, Sb.pad, 4),
          child: Row(
            children: [
              StatusWord(st.word, st.tone, hollow: st.hollow),
              const SizedBox(width: 10),
              Text('${typeLabel(r.type)} · ${ago(r.createdAt)}', style: t.bodySmall),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(Sb.pad, 6, Sb.pad, 0),
          child: Text(
            keys.isEmpty ? 'All keys' : keys.join(', '),
            style: t.titleLarge!.copyWith(fontFamily: Sb.mono, fontSize: 18),
          ),
        ),
        if (r.path.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(Sb.pad, 4, Sb.pad, 0),
            child: SelectableText(
              r.path,
              style: t.bodyMedium!.copyWith(fontFamily: Sb.mono, color: c.muted),
            ),
          ),
        if (r.status == 'rejected' && (r.rejectReason ?? '').isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(Sb.pad, 12, Sb.pad, 0),
            child: Notice(tone: Tone.bad, title: 'Rejected', child: Text(r.rejectReason!)),
          ),
        const SectionLabel('Details'),
        fact('Requested by', Text(r.requesterId == me.id ? 'You' : (r.requesterDisplay ?? person(r.requesterId)))),
        if (scope.project.isNotEmpty) fact('Project', Text(scope.project)),
        if (scope.environment.isNotEmpty)
          fact(
            'Environment',
            Align(
              alignment: Alignment.centerLeft,
              child: EnvTag(scope.environment, prod: scope.prod),
            ),
          ),
        if (r.isCrossTeam && (r.targetTeamName ?? '').isNotEmpty) fact('Supplied by', Text(r.targetTeamName!)),
        if ((r.providerType ?? '').isNotEmpty) fact('Provider', Text(providerLabel(r.providerType))),
        fact('Requested', Text(exactUtc(r.createdAt))),
        if (r.justification.isNotEmpty) ...[
          const SectionLabel('Why'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Sb.pad),
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              decoration: BoxDecoration(
                border: Border(left: BorderSide(color: c.border, width: 3)),
              ),
              child: Text(r.justification, style: t.bodyMedium),
            ),
          ),
        ],
        const SectionLabel('Votes'),
        if (!r.isCrossTeam && workflow != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(Sb.pad, 0, Sb.pad, 6),
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: '${r.approveVotes} of ${workflow.needed} approval${workflow.needed == 1 ? '' : 's'}'),
                  TextSpan(
                    text: ' · ${workflow.name}',
                    style: TextStyle(color: c.muted),
                  ),
                  if (r.canDecide(me) && r.approveVotes + 1 >= workflow.needed)
                    const TextSpan(text: '\nYour approval completes it, and the agent runs right away.'),
                ],
              ),
              style: t.bodyMedium,
            ),
          ),
        if (r.isCrossTeam)
          Padding(
            padding: const EdgeInsets.fromLTRB(Sb.pad, 0, Sb.pad, 6),
            child: Text(
              r.requiresSecurityApproval ? 'Needs a source vote, then a security vote.' : 'Needs a source vote.',
              style: t.bodyMedium,
            ),
          ),
        if (votes.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Sb.pad),
            child: Text('No votes yet.', style: t.bodySmall),
          ),
        for (final v in votes)
          Padding(
            padding: const EdgeInsets.fromLTRB(Sb.pad, 6, Sb.pad, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                StatusWord(
                  '${v.decision == 'approve' ? 'Approved' : 'Rejected'} by ${person(v.approverId)}',
                  v.decision == 'approve' ? Tone.ok : Tone.bad,
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 15, top: 2),
                  child: Text(
                    (v.comment ?? '').isEmpty ? ago(v.createdAt) : '“${v.comment}” · ${ago(v.createdAt)}',
                    style: t.bodySmall,
                  ),
                ),
              ],
            ),
          ),
        if (events != null && events.isNotEmpty) ...[const SectionLabel('Trail'), for (final e in events) _EventRow(e)],
      ],
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow(this.e);
  final AuditEvent e;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final system = e.actor.startsWith('agent:') || e.actor.startsWith('system:');
    return Padding(
      padding: const EdgeInsets.fromLTRB(Sb.pad, 4, Sb.pad, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: eventWords(e),
                    style: system ? null : const TextStyle(fontWeight: FontWeight.w500),
                  ),
                  if (e.actorDisplay.isNotEmpty) TextSpan(text: ' · ${e.actorDisplay}'),
                ],
              ),
              style: system ? t.bodySmall : t.bodyMedium,
            ),
          ),
          const SizedBox(width: 8),
          Text(exactUtc(e.occurredAt).split(', ').last, style: t.bodySmall),
        ],
      ),
    );
  }
}

/// The trail in words, for the actions the request page knows.
String eventWords(AuditEvent e) => switch (e.action) {
  'request.submit' || 'request.cross_team.submit' => 'Requested',
  'request.approve' => e.status == 'success' ? 'Approved' : 'Approval refused',
  'request.reject' => 'Rejected',
  'request.cross_team.verify.approve' => 'Verified (${e.metadata['voted_as'] ?? 'vote'})',
  'request.cross_team.verify.reject' => 'Rejected in verification',
  'request.cancel' => 'Cancelled',
  'request.expire' => 'Expired',
  'request.cross_team.fill' => 'Values supplied',
  'request.cross_team.refuse' => 'Supplying team refused',
  'job.enqueue' => 'Sent to the agent',
  'job.claim' => 'Agent picked it up',
  'job.complete' => e.metadata['job_status'] == 'succeeded' ? 'Agent finished' : 'Agent failed',
  'request.transition' => 'Now ${(e.metadata['target'] ?? '').toString().replaceAll('_', ' ')}',
  'wrap.create' => 'Value sealed for the requester',
  'wrap.retrieve' => e.metadata['error_kind'] == null ? 'Value revealed' : 'Reveal refused',
  'reveal.session.opened' => 'Reveal opened',
  'reveal.session.expired' => 'Reveal closed',
  _ => e.action,
};

class _Decide extends StatelessWidget {
  const _Decide(this.r);
  final AccessRequest r;

  @override
  Widget build(BuildContext context) {
    final c = context.sb;
    Future<void> decide(bool approve) async {
      final done = await showDecision(context, r, approve: approve);
      if (done && context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(approve ? 'Vote recorded: approved.' : 'Vote recorded: rejected.')));
      }
    }

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(Sb.pad, 10, Sb.pad, 10),
        decoration: BoxDecoration(
          color: c.surface,
          border: Border(top: BorderSide(color: c.border)),
        ),
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton(onPressed: () => decide(false), child: const Text('Reject…')),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(onPressed: () => decide(true), child: Text(r.isCrossTeam ? 'Verify…' : 'Approve…')),
            ),
          ],
        ),
      ),
    );
  }
}
