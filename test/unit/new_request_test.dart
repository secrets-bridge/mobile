import 'package:flutter_test/flutter_test.dart';
import 'package:secrets_bridge_mobile/core/api/api_error.dart';
import 'package:secrets_bridge_mobile/core/justification.dart';
import 'package:secrets_bridge_mobile/features/account/account_button.dart';
import 'package:secrets_bridge_mobile/features/requests/data.dart';
import 'package:secrets_bridge_mobile/features/requests/new_request_screen.dart';

void main() {
  group('readableSecrets', () {
    test('groups key rows by ref and keeps only readable secrets', () {
      final out = readableSecrets([
        {
          'secret_ref': 'b/db',
          'provider_type': 'vault',
          'key_name': 'DB_USER',
          'allowed_ops': ['read'],
        },
        {
          'secret_ref': 'b/db',
          'provider_type': 'vault',
          'key_name': 'DB_PASSWORD',
          'allowed_ops': ['read'],
        },
        {
          'secret_ref': 'a/api',
          'provider_type': 'aws-sm',
          'key_name': '',
          'allowed_ops': ['read', 'patch'],
        },
        {
          'secret_ref': 'c/write-only',
          'provider_type': 'vault',
          'key_name': 'K',
          'allowed_ops': ['patch'],
        },
      ]);
      expect(out.map((s) => s.ref), ['a/api', 'b/db']);
      expect(out[0].allKeys, isTrue);
      expect(out[0].keys, isEmpty);
      expect(out[0].provider, 'aws-sm');
      expect(out[1].allKeys, isFalse);
      expect(out[1].keys, ['DB_PASSWORD', 'DB_USER']);
    });

    test('a read allowed on any row of a ref counts', () {
      final out = readableSecrets([
        {
          'secret_ref': 'x',
          'provider_type': 'vault',
          'key_name': 'A',
          'allowed_ops': ['patch'],
        },
        {
          'secret_ref': 'x',
          'provider_type': 'vault',
          'key_name': 'B',
          'allowed_ops': ['read'],
        },
      ]);
      expect(out.single.keys, ['A', 'B']);
    });

    test('tolerates null and junk', () {
      expect(readableSecrets(null), isEmpty);
      expect(
        readableSecrets([
          'junk',
          {'key_name': 'K'},
        ]),
        isEmpty,
      );
    });
  });

  group('looksLikeASecret', () {
    test('flags values, not descriptions', () {
      expect(looksLikeASecret('Debugging the nightly export job'), isFalse);
      expect(looksLikeASecret('password=hunter2'), isTrue);
      expect(looksLikeASecret('api_key: abc'), isTrue);
      expect(looksLikeASecret('use AKIA0123456789ABCDEFGHIJKLMNOPQRSTUV'), isTrue);
      expect(looksLikeASecret('-----BEGIN RSA PRIVATE KEY-----'), isTrue);
    });
  });

  group('submitError', () {
    ApiError err(String code) => ApiError(status: 403, message: code, code: code);

    test('ties scope refusals to their field', () {
      expect(submitError(err('out_of_scope_key')).field, 'keys');
      expect(submitError(err('out_of_scope_project')).field, 'secret');
      expect(submitError(err('out_of_scope_op')).field, 'secret');
      expect(submitError(ApiError(status: 500, message: 'internal server error')).field, isNull);
    });
  });

  test('initials', () {
    expect(initials('Dana Approver'), 'DA');
    expect(initials('approver@secrets-bridge.dev'), 'A');
    expect(initials('sam.requester@example.com'), 'SR');
    expect(initials(''), '?');
  });
}
