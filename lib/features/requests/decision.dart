// Casting a vote: approve or reject a read or patch request, or a
// cross-team verification vote in the open lane. Every vote needs a
// fresh second factor; withStepUp asks for one when the api wants it.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_error.dart';
import '../../core/session/auth.dart';
import '../../core/step_up.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/widgets.dart';
import 'data.dart';
import 'models.dart';

const _reasonMin = 10;
const _reasonMax = 1000;

/// Opens the sheet; resolves true when the vote was recorded.
Future<bool> showDecision(BuildContext context, AccessRequest r, {required bool approve}) async =>
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _DecisionSheet(r: r, approve: approve),
    ) ??
    false;

class _DecisionSheet extends ConsumerStatefulWidget {
  const _DecisionSheet({required this.r, required this.approve});
  final AccessRequest r;
  final bool approve;

  @override
  ConsumerState<_DecisionSheet> createState() => _DecisionSheetState();
}

class _DecisionSheetState extends ConsumerState<_DecisionSheet> {
  final _text = TextEditingController();
  String? _fieldError;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final text = _text.text.trim();
    if (!widget.approve && (text.length < _reasonMin || text.length > _reasonMax)) {
      setState(() => _fieldError = 'Give a reason of $_reasonMin to $_reasonMax characters. The requester sees it.');
      return;
    }
    setState(() {
      _busy = true;
      _fieldError = null;
      _error = null;
    });
    final r = widget.r;
    final api = ref.read(apiProvider);
    try {
      await withStepUp(context, () {
        if (r.isCrossTeam) {
          return api.post('/api/v1/requests/${r.id}/verify', {
            'voted_as': r.nextLane,
            'decision': widget.approve ? 'approve' : 'reject',
            if (text.isNotEmpty) 'comment': text,
          });
        }
        return widget.approve
            ? api.post('/api/v1/requests/${r.id}/approve', {if (text.isNotEmpty) 'comment': text})
            : api.post('/api/v1/requests/${r.id}/reject', {'reason': text});
      });
      ref.invalidate(requestProvider(r.id));
      ref.invalidate(requestEventsProvider(r.id));
      ref.invalidate(inboxProvider);
      if (mounted) Navigator.of(context).pop(true);
    } on StepUpCancelled {
      // Back to the sheet; nothing was sent.
    } on ApiError catch (e) {
      setState(() => _error = decisionError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.sb;
    final r = widget.r;
    final lane = r.nextLane;
    final title = widget.approve
        ? (r.isCrossTeam ? 'Approve as ${lane == 'security' ? 'security' : 'source'}?' : 'Approve this request?')
        : 'Reject this request?';
    final what = r.shownKeys.isEmpty ? 'all keys' : r.shownKeys.join(', ');

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: t.titleLarge),
          const SizedBox(height: 6),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: '${typeLabel(r.type)} · '),
                TextSpan(
                  text: what,
                  style: const TextStyle(fontFamily: Sb.mono),
                ),
                if (r.path.isNotEmpty) TextSpan(text: ' in ${r.path}'),
              ],
            ),
            style: t.bodyMedium!.copyWith(color: c.muted),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _text,
            enabled: !_busy,
            minLines: 2,
            maxLines: 5,
            maxLength: _reasonMax,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: widget.approve ? 'Comment (optional)' : 'Reason',
              helperText: widget.approve ? null : 'The requester sees this.',
              errorText: _fieldError,
            ),
          ),
          if (_error != null) ...[const SizedBox(height: 8), Notice(tone: Tone.bad, child: Text(_error!))],
          const SizedBox(height: 12),
          FilledButton(
            style: widget.approve ? null : FilledButton.styleFrom(backgroundColor: c.bad, foregroundColor: c.surface),
            onPressed: _busy ? null : _submit,
            child: Text(_busy ? 'Sending…' : (widget.approve ? 'Approve' : 'Reject')),
          ),
          TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(false), child: const Text('Cancel')),
        ],
      ),
    );
  }
}

/// The api's refusals in the console's words.
String decisionError(ApiError e) {
  final m = e.message;
  if (e.mfaEnrollmentRequired) {
    return 'Voting needs a second factor. Add one in the console, under Profile, then Security, and try again.';
  }
  if (e.status == 403 && (m.contains('own request') || m.contains('self'))) {
    return 'You can\'t vote on your own request.';
  }
  if (e.code == 'out_of_scope_project') return 'You don\'t approve requests for this project.';
  if (e.status == 403 && m.contains('global scope')) {
    return 'Voting needs an approver grant that isn\'t limited to one project or team. Ask an admin.';
  }
  if (e.code == 'separation_of_duties_violated') return 'You took part in this request, so you can\'t verify it.';
  if (e.code == 'cross_team_verify_forbidden') return 'You don\'t hold the permission this lane needs.';
  if (e.code == 'cross_team_vote_out_of_turn') return 'This lane isn\'t open yet. The source vote comes first.';
  if (e.status == 409 && (m.contains('already voted') || e.code == 'duplicate_vote')) {
    return 'You already voted on this request.';
  }
  if (e.status == 409) return 'This request changed in the meantime. Pull down to refresh it.';
  if (e.status == 410) return 'This request expired.';
  if (e.rateLimited) return 'Too many tries. Wait a minute, then try again.';
  return e.display;
}
