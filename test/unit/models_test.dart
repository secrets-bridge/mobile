import 'package:flutter_test/flutter_test.dart';
import 'package:secrets_bridge_mobile/core/session/me.dart';
import 'package:secrets_bridge_mobile/core/widgets/widgets.dart';
import 'package:secrets_bridge_mobile/features/requests/models.dart';

Me me({Set<String> perms = const {'secret.approve'}}) => Me(
  id: 'me',
  email: 'me@example.com',
  displayName: 'Me',
  permissions: perms,
  teams: const [],
  projects: const [],
  mfaEnrolled: true,
);

Map<String, dynamic> row({
  String type = 'read',
  String status = 'pending',
  String requester = 'someone',
  List<Map<String, dynamic>>? approvals,
  Map<String, dynamic> extra = const {},
}) => {
  'id': 'r1',
  'requester_id': requester,
  'type': type,
  'status': status,
  'justification': 'deploy hotfix',
  'target_secret_ref': 'team-alpha/uat/db',
  'target_keys': ['DB_PASSWORD'],
  'target_scope': {'project_id': 'p1', 'environment': 'uat'},
  'created_at': '2026-10-18T10:00:00.123Z',
  'updated_at': '2026-10-18T10:00:00Z',
  'approvals': ?approvals,
  ...extra,
};

Map<String, dynamic> vote(String who, [String decision = 'approve']) => {
  'id': 'v-$who',
  'approver_id': who,
  'decision': decision,
  'created_at': '2026-10-18T10:05:00Z',
};

void main() {
  group('AccessRequest.fromJson', () {
    test('a list row has no votes; a detail without approvals has none yet', () {
      expect(AccessRequest.fromJson(row()).approvals, isNull);
      expect(AccessRequest.fromJson(row(), detail: true).approvals, isEmpty);
    });

    test('reads scope, keys, path and fractional timestamps', () {
      final r = AccessRequest.fromJson(row(), detail: true);
      expect(r.projectId, 'p1');
      expect(r.environment, 'uat');
      expect(r.shownKeys, ['DB_PASSWORD']);
      expect(r.path, 'team-alpha/uat/db');
      expect(r.createdAt.isUtc, isTrue);
      expect(r.createdAt.millisecond, 123);
    });

    test('a request without keys means all keys', () {
      final j = row()..remove('target_keys');
      expect(AccessRequest.fromJson(j).shownKeys, isEmpty);
    });

    test('cross-team shows the destination path and keys', () {
      final r = AccessRequest.fromJson(
        row(
          type: 'cross_team',
          extra: {
            'destination_secret_ref': 'team-beta/prod/api',
            'destination_keys': ['API_KEY'],
          },
        ),
      );
      expect(r.path, 'team-beta/prod/api');
      expect(r.shownKeys, ['API_KEY']);
    });
  });

  group('canDecide', () {
    AccessRequest req({String status = 'pending', String requester = 'someone', List<Map<String, dynamic>>? v}) =>
        AccessRequest.fromJson(row(status: status, requester: requester, approvals: v), detail: true);

    test('a pending request from someone else, not yet voted on', () {
      expect(req().canDecide(me()), isTrue);
    });
    test('not my own request', () => expect(req(requester: 'me').canDecide(me()), isFalse));
    test('not after I voted', () => expect(req(v: [vote('me')]).canDecide(me()), isFalse));
    test('still open after someone else voted', () => expect(req(v: [vote('other')]).canDecide(me()), isTrue));
    test('not without secret.approve', () => expect(req().canDecide(me(perms: {})), isFalse));
    test('not once decided', () => expect(req(status: 'approved').canDecide(me()), isFalse));
  });

  group('canVerify (cross-team lanes)', () {
    AccessRequest ct({List<Map<String, dynamic>>? v, bool security = false, String? filledBy}) =>
        AccessRequest.fromJson(
          row(
            type: 'cross_team',
            status: 'pending_verification',
            approvals: v,
            extra: {'snap_requires_security_approval': security, 'filled_by_user_id': ?filledBy},
          ),
          detail: true,
        );

    test('the source lane votes first and needs secret.approve', () {
      expect(ct().nextLane, 'source');
      expect(ct().canVerify(me()), isTrue);
      expect(ct().canVerify(me(perms: {'secret.security.approve'})), isFalse);
    });

    test('then the security lane, when required', () {
      final r = ct(v: [vote('other')], security: true);
      expect(r.nextLane, 'security');
      expect(r.canVerify(me(perms: {'secret.security.approve'})), isTrue);
      expect(r.canVerify(me()), isFalse);
    });

    test('no lane left after the source vote when security is not required', () {
      expect(ct(v: [vote('other')]).nextLane, isNull);
    });

    test('the person who filled the values cannot verify', () {
      expect(ct(filledBy: 'me').canVerify(me()), isFalse);
    });

    test('approve and reject are not offered on cross-team requests', () {
      expect(ct().canDecide(me()), isFalse);
    });
  });

  test('status words and tones follow the console', () {
    expect(statusOf('pending'), (word: 'Pending', tone: Tone.warn, hollow: true));
    expect(statusOf('pending_verification').word, 'Pending verification');
    expect(statusOf('executed'), (word: 'Executed', tone: Tone.ok, hollow: false));
    expect(statusOf('failed').tone, Tone.bad);
    expect(statusOf('cancelled'), (word: 'Cancelled', tone: Tone.neutral, hollow: true));
  });
}
