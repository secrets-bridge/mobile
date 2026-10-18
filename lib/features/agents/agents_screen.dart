// Agents: is each one alive, and revoke one that looks wrong.
// GET /admin/agents needs a global agent.list; revoke needs agent.revoke.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_error.dart';
import '../../core/format.dart';
import '../../core/session/auth.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/widgets.dart';

class Agent {
  const Agent({
    required this.id,
    required this.name,
    required this.status,
    this.connection,
    this.providerType,
    this.cluster,
    this.version,
    this.lastSeen,
    this.revokedAt,
    this.capabilities = const [],
    required this.createdAt,
  });

  final String id;
  final String name;

  /// enrolled, active, stale, error, disabled or revoked.
  final String status;
  final String? connection;
  final String? providerType;
  final String? cluster;
  final String? version;
  final DateTime? lastSeen;
  final DateTime? revokedAt;
  final List<String> capabilities;
  final DateTime createdAt;

  static DateTime? _t(Object? v) => v is String ? DateTime.tryParse(v)?.toUtc() : null;

  factory Agent.fromJson(Map<String, dynamic> j) => Agent(
    id: j['id'] as String,
    name: (j['name'] as String?) ?? '',
    status: (j['status'] as String?) ?? '',
    connection: j['provider_connection_name'] as String?,
    providerType: j['provider_type'] as String?,
    cluster: j['cluster_name'] as String?,
    version: j['agent_version'] as String?,
    lastSeen: _t(j['last_seen_at']),
    revokedAt: _t(j['revoked_at']),
    capabilities: [for (final c in (j['capabilities'] as List?) ?? const []) '$c'],
    createdAt: _t(j['created_at']) ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
  );

  ({String word, Tone tone, bool hollow}) get statusWord => switch (status) {
    'active' => (word: 'Active', tone: Tone.ok, hollow: false),
    'enrolled' => (word: 'Enrolled', tone: Tone.warn, hollow: true),
    'stale' => (word: 'Stale', tone: Tone.warn, hollow: false),
    'error' => (word: 'Error', tone: Tone.bad, hollow: false),
    'revoked' => (word: 'Revoked', tone: Tone.neutral, hollow: true),
    'disabled' => (word: 'Disabled', tone: Tone.neutral, hollow: true),
    _ => (word: status, tone: Tone.neutral, hollow: true),
  };
}

final agentsProvider = FutureProvider.autoDispose<List<Agent>>((ref) async {
  final api = ref.watch(apiProvider);
  final body = await api.get('/api/v1/admin/agents') as Map<String, dynamic>;
  final items = [for (final a in (body['items'] as List?) ?? const []) Agent.fromJson(a as Map<String, dynamic>)];
  // Problems first, then by name.
  int rank(Agent a) => switch (a.status) {
    'error' => 0,
    'stale' => 1,
    'enrolled' => 2,
    'active' => 3,
    _ => 4,
  };
  return items..sort((a, b) {
    final r = rank(a).compareTo(rank(b));
    return r != 0 ? r : a.name.compareTo(b.name);
  });
});

class AgentsScreen extends ConsumerWidget {
  const AgentsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    if (auth is! AuthSignedIn) return const SizedBox.shrink();

    return Scaffold(
      appBar: AppBar(title: const Text('Agents')),
      body: !auth.me.can('agent.list')
          ? const EmptyState(
              title: 'Agents show up here',
              body: 'Seeing agents needs the agent.list permission. Ask an admin if you look after agents.',
            )
          : RefreshIndicator(
              onRefresh: () => ref.refresh(agentsProvider.future),
              child: ref
                  .watch(agentsProvider)
                  .when(
                    loading: () => const Center(child: CircularProgressIndicator()),
                    error: (e, _) => ErrorView(e, onRetry: () => ref.invalidate(agentsProvider), what: 'agents'),
                    data: (agents) => agents.isEmpty
                        ? const EmptyState(
                            title: 'No agents yet',
                            body: 'Enroll one from a provider connection in the console.',
                          )
                        : ListView(children: [for (final a in agents) _AgentRow(a)]),
                  ),
            ),
    );
  }
}

class _AgentRow extends StatelessWidget {
  const _AgentRow(this.a);
  final Agent a;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.sb;
    final st = a.statusWord;
    return InkWell(
      onTap: () => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => _AgentSheet(a),
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(Sb.pad, 12, Sb.pad, 12),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: c.rule)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(a.name, style: t.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
                StatusWord(st.word, st.tone, hollow: st.hollow),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              [
                if ((a.connection ?? '').isNotEmpty) a.connection!,
                if ((a.cluster ?? '').isNotEmpty) a.cluster!,
                a.lastSeen == null ? 'never seen' : 'seen ${ago(a.lastSeen!)}',
              ].join(' · '),
              style: t.bodySmall,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _AgentSheet extends ConsumerStatefulWidget {
  const _AgentSheet(this.a);
  final Agent a;

  @override
  ConsumerState<_AgentSheet> createState() => _AgentSheetState();
}

class _AgentSheetState extends ConsumerState<_AgentSheet> {
  final _reason = TextEditingController();
  bool _confirming = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _revoke() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final reason = _reason.text.trim();
      await ref.read(apiProvider).post('/api/v1/admin/agents/${widget.a.id}/revoke', {
        if (reason.isNotEmpty) 'reason': reason,
      });
      ref.invalidate(agentsProvider);
      if (mounted) {
        final messenger = ScaffoldMessenger.of(context);
        Navigator.of(context).pop();
        messenger.showSnackBar(SnackBar(content: Text('Revoked ${widget.a.name}.')));
      }
    } on ApiError catch (e) {
      setState(() => _error = e.status == 403 ? 'Revoking needs the agent.revoke permission.' : e.display);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.a;
    final t = Theme.of(context).textTheme;
    final c = context.sb;
    final st = a.statusWord;
    final auth = ref.watch(authProvider);
    final canRevoke = auth is AuthSignedIn && auth.me.can('agent.revoke') && a.status != 'revoked';

    Widget row(String k, String v, {bool mono = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 108, child: Text(k, style: t.bodySmall)),
          Expanded(
            child: Text(v, style: mono ? t.bodyMedium!.copyWith(fontFamily: Sb.mono, fontSize: 14) : t.bodyMedium),
          ),
        ],
      ),
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(a.name, style: t.titleLarge)),
              StatusWord(st.word, st.tone, hollow: st.hollow),
            ],
          ),
          const SizedBox(height: 12),
          if ((a.connection ?? '').isNotEmpty) row('Connection', a.connection!),
          if ((a.providerType ?? '').isNotEmpty) row('Provider', a.providerType!),
          if ((a.cluster ?? '').isNotEmpty) row('Cluster', a.cluster!, mono: true),
          if ((a.version ?? '').isNotEmpty) row('Version', a.version!, mono: true),
          if (a.capabilities.isNotEmpty) row('Can run', a.capabilities.join(', ')),
          row('Last heartbeat', a.lastSeen == null ? 'Never' : '${ago(a.lastSeen!)} · ${exactUtc(a.lastSeen!)}'),
          if (a.revokedAt != null) row('Revoked', exactUtc(a.revokedAt!)),
          if (canRevoke) ...[
            const SizedBox(height: 16),
            if (!_confirming)
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: c.bad,
                  side: BorderSide(color: c.badLine),
                ),
                onPressed: () => setState(() => _confirming = true),
                child: const Text('Revoke this agent…'),
              )
            else ...[
              Notice(
                tone: Tone.warn,
                child: const Text(
                  'Its heartbeats and jobs are refused from now on. Enroll a new agent to replace it. This can\'t be undone.',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _reason,
                enabled: !_busy,
                decoration: const InputDecoration(labelText: 'Reason (optional, goes to the audit log)'),
              ),
              if (_error != null) ...[const SizedBox(height: 8), Notice(tone: Tone.bad, child: Text(_error!))],
              const SizedBox(height: 12),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: c.bad, foregroundColor: c.surface),
                onPressed: _busy ? null : _revoke,
                child: Text(_busy ? 'Revoking…' : 'Revoke ${a.name}'),
              ),
              TextButton(
                onPressed: _busy ? null : () => setState(() => _confirming = false),
                child: const Text('Keep it'),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
