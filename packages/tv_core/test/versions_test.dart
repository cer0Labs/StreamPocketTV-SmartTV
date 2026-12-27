import 'package:test/test.dart';
import 'package:tv_core/tv_core.dart';

void main() {
  test('las versiones se comparan por números', () {
    expect(compareVersions('1.10.0', '1.9.9'), isPositive);
    expect(compareVersions('0.1.0', '0.1.0'), isZero);
    expect(compareVersions('6.5', '6.5.0'), isZero);
    expect(compareVersions('6.0', '6.5'), isNegative);
    expect(compareVersions('', '0.1'), isNegative);
  });
}
