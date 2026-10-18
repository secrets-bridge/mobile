// Renders each screen with sample data at phone size, light and dark,
// into build/screens/*.png for a visual review. Not a regression test:
// it only runs with SB_SCREENS=1.
//
//   SB_SCREENS=1 flutter test test/screens --update-goldens

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:secrets_bridge_mobile/core/session/auth.dart';
import 'package:secrets_bridge_mobile/core/session/me.dart';
import 'package:secrets_bridge_mobile/core/theme/theme.dart';
import 'package:secrets_bridge_mobile/features/auth/login_screen.dart';
import 'package:secrets_bridge_mobile/features/connect/connect_screen.dart';
import 'package:secrets_bridge_mobile/features/approve/approve_screen.dart';
import 'package:secrets_bridge_mobile/features/requests/data.dart';
import 'package:secrets_bridge_mobile/features/requests/models.dart';
import 'package:secrets_bridge_mobile/features/requests/request_detail_screen.dart';
import 'package:secrets_bridge_mobile/features/requests/requests_screen.dart';
import 'package:secrets_bridge_mobile/core/router.dart';
import 'package:secrets_bridge_mobile/features/requests/new_request_screen.dart';

const server = 'https://secrets-bridge.example.com';
final now = DateTime.now().toUtc();

final me = Me(
  id: 'u-approver',
  email: 'approver@example.com',
  displayName: 'Dana Approver',
  permissions: const {'secret.request', 'secret.approve', 'secret.security.approve', 'audit.read'},
  teams: const [],
  projects: const [
    MeProject(
      id: 'p-pay',
      name: 'Payments',
      environments: [
        MeEnvironment(id: 'e1', name: 'uat', kind: 'non_prod'),
        MeEnvironment(id: 'e2', name: 'prod', kind: 'prod'),
      ],
    ),
    MeProject(
      id: 'p-ana',
      name: 'Analytics',
      environments: [MeEnvironment(id: 'e3', name: 'staging', kind: 'non_prod')],
    ),
  ],
  mfaEnrolled: true,
);

AccessRequest req(
  String id, {
  String type = 'read',
  String status = 'pending',
  String project = 'p-pay',
  String env = 'uat',
  String path = 'team-alpha/uat/db',
  List<String> keys = const ['DB_PASSWORD'],
  Duration age = const Duration(minutes: 42),
  String requester = 'u-req',
  String? requesterDisplay = 'Sam Requester',
  List<Approval>? votes,
  String justification = 'Rotating the reporting job credentials after the incident review (INC-0000).',
  String? rejectReason,
}) => AccessRequest(
  id: id,
  requesterId: requester,
  type: type,
  status: status,
  justification: justification,
  createdAt: now.subtract(age),
  workflowId: 'wf',
  providerType: 'vault',
  secretRef: path,
  keys: keys,
  projectId: project,
  environment: env,
  approvals: votes,
  requesterDisplay: requesterDisplay,
  rejectReason: rejectReason,
);

final inboxItems = [
  req('r1', keys: ['DB_PASSWORD'], age: const Duration(hours: 3)),
  req(
    'r2',
    type: 'patch',
    env: 'prod',
    path: 'team-alpha/prod/payments-api',
    keys: ['STRIPE_SECRET_KEY', 'WEBHOOK_SIGNING_SECRET'],
    age: const Duration(minutes: 50),
  ),
  req(
    'r3',
    project: 'p-ana',
    env: 'staging',
    path: 'team-beta/staging/warehouse',
    keys: ['SERVICE_PASSWORD', 'SERVICE_USER', 'READ_REPLICA_URL'],
    age: const Duration(minutes: 4),
  ),
];

final detail = req(
  'r2',
  type: 'patch',
  env: 'prod',
  path: 'team-alpha/prod/payments-api',
  keys: ['STRIPE_SECRET_KEY', 'WEBHOOK_SIGNING_SECRET'],
  votes: [
    Approval(
      id: 'v1',
      approverId: 'u-lee',
      decision: 'approve',
      comment: 'Matches the change ticket.',
      createdAt: now.subtract(const Duration(minutes: 20)),
    ),
  ],
);

final events = [
  AuditEvent(
    id: 'a1',
    actor: 'user:u-req',
    actorDisplay: 'Sam Requester',
    action: 'request.submit',
    status: 'success',
    metadata: const {},
    occurredAt: now.subtract(const Duration(minutes: 50)),
  ),
  AuditEvent(
    id: 'a2',
    actor: 'user:u-lee',
    actorDisplay: 'Lee Reviewer',
    action: 'request.approve',
    status: 'success',
    metadata: const {'approves': 1, 'required': 2},
    occurredAt: now.subtract(const Duration(minutes: 20)),
  ),
];

final envSecrets = [
  const SecretOption(ref: 'team-alpha/uat/db', provider: 'vault', keys: ['DB_PASSWORD', 'DB_USERNAME'], allKeys: false),
  const SecretOption(ref: 'team-alpha/uat/payments-api', provider: 'vault', keys: [], allKeys: true),
];

class _Router extends ConsumerWidget {
  const _Router();

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp.router(
    debugShowCheckedModeBanner: false,
    theme: Theme.of(context),
    routerConfig: ref.watch(routerProvider),
  );
}

class _Auth extends AuthController {
  _Auth(this._s);
  final AuthState _s;
  @override
  AuthState build() => _s;
}

Future<void> _loadFonts() async {
  Future<void> family(String name, List<String> files) async {
    final l = FontLoader(name);
    for (final f in files) {
      l.addFont(rootBundle.load('assets/fonts/$f'));
    }
    await l.load();
  }

  await family('IBM Plex Sans', ['IBMPlexSans-Regular.ttf', 'IBMPlexSans-Medium.ttf', 'IBMPlexSans-SemiBold.ttf']);
  await family('IBM Plex Mono', ['IBMPlexMono-Regular.ttf', 'IBMPlexMono-Medium.ttf']);
  final icons = File(
    '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  final l = FontLoader('MaterialIcons')..addFont(icons.readAsBytes().then((b) => ByteData.sublistView(b)));
  await l.load();
}

void main() {
  final skip = Platform.environment['SB_SCREENS'] == null ? 'SB_SCREENS not set' : null;
  setUpAll(_loadFonts);

  final screens = <String, (Widget, AuthState)>{
    'connect': (const ConnectScreen(), const AuthNeedsServer()),
    'login': (const LoginScreen(), const AuthSignedOut(server, notice: 'Your session ended. Sign in again.')),
    'approve': (const ApproveScreen(), AuthSignedIn(server, me)),
    'requests': (const RequestsScreen(), AuthSignedIn(server, me)),
    'request': (const RequestDetailScreen(id: 'r2'), AuthSignedIn(server, me)),
    'new': (const NewRequestScreen(), AuthSignedIn(server, me)),
    // The whole app: tabs, then the form filled in, then the account sheet.
    'home': (const _Router(), AuthSignedIn(server, me)),
    'new-filled': (const NewRequestScreen(), AuthSignedIn(server, me)),
    'account': (const ApproveScreen(), AuthSignedIn(server, me)),
  };

  for (final dark in [false, true]) {
    for (final e in screens.entries) {
      testWidgets('${e.key} ${dark ? 'dark' : 'light'}', (tester) async {
        tester.view.physicalSize = const Size(390 * 3, 844 * 3);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authProvider.overrideWith(() => _Auth(e.value.$2)),
              inboxProvider.overrideWith((ref) async => Inbox(approver: true, items: inboxItems, truncated: false)),
              myRequestsProvider.overrideWith(
                (ref) async => [
                  req('m1', status: 'approved', requester: me.id, age: const Duration(minutes: 8)),
                  req(
                    'm2',
                    status: 'pending',
                    requester: me.id,
                    project: 'p-ana',
                    env: 'staging',
                    path: 'team-beta/staging/warehouse',
                    keys: ['SERVICE_PASSWORD'],
                  ),
                ],
              ),
              requestProvider('r2').overrideWith((ref) async => detail),
              requestEventsProvider('r2').overrideWith((ref) async => events),
              workflowsProvider.overrideWith(
                (ref) async => {
                  'wf': const Workflow(id: 'wf', name: 'Two approvers', minApprovers: 2, allowSelfApproval: false),
                },
              ),
              envSecretsProvider(('p-pay', 'e1')).overrideWith((ref) async => envSecrets),
            ],
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: sbTheme(dark ? Brightness.dark : Brightness.light),
              home: e.value.$1,
            ),
          ),
        );
        await tester.pumpAndSettle();
        if (e.key == 'new-filled') {
          await tester.tap(find.text('Choose a project'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Payments').last);
          await tester.pumpAndSettle();
          await tester.tap(find.text('uat'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('team-alpha/uat/db'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('DB_PASSWORD'));
          await tester.enterText(find.byType(TextField).last, 'Debugging the nightly export job.');
          await tester.pumpAndSettle();
        }
        if (e.key == 'account') {
          await tester.tap(find.byTooltip('Account'));
          await tester.pumpAndSettle();
        }
        await expectLater(
          find.byType(MaterialApp).first,
          matchesGoldenFile('../../build/screens/${e.key}-${dark ? 'dark' : 'light'}.png'),
        );
      }, skip: skip != null);
    }
  }
}
