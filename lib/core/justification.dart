// Does a justification look like it carries a secret value? Feedback
// only, as in the console's src/lib/justification.ts: approvers and the
// audit log see the text, so values don't belong there.

final _pem = RegExp(r'-----BEGIN [A-Z ]*(PRIVATE KEY|CERTIFICATE)-----');
final _assignment = RegExp(r'\b(password|passwd|pwd|secret|token|api[_-]?key)\s*[:=]\s*\S+', caseSensitive: false);
final _keyLike = RegExp(r'^[A-Za-z0-9+/=_\-.]+$');

bool looksLikeASecret(String text) {
  if (_pem.hasMatch(text) || _assignment.hasMatch(text)) return true;
  return text
      .split(RegExp(r'\s+'))
      .any(
        (w) => w.length >= 32 && _keyLike.hasMatch(w) && RegExp(r'\d').hasMatch(w) && RegExp('[A-Za-z]').hasMatch(w),
      );
}

/// The console's minimum, in trimmed characters.
const whyMin = 15;
const whyMax = 1000;
