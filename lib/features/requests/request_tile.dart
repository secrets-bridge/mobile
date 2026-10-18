// One request in a list, in two lines: what is asked for, then who and
// where. Everything else is on the request page.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/session/auth.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/widgets.dart';
import 'models.dart';

class RequestTile extends ConsumerWidget {
  const RequestTile(this.r, {super.key, this.forApprover = false});
  final AccessRequest r;

  /// Approve rows: who asked and how long it has waited. Otherwise the
  /// user's own rows: the status and when.
  final bool forApprover;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    if (auth is! AuthSignedIn) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    final c = context.sb;
    final scope = scopeOf(auth.me, r);
    final st = statusOf(r.status);
    final who = r.requesterDisplay ?? '';

    return InkWell(
      onTap: () => context.push('/r/${r.id}'),
      child: Container(
        padding: const EdgeInsets.fromLTRB(Sb.pad, 14, Sb.pad, 14),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: c.rule)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: RequestWhat(r, style: t.titleSmall!)),
                const SizedBox(width: 12),
                if (forApprover)
                  Text(since(r.createdAt), style: t.bodySmall)
                else
                  StatusWord(st.word, st.tone, hollow: st.hollow),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                if (scope.environment.isNotEmpty) ...[
                  EnvTag(scope.environment, prod: scope.prod),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(
                    [
                      if (forApprover && who.isNotEmpty) who,
                      if (scope.project.isNotEmpty) scope.project,
                      if (!forApprover) ago(r.createdAt),
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.bodySmall!.copyWith(color: c.ink),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// "Read DB_PASSWORD +2": the kind of request, then the first key in
/// monospace and how many more.
class RequestWhat extends StatelessWidget {
  const RequestWhat(this.r, {super.key, required this.style});
  final AccessRequest r;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final keys = r.shownKeys;
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: '${typeLabel(r.type)} '),
          if (keys.isEmpty)
            const TextSpan(text: 'all keys')
          else
            TextSpan(
              text: keys.first,
              style: TextStyle(fontFamily: Sb.mono, fontSize: style.fontSize! - 0.5),
            ),
          if (keys.length > 1)
            TextSpan(
              text: ' +${keys.length - 1}',
              style: TextStyle(color: context.sb.muted, fontWeight: FontWeight.w400),
            ),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
  }
}

/// The environment name; production stands out.
class EnvTag extends StatelessWidget {
  const EnvTag(this.name, {super.key, this.prod = false});
  final String name;
  final bool prod;

  @override
  Widget build(BuildContext context) {
    final c = context.sb;
    final fg = prod ? c.bad : c.muted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: prod ? c.badBg : null,
        border: Border.all(color: prod ? c.badLine : c.border),
        borderRadius: BorderRadius.circular(Sb.radiusSm),
      ),
      child: Text(
        name,
        style: Theme.of(
          context,
        ).textTheme.labelSmall!.copyWith(color: fg, fontWeight: prod ? FontWeight.w600 : FontWeight.w500),
      ),
    );
  }
}
