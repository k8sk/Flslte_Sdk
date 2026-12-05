import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

AppVersion _v(String text) {
  final version = AppVersion.tryParse(text);
  expect(version, isNotNull, reason: '"$text" should parse');
  return version!;
}

void main() {
  group('parsing', () {
    test('reads dotted numeric versions', () {
      expect(_v('1.4.2').raw, '1.4.2');
      expect(_v('2.0').raw, '2.0');
      expect(_v('10').raw, '10');
    });

    test('tolerates a leading v and build metadata', () {
      expect(_v('v1.2.3').compareTo(_v('1.2.3')), 0);
      expect(_v('1.2.3+45').compareTo(_v('1.2.3')), 0);
      expect(_v('V2.0.1').compareTo(_v('2.0.1')), 0);
    });

    test('keeps a pre-release suffix', () {
      expect(_v('1.5.0-beta.2').raw, '1.5.0-beta.2');
    });

    test('rejects values it cannot read', () {
      expect(AppVersion.tryParse(''), isNull);
      expect(AppVersion.tryParse('abc'), isNull);
      expect(AppVersion.tryParse('1.x.3'), isNull);
      expect(AppVersion.tryParse('-1.0'), isNull);
      expect(AppVersion.tryParse('  '), isNull);
    });
  });

  group('ordering', () {
    test('compares numerically, not as text', () {
      // The classic trap: "1.10" < "1.9" as strings.
      expect(_v('1.10.0') > _v('1.9.9'), isTrue);
      expect(_v('2.0.0') > _v('1.99.99'), isTrue);
    });

    test('treats missing components as zero', () {
      expect(_v('1.2').compareTo(_v('1.2.0')), 0);
      expect(_v('1.2.1') > _v('1.2'), isTrue);
      expect(_v('1') < _v('1.0.1'), isTrue);
    });

    test('a pre-release sorts below its release', () {
      expect(_v('1.0.0-beta') < _v('1.0.0'), isTrue);
      expect(_v('1.0.0-beta.2') > _v('1.0.0-beta.1'), isTrue);
      expect(_v('1.0.1-beta') > _v('1.0.0'), isTrue);
    });

    test('equality follows the comparison', () {
      expect(_v('1.2').compareTo(_v('1.2.0')), 0);
      expect(_v('1.2') == _v('1.2.0'), isTrue);
      expect(_v('1.2').hashCode, _v('1.2.0').hashCode);
    });
  });
}
