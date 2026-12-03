import 'package:flutter_test/flutter_test.dart';
import 'package:secrets_bridge_mobile/features/auth/link_screen.dart';

void main() {
  test('reads the console QR code', () {
    final l = LinkCode.parse('secretsbridge://link?server=https%3A%2F%2Fsb.example.com%3A8443&code=AB12-CD34');
    expect(l?.server, 'https://sb.example.com:8443');
    expect(l?.code, 'AB12-CD34');
  });

  test('ignores other QR codes', () {
    expect(LinkCode.parse('otpauth://totp/x?secret=ABC'), isNull);
    expect(LinkCode.parse('https://example.com'), isNull);
    expect(LinkCode.parse('secretsbridge://link?server=https%3A%2F%2Fa'), isNull);
  });
}
