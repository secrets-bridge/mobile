import 'package:flutter_test/flutter_test.dart';
import 'package:secrets_bridge_mobile/core/api/api_error.dart';
import 'package:secrets_bridge_mobile/features/requests/decision.dart';

ApiError err(int status, String message, [String? code]) => ApiError(status: status, message: message, code: code);

void main() {
  test('the api refusals read like the console', () {
    expect(decisionError(err(403, 'requester cannot approve own request')), contains('your own request'));
    expect(decisionError(err(403, 'out_of_scope_project', 'out_of_scope_project')), contains('this project'));
    expect(decisionError(err(403, 'missing permission "secret.approve" (global scope)')), contains('Ask an admin'));
    expect(decisionError(err(409, 'approver has already voted on this request')), 'You already voted on this request.');
    expect(decisionError(err(409, 'request is not pending')), contains('changed in the meantime'));
    expect(decisionError(err(410, 'request_expired', 'request_expired')), 'This request expired.');
    expect(decisionError(err(412, 'mfa_enrollment_required', 'mfa_enrollment_required')), contains('second factor'));
    expect(
      decisionError(err(412, 'mfa_enrollment_required', 'mfa_enrollment_required')),
      contains('Profile, then Security'),
    );
    expect(decisionError(err(500, 'internal server error')), '500: internal server error');
  });
}
