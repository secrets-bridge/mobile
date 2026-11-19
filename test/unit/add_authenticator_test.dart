import 'package:flutter_test/flutter_test.dart';
import 'package:secrets_bridge_mobile/core/add_authenticator.dart';

void main() {
  test('the key is shown in groups of four', () {
    expect(groupKey('JBSWY3DPEHPK3PXP'), 'JBSW Y3DP EHPK 3PXP');
    expect(groupKey('JBSWY3DPEH'), 'JBSW Y3DP EH');
    expect(groupKey(''), '');
  });
}
