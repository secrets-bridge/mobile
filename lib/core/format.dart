// Times and scopes the way the console writes them: relative for
// scanning, exact in UTC on detail.

import 'package:intl/intl.dart';

import '../features/requests/models.dart';
import 'session/me.dart';

String ago(DateTime t, [DateTime? now]) {
  final d = (now ?? DateTime.now().toUtc()).difference(t);
  if (d.inSeconds < 60) return 'just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  if (d.inDays < 7) return d.inDays == 1 ? 'yesterday' : '${d.inDays} days ago';
  return DateFormat('d MMM y').format(t);
}

/// A duration for "waiting 3 h": no "ago".
String since(DateTime t, [DateTime? now]) {
  final d = (now ?? DateTime.now().toUtc()).difference(t);
  if (d.inMinutes < 1) return 'under a minute';
  if (d.inMinutes < 60) return '${d.inMinutes} min';
  if (d.inHours < 24) return '${d.inHours} h';
  return d.inDays == 1 ? '1 day' : '${d.inDays} days';
}

String exactUtc(DateTime t) => '${DateFormat('d MMM y, HH:mm').format(t.toUtc())} UTC';

/// The request's project and environment, named from /users/me where
/// the user can see them. List rows carry ids only.
({String project, String environment, bool prod}) scopeOf(Me me, AccessRequest r) {
  final p = me.projects.where((p) => p.id == r.projectId).firstOrNull;
  final env = r.environment ?? '';
  final kind = p?.environments.where((e) => e.name == env).firstOrNull?.kind;
  return (
    project: p?.name ?? (r.projectId == null ? '' : 'Project ${r.projectId!.substring(0, 8)}'),
    environment: env,
    prod: kind == 'prod' || env == 'prod' || env == 'production',
  );
}
