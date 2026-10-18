// One request: who wants what and where, why, the approvals so far,
// and the decision when it's the user's turn. The path, provider and
// trail sit under "More details".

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
    final mine = r.requesterId == me.id;

    String person(String userId) {
      if (userId == me.id) return 'you';
      final named = events
          ?.where((e) => e.actor == 'user:$userId' && e.actorDisplay.isNotEmpty)
          .map((e) => e.actorDisplay)
          .firstOrNull;
      return named ?? 'User ${userId.length > 8 ? userId.substring(0, 8) : userId}';
    }

    Widget fact(String label, Widget value) => Padding(
      padding: const EdgeInsets.fromLTRB(Sb.pad, 5, Sb.pad, 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 92, child: Text(label, style: t.bodySmall)),
          Expanded(
            child: DefaultTextStyle(style: t.bodyMedium!, child: value),
          ),
        ],
      ),
    );

    final votes = r.approvals ?? const <Approval>[];
    final completes = workflow != null && r.canDecide(me) && r.approveVotes + 1 >= workflow.needed;
    final keyStyle = TextStyle(fontFamily: Sb.mono, fontSize: t.titleMedium!.fontSize! - 1);

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        // Who wants what, where: one sentence.
        Padding(
          padding: const EdgeInsets.fromLTRB(Sb.pad, 18, Sb.pad, 0),
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: mine ? 'You' : (r.requesterDisplay ?? 'Someone')),
                TextSpan(text: mine || !r.isOpen ? ' asked to ' : ' wants to '),
                TextSpan(text: verbOf(r.type)),
                const TextSpan(text: ' '),
                if (keys.length == 1)
                  TextSpan(text: keys.first, style: keyStyle)
                else
                  TextSpan(text: keys.isEmpty ? 'all keys' : '${keys.length} keys'),
                if (scope.project.isNotEmpty) TextSpan(text: ' in ${scope.project}'),
              ],
            ),
            style: t.titleMedium!.copyWith(height: 1.35),
          ),
        ),
        if (keys.length > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(Sb.pad, 8, Sb.pad, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [for (final k in keys) Text(k, style: t.bodyMedium!.merge(keyStyle))],
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(Sb.pad, 10, Sb.pad, 0),
          child: Row(
            children: [
              if (scope.environment.isNotEmpty) ...[
                EnvTag(scope.environment, prod: scope.prod),
                const SizedBox(width: 10),
              ],
              StatusWord(st.word, st.tone, hollow: st.hollow),
              const SizedBox(width: 10),
              Text(ago(r.createdAt), style: t.bodySmall),
            ],
          ),
        ),
        if (r.status == 'rejected' && (r.rejectReason ?? '').isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(Sb.pad, 14, Sb.pad, 0),
            child: Notice(tone: Tone.bad, title: 'Rejected', child: Text(r.rejectReason!)),
          ),
        if (mine && r.status == 'executed' && r.type == 'read')
          const Padding(
            padding: EdgeInsets.fromLTRB(Sb.pad, 14, Sb.pad, 0),
            child: Notice(tone: Tone.ok, child: Text('Ready. Open it in the console to see the values.')),
          ),
        if (r.justification.isNotEmpty) ...[
          const SectionLabel('Why'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Sb.pad),
            child: Text(r.justification, style: t.bodyMedium),
          ),
        ],
        const SectionLabel('Approvals'),
        Padding(
          padding: const EdgeInsets.fromLTRB(Sb.pad, 0, Sb.pad, 4),
          child: Text(
            r.isCrossTeam
                ? (r.requiresSecurityApproval ? 'Needs a source vote, then a security vote.' : 'Needs a source vote.')
                : workflow == null
                ? (votes.isEmpty ? 'No votes yet.' : '')
                : '${r.approveVotes} of ${workflow.needed}${completes ? ' · yours completes it' : ''}',
            style: t.bodyMedium,
          ),
        ),
        for (final v in votes)
          Padding(
            padding: const EdgeInsets.fromLTRB(Sb.pad, 6, Sb.pad, 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                StatusWord(
                  '${v.decision == 'approve' ? 'Approved' : 'Rejected'} by ${person(v.approverId)} · ${ago(v.createdAt)}',
                  v.decision == 'approve' ? Tone.ok : Tone.bad,
                ),
                if ((v.comment ?? '').isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(left: 15, top: 2),
                    child: Text(v.comment!, style: t.bodySmall),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(horizontal: Sb.pad),
            childrenPadding: const EdgeInsets.only(bottom: 8),
            shape: Border(top: BorderSide(color: c.rule)),
            collapsedShape: Border(top: BorderSide(color: c.rule)),
            title: Text('More details', style: t.bodyMedium),
            children: [
              if (r.path.isNotEmpty)
                fact(
                  'Secret',
                  SelectableText(r.path, style: t.bodyMedium!.copyWith(fontFamily: Sb.mono, fontSize: 14)),
                ),
              if (r.isCrossTeam && (r.targetTeamName ?? '').isNotEmpty) fact('Supplied by', Text(r.targetTeamName!)),
              if ((r.providerType ?? '').isNotEmpty) fact('Provider', Text(providerLabel(r.providerType))),
              fact('Requested', Text(exactUtc(r.createdAt))),
              if (workflow != null) fact('Workflow', Text(workflow.name)),
              if (events != null && events.isNotEmpty) ...[
                const SizedBox(height: 8),
                for (final e in events) _EventRow(e),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// The request type as a verb in a sentence.
String verbOf(String type) => switch (type) {
  'read' => 'read',
  'patch' => 'update',
  'cross_team' => 'get values for',
  _ => type,
};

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
              child: OutlinedButton(onPressed: () => decide(false), child: const Text('Reject')),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(onPressed: () => decide(true), child: Text(r.isCrossTeam ? 'Verify' : 'Approve')),
            ),
          ],
        ),
      ),
    );
  }
}
