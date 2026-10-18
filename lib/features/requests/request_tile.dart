// One request in a list: keys first (what is being asked for), then the
// path, then where and when. Rows separated by rules, not cards.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/session/auth.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/widgets.dart';
import 'models.dart';

class RequestTile extends ConsumerWidget {
  const RequestTile(this.r, {super.key, this.trailing, this.waiting = false, this.showNext = false});
  final AccessRequest r;

  /// Replaces the status word, for example "Decide".
  final Widget? trailing;

  /// Inbox rows: "waiting 3 h" instead of "3 h ago", plus who asked.
  final bool waiting;

  /// The requester's own rows: a line saying what the request waits on.
  final bool showNext;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    if (auth is! AuthSignedIn) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    final c = context.sb;
    final scope = scopeOf(auth.me, r);
    final st = statusOf(r.status);
    final keys = r.shownKeys;

    return InkWell(
      onTap: () => context.push('/r/${r.id}'),
      child: Container(
        padding: const EdgeInsets.fromLTRB(Sb.pad, 12, Sb.pad, 12),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: c.rule)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    keys.isEmpty ? 'All keys' : keys.join(', '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: t.titleSmall!.copyWith(fontFamily: Sb.mono, fontSize: 14.5),
                  ),
                ),
                const SizedBox(width: 12),
                trailing ?? StatusWord(st.word, st.tone, hollow: st.hollow),
              ],
            ),
            if (r.path.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                r.path,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.bodySmall!.copyWith(fontFamily: Sb.mono),
              ),
            ],
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(typeLabel(r.type), style: t.labelMedium),
                if (scope.project.isNotEmpty) Text(scope.project, style: t.bodySmall!.copyWith(color: c.ink)),
                if (scope.environment.isNotEmpty) EnvTag(scope.environment, prod: scope.prod),
                if (waiting && (r.requesterDisplay ?? '').isNotEmpty)
                  Text('by ${r.requesterDisplay}', style: t.bodySmall!.copyWith(color: c.ink)),
                Text(waiting ? 'waiting ${since(r.createdAt)}' : ago(r.createdAt), style: t.bodySmall),
              ],
            ),
            if (showNext && waitingOn(r).isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(waitingOn(r), style: t.bodySmall!.copyWith(color: c.ink)),
            ],
          ],
        ),
      ),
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
