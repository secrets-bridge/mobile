// GET /api/v1/users/me: identity, the permissions across every role
// grant, direct team memberships and the projects the user works in.
// Mirrors MeResponse in the console's src/api/types.ts.

class Me {
  const Me({
    required this.id,
    required this.email,
    required this.displayName,
    required this.permissions,
    required this.teams,
    required this.projects,
    required this.mfaEnrolled,
  });

  final String id;
  final String email;
  final String displayName;
  final Set<String> permissions;
  final List<MeTeam> teams;
  final List<MeProject> projects;

  /// At least one TOTP or WebAuthn factor. Without one, actions that
  /// need a fresh second factor answer 412 mfa_enrollment_required.
  final bool mfaEnrolled;

  bool can(String permission) => permissions.contains(permission);

  /// Holds either approve permission, so the Approve tab applies.
  bool get approves => can('secret.approve') || can('secret.security.approve');

  /// The name to show: display name, else the email.
  String get name => displayName.isNotEmpty ? displayName : email;

  factory Me.fromJson(Map<String, dynamic> j) => Me(
    id: j['id'] as String,
    email: (j['email'] as String?) ?? '',
    displayName: (j['display_name'] as String?) ?? '',
    permissions: {...((j['permissions'] as List?) ?? const []).cast<String>()},
    teams: [for (final t in (j['teams'] as List?) ?? const []) MeTeam.fromJson(t as Map<String, dynamic>)],
    projects: [for (final p in (j['projects'] as List?) ?? const []) MeProject.fromJson(p as Map<String, dynamic>)],
    mfaEnrolled: (j['mfa_enrolled'] as bool?) ?? false,
  );
}

class MeTeam {
  const MeTeam({required this.id, required this.name, this.parentTeamId});
  final String id;
  final String name;
  final String? parentTeamId;

  factory MeTeam.fromJson(Map<String, dynamic> j) =>
      MeTeam(id: j['id'] as String, name: j['name'] as String, parentTeamId: j['parent_team_id'] as String?);
}

class MeProject {
  const MeProject({required this.id, required this.name, this.status = 'active', this.environments = const []});
  final String id;
  final String name;

  /// active or archived.
  final String status;

  /// Omitted by the api when the project has none.
  final List<MeEnvironment> environments;

  factory MeProject.fromJson(Map<String, dynamic> j) => MeProject(
    id: j['id'] as String,
    name: j['name'] as String,
    status: (j['status'] as String?) ?? 'active',
    environments: [
      for (final e in (j['environments'] as List?) ?? const []) MeEnvironment.fromJson(e as Map<String, dynamic>),
    ],
  );
}

class MeEnvironment {
  const MeEnvironment({required this.id, required this.name, required this.kind});
  final String id;
  final String name;

  /// non_prod or prod.
  final String kind;

  factory MeEnvironment.fromJson(Map<String, dynamic> j) => MeEnvironment(
    id: j['id'] as String,
    name: (j['name'] as String?) ?? '',
    kind: (j['kind'] as String?) ?? 'non_prod',
  );
}
