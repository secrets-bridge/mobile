// Access requests as the api returns them (RequestBody in the api's
// internal/handlers/requests.go). Optional fields are absent rather
// than null on the wire. List rows carry no approvals and no display
// names; GET /requests/:id adds both.

import '../../core/session/me.dart';
import '../../core/widgets/widgets.dart';

DateTime? _time(Object? v) => v is String && v.isNotEmpty ? DateTime.tryParse(v)?.toUtc() : null;
List<String> _strings(Object? v) => v is List ? v.map((e) => '$e').toList() : const [];

class AccessRequest {
  const AccessRequest({
    required this.id,
    required this.requesterId,
    required this.type,
    required this.status,
    required this.justification,
    required this.createdAt,
    this.updatedAt,
    this.workflowId,
    this.providerType,
    this.secretRef,
    this.keys = const [],
    this.projectId,
    this.environment,
    this.jobId,
    this.rejectReason,
    this.approvals,
    this.requesterDisplay,
    this.destinationSecretRef,
    this.destinationKeys = const [],
    this.targetTeamName,
    this.filledBy,
    this.requiresSecurityApproval = false,
  });

  final String id;
  final String requesterId;

  /// read, patch or cross_team (legacy rows may say update or rotate).
  final String type;
  final String status;
  final String justification;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final String? workflowId;
  final String? providerType;
  final String? secretRef;

  /// The keys asked for. Empty means every key of the secret.
  final List<String> keys;
  final String? projectId;

  /// Environment name from target_scope; may be empty.
  final String? environment;
  final String? jobId;
  final String? rejectReason;

  /// Votes, oldest first. Null on list rows (the list doesn't carry them).
  final List<Approval>? approvals;

  /// Display name or email of the requester; GET by id only.
  final String? requesterDisplay;

  // cross_team only.
  final String? destinationSecretRef;
  final List<String> destinationKeys;
  final String? targetTeamName;
  final String? filledBy;
  final bool requiresSecurityApproval;

  bool get isCrossTeam => type == 'cross_team';

  /// Path of the secret this request is about.
  String get path => (isCrossTeam ? destinationSecretRef : secretRef) ?? '';

  List<String> get shownKeys => isCrossTeam ? destinationKeys : keys;

  bool get isOpen => const {'pending', 'pending_values', 'pending_verification', 'approved'}.contains(status);

  int get approveVotes => (approvals ?? const []).where((a) => a.decision == 'approve').length;

  bool votedBy(String userId) => (approvals ?? const []).any((a) => a.approverId == userId);

  /// Whether [me] can cast an approve or reject vote now. Mirrors the
  /// console: a pending read or patch request, not the caller's own,
  /// caller holds secret.approve, and hasn't voted. The api still has
  /// the last word (global grant, project scope, self-approval policy).
  bool canDecide(Me me) =>
      !isCrossTeam && status == 'pending' && requesterId != me.id && me.can('secret.approve') && !votedBy(me.id);

  /// [detail] is true for GET /requests/:id, where a missing
  /// `approvals` means no votes yet rather than "not sent".
  /// The cross-team verification lane that votes next: source first,
  /// then security when the request needs it. Null when no lane is open.
  String? get nextLane {
    if (!isCrossTeam || status != 'pending_verification') return null;
    final votes = approveVotes;
    if (votes == 0) return 'source';
    if (votes == 1 && requiresSecurityApproval) return 'security';
    return null;
  }

  /// Whether [me] can cast the next cross-team verification vote, as
  /// the console decides it: not the requester or the person who filled
  /// the values, hasn't voted, and holds the lane's permission.
  bool canVerify(Me me) {
    final lane = nextLane;
    if (lane == null || requesterId == me.id || filledBy == me.id || votedBy(me.id)) return false;
    return me.can(lane == 'security' ? 'secret.security.approve' : 'secret.approve');
  }

  bool canAct(Me me) => canDecide(me) || canVerify(me);

  factory AccessRequest.fromJson(Map<String, dynamic> j, {bool detail = false}) {
    final scope = j['target_scope'] is Map ? j['target_scope'] as Map : const {};
    return AccessRequest(
      id: j['id'] as String,
      requesterId: (j['requester_id'] as String?) ?? '',
      type: (j['type'] as String?) ?? 'read',
      status: (j['status'] as String?) ?? 'pending',
      justification: (j['justification'] as String?) ?? '',
      createdAt: _time(j['created_at']) ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      updatedAt: _time(j['updated_at']),
      workflowId: j['workflow_id'] as String?,
      providerType: j['target_provider_type'] as String?,
      secretRef: j['target_secret_ref'] as String?,
      keys: _strings(j['target_keys']),
      projectId: (scope['project_id'] as String?) ?? j['target_project_id'] as String?,
      environment: scope['environment'] as String?,
      jobId: j['job_id'] as String?,
      rejectReason: j['reject_reason'] as String?,
      approvals: j['approvals'] is List
          ? [for (final a in j['approvals'] as List) Approval.fromJson(a as Map<String, dynamic>)]
          : (detail ? const [] : null),
      requesterDisplay: j['requester_display'] as String?,
      destinationSecretRef: j['destination_secret_ref'] as String?,
      destinationKeys: _strings(j['destination_keys']),
      targetTeamName: j['target_team_name'] as String?,
      filledBy: j['filled_by_user_id'] as String?,
      requiresSecurityApproval: (j['snap_requires_security_approval'] as bool?) ?? false,
    );
  }
}

class Approval {
  const Approval({
    required this.id,
    required this.approverId,
    required this.decision,
    this.comment,
    required this.createdAt,
  });
  final String id;
  final String approverId;

  /// approve or reject. A reject vote's comment is its reason.
  final String decision;
  final String? comment;
  final DateTime createdAt;

  factory Approval.fromJson(Map<String, dynamic> j) => Approval(
    id: j['id'] as String,
    approverId: (j['approver_id'] as String?) ?? '',
    decision: (j['decision'] as String?) ?? 'approve',
    comment: j['comment'] as String?,
    createdAt: _time(j['created_at']) ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
  );
}

/// The parts of a workflow the request page needs.
class Workflow {
  const Workflow({required this.id, required this.name, required this.minApprovers, required this.allowSelfApproval});
  final String id;
  final String name;
  final int minApprovers;
  final bool allowSelfApproval;

  /// Approvals needed: the api treats 0 as 1.
  int get needed => minApprovers < 1 ? 1 : minApprovers;

  factory Workflow.fromJson(Map<String, dynamic> j) => Workflow(
    id: j['id'] as String,
    name: (j['name'] as String?) ?? '',
    minApprovers: (j['min_approvers'] as num?)?.toInt() ?? 1,
    allowSelfApproval: (j['allow_self_approval'] as bool?) ?? false,
  );
}

/// The status as the console writes it: the exact api status in
/// sentence case, with a tone for its glyph.
({String word, Tone tone, bool hollow}) statusOf(String status) {
  final word = status.isEmpty ? '' : status[0].toUpperCase() + status.substring(1).replaceAll('_', ' ');
  return switch (status) {
    'pending' || 'pending_values' || 'pending_verification' => (word: word, tone: Tone.warn, hollow: true),
    'approved' || 'executed' => (word: word, tone: Tone.ok, hollow: false),
    'rejected' || 'refused' || 'failed' => (word: word, tone: Tone.bad, hollow: false),
    _ => (word: word, tone: Tone.neutral, hollow: true),
  };
}

/// What kind of request, in words.
String typeLabel(String type) => switch (type) {
  'read' => 'Read',
  'patch' => 'Update',
  'cross_team' => 'Cross-team',
  _ => type,
};

/// Provider types in words, as the console names them.
String providerLabel(String? type) => switch (type) {
  'vault' => 'HashiCorp Vault',
  'aws-sm' => 'AWS Secrets Manager',
  'gcp-sm' => 'GCP Secret Manager',
  'azure-kv' => 'Azure Key Vault',
  null || '' => '',
  _ => type,
};

/// What an open request is waiting on, for the requester. Empty once
/// it's closed.
String waitingOn(AccessRequest r) => switch (r.status) {
  'pending' => 'Waiting for approval',
  'pending_values' => 'Waiting for ${r.targetTeamName ?? 'the supplying team'} to supply values',
  'pending_verification' => 'Waiting for verification',
  'approved' => 'Waiting for the agent',
  _ => '',
};
