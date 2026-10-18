// Reads for the approve list, the user's requests and the request page,
// and sending a read request.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/api/api_error.dart';
import '../../core/session/auth.dart';
import '../../core/session/me.dart';
import 'models.dart';

Me _me(Ref ref) {
  final a = ref.watch(authProvider);
  if (a is! AuthSignedIn) throw StateError('Not signed in');
  return a.me;
}

List<AccessRequest> _list(Object? data) => [
  for (final r in (data as List?) ?? const []) AccessRequest.fromJson(r as Map<String, dynamic>),
];

final requestProvider = FutureProvider.autoDispose.family<AccessRequest, String>((ref, id) async {
  final api = ref.watch(apiProvider);
  return AccessRequest.fromJson(await api.get('/api/v1/requests/$id') as Map<String, dynamic>, detail: true);
});

/// Workflows by id, for "approvals needed".
final workflowsProvider = FutureProvider.autoDispose<Map<String, Workflow>>((ref) async {
  final api = ref.watch(apiProvider);
  final rows = await api.get('/api/v1/workflows') as List;
  return {
    for (final w in rows)
      if (w is Map<String, dynamic>) w['id'] as String: Workflow.fromJson(w),
  };
});

class Inbox {
  const Inbox({required this.approver, required this.items, required this.truncated});

  /// False when the user holds neither approve permission.
  final bool approver;

  /// Requests waiting on the user's vote, oldest first.
  final List<AccessRequest> items;

  /// More candidates existed than were checked; the console shows the rest.
  final bool truncated;
}

/// How many candidates get a detail fetch, as in the console.
const inboxDetailCap = 25;

/// Requests the user can vote on now. The list endpoint carries no
/// votes, so each candidate is fetched by id (up to [inboxDetailCap])
/// before the same checks run again on the full record.
final inboxProvider = FutureProvider.autoDispose<Inbox>((ref) async {
  final me = _me(ref);
  final api = ref.watch(apiProvider);
  if (!me.can('secret.approve') && !me.can('secret.security.approve')) {
    return const Inbox(approver: false, items: [], truncated: false);
  }

  final pending = me.can('secret.approve')
      ? _list(await api.get('/api/v1/requests', query: {'status': 'pending'}))
      : <AccessRequest>[];
  final verifying = _list(await api.get('/api/v1/requests', query: {'status': 'pending_verification'}));

  final candidates = [
    ...pending.where((r) => !r.isCrossTeam && r.requesterId != me.id),
    ...verifying.where((r) => r.isCrossTeam && r.requesterId != me.id && r.filledBy != me.id),
  ]..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  final checked = candidates.take(inboxDetailCap).toList();
  final details = await Future.wait(
    checked.map((r) async {
      try {
        return AccessRequest.fromJson(await api.get('/api/v1/requests/${r.id}') as Map<String, dynamic>, detail: true);
      } on ApiError catch (e) {
        // Gone or out of scope since the list call: drop it.
        if (e.status == 404 || e.status == 403) return null;
        rethrow;
      }
    }),
  );

  return Inbox(
    approver: true,
    items: [
      for (final r in details)
        if (r != null && r.canAct(me)) r,
    ],
    truncated: candidates.length > checked.length,
  );
});

/// The user's own requests, newest first (the api caps the list at 100).
final myRequestsProvider = FutureProvider.autoDispose<List<AccessRequest>>((ref) async {
  final me = _me(ref);
  final api = ref.watch(apiProvider);
  return _list(await api.get('/api/v1/requests', query: {'requester_id': me.id}));
});

class AuditEvent {
  const AuditEvent({
    required this.id,
    required this.actor,
    required this.actorDisplay,
    required this.action,
    required this.status,
    required this.metadata,
    required this.occurredAt,
  });
  final String id;
  final String actor;
  final String actorDisplay;
  final String action;

  /// success, failure or denied.
  final String status;
  final Map<String, dynamic> metadata;
  final DateTime occurredAt;

  factory AuditEvent.fromJson(Map<String, dynamic> j) => AuditEvent(
    id: j['id'] as String,
    actor: (j['actor'] as String?) ?? '',
    actorDisplay: (j['actor_display'] as String?) ?? (j['actor'] as String?) ?? '',
    action: (j['action'] as String?) ?? '',
    status: (j['status'] as String?) ?? 'success',
    metadata: j['metadata'] is Map<String, dynamic> ? j['metadata'] as Map<String, dynamic> : const {},
    occurredAt:
        DateTime.tryParse('${j['occurred_at']}')?.toUtc() ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
  );
}

/// The request's audit trail, oldest first, or null without audit.read
/// (the page then builds a shorter timeline from the request itself).
final requestEventsProvider = FutureProvider.autoDispose.family<List<AuditEvent>?, String>((ref, id) async {
  final me = _me(ref);
  if (!me.can('audit.read')) return null;
  final api = ref.watch(apiProvider);
  final rows = await api.get('/api/v1/audit-events', query: {'correlation_id': id, 'limit': '200'}) as List;
  return [for (final e in rows) AuditEvent.fromJson(e as Map<String, dynamic>)]
    ..sort((a, b) => a.occurredAt.compareTo(b.occurredAt));
});

/// A secret the user may ask for in one environment, from
/// GET /projects/:id/environments/:env_id/secrets (one row per allowed
/// key; an empty key name means the binding allows every key).
class SecretOption {
  const SecretOption({required this.ref, required this.provider, required this.keys, required this.allKeys});
  final String ref;
  final String provider;

  /// Allowed key names; empty when [allKeys].
  final List<String> keys;
  final bool allKeys;
}

/// Readable secrets for a project and environment id, grouped by ref.
final envSecretsProvider = FutureProvider.autoDispose.family<List<SecretOption>, (String, String)>((ref, scope) async {
  final api = ref.watch(apiProvider);
  return readableSecrets(await api.get('/api/v1/projects/${scope.$1}/environments/${scope.$2}/secrets'));
});

/// Groups the per-key rows by ref and keeps the secrets a read is
/// allowed on. Rows for one ref are merged, as the console's
/// groupBoundSecrets does, so a read allowed on any row counts.
List<SecretOption> readableSecrets(Object? rows) {
  final keys = <String, Set<String>>{};
  final all = <String>{};
  final provider = <String, String>{};
  final readable = <String>{};
  for (final r in ((rows as List?) ?? const []).whereType<Map<String, dynamic>>()) {
    final secretRef = (r['secret_ref'] as String?) ?? '';
    if (secretRef.isEmpty) continue;
    provider[secretRef] ??= (r['provider_type'] as String?) ?? '';
    if (((r['allowed_ops'] as List?) ?? const []).contains('read')) readable.add(secretRef);
    final k = (r['key_name'] as String?) ?? '';
    k.isEmpty ? all.add(secretRef) : (keys[secretRef] ??= {}).add(k);
  }
  return [
    for (final s in readable.toList()..sort())
      SecretOption(
        ref: s,
        provider: provider[s]!,
        keys: all.contains(s) ? const [] : (keys[s]!.toList()..sort()),
        allKeys: all.contains(s),
      ),
  ];
}

/// POST /requests/read. [keys] null asks for every key. Returns the
/// new request. Read requests carry no values; updates, which do, are
/// made in the console.
Future<AccessRequest> submitReadRequest(
  ApiClient api, {
  required String projectId,
  required String environment,
  required SecretOption secret,
  required List<String>? keys,
  required String justification,
}) async {
  final body = await api.post('/api/v1/requests/read', {
    'project_id': projectId,
    'environment': environment,
    'target_provider_type': secret.provider,
    'target_secret_ref': secret.ref,
    'target_keys': ?keys,
    'justification': justification,
  });
  return AccessRequest.fromJson(body as Map<String, dynamic>);
}
