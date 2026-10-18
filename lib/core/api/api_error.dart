// One error type for every api failure. The api answers in two shapes:
// `{"error_code": "...", "message": "..."}` (newer handlers) and
// `{"error": "..."}` (Fiber errors through jsonErrorHandler). Both end
// up here, plus the step-up challenge the console also detects: a 401
// with `WWW-Authenticate: step-up`.

class ApiError implements Exception {
  const ApiError({required this.status, required this.message, this.code, this.stepUp = false, this.body});

  /// HTTP status, or null when the request never got an answer.
  final int? status;
  final String message;

  /// The api's stable `error_code`, when it sent one.
  final String? code;

  /// The action needs a fresh second factor. Verify one, then retry.
  final bool stepUp;

  /// The parsed JSON error body, for codes that carry extra fields.
  final Map<String, dynamic>? body;

  bool get isNetwork => status == null;
  bool get unauthorized => status == 401 && !stepUp;

  /// Rate limited; the api's Retry-After is in the headers it dropped,
  /// so callers just ask the user to wait.
  bool get rateLimited => status == 429;
  bool get mfaEnrollmentRequired => status == 412 && code == 'mfa_enrollment_required';

  /// The factor was flagged as compromised; the api revoked every
  /// session of this user.
  bool get factorCompromised => status == 401 && message == 'factor compromised';

  /// Text to show the user: the api's message, with its status for
  /// anything but a network failure.
  String get display => isNetwork ? message : '$status: $message';

  @override
  String toString() => 'ApiError($status, ${code ?? '-'}, $message)';
}
