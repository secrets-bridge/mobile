import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:secrets_bridge_mobile/core/add_authenticator.dart';
import 'package:secrets_bridge_mobile/core/api/api_client.dart';
import 'package:secrets_bridge_mobile/core/api/api_error.dart';
import 'package:secrets_bridge_mobile/core/session/auth.dart';
import 'package:secrets_bridge_mobile/core/theme/theme.dart';

/// Answers enrol with a fresh key each time, and confirm with [confirm].
class FakeApi extends ApiClient {
  FakeApi(this.confirm) : super(serverUrl: 'https://example.com', session: () async => 'x');
  final int confirm;
  int enrols = 0;
  final codes = <String>[];

  @override
  Future<dynamic> post(String path, [Object? body]) async {
    if (path.endsWith('/totp/enroll')) {
      enrols++;
      return {
        'challenge_id': 'c$enrols',
        'secret_base32': 'JBSWY3DPEHPK3PX$enrols',
        'provisioning_uri': 'otpauth://totp/x',
        'expires_at': '2026-01-01T00:00:00Z',
      };
    }
    codes.add((body as Map)['code'] as String);
    if (confirm == 201) return {'id': 'f1', 'kind': 'totp', 'label': 'Phone'};
    throw ApiError(status: confirm, message: 'invalid code');
  }
}

Future<Future<bool?> Function()> open(WidgetTester tester, FakeApi api) async {
  bool? result;
  var done = false;
  await tester.pumpWidget(ProviderScope(
    overrides: [apiProvider.overrideWithValue(api)],
    child: MaterialApp(
      theme: sbTheme(Brightness.light),
      home: Builder(
        builder: (c) => Scaffold(
          body: TextButton(
            onPressed: () async {
              result = await addAuthenticator(c);
              done = true;
            },
            child: const Text('go'),
          ),
        ),
      ),
    ),
  ));
  return () async => done ? result : null;
}

void main() {
  test('the key is shown in groups of four', () {
    expect(groupKey('JBSWY3DPEHPK3PXP'), 'JBSW Y3DP EHPK 3PXP');
    expect(groupKey('JBSWY3DPEH'), 'JBSW Y3DP EH');
    expect(groupKey(''), '');
  });

  testWidgets('a right code adds the authenticator and closes the sheet', (tester) async {
    final api = FakeApi(201);
    final result = await open(tester, api);
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.text('JBSW Y3DP EHPK 3PX1'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '123456');
    await tester.tap(find.widgetWithText(FilledButton, 'Add authenticator'));
    await tester.pumpAndSettle();
    expect(api.codes, ['123456']);
    expect(find.text('Add an authenticator'), findsNothing);
    expect(await result(), isTrue);
  });

  testWidgets('a wrong code ends the key and starting again gets a new one', (tester) async {
    final api = FakeApi(400);
    await open(tester, api);
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '000000');
    await tester.tap(find.widgetWithText(FilledButton, 'Add authenticator'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Remove the Secrets Bridge entry'), findsOneWidget);
    await tester.tap(find.text('Start again'));
    await tester.pumpAndSettle();
    expect(api.enrols, 2);
    expect(find.text('JBSW Y3DP EHPK 3PX2'), findsOneWidget);
  });
}
