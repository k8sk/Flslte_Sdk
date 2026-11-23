import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('asMap', () {
    test('passes a typed map through unchanged', () {
      final Map<String, dynamic> input = <String, dynamic>{'a': 1};
      expect(JsonRead.asMap(input), same(input));
    });

    test('stringifies keys of an untyped map', () {
      final map = JsonRead.asMap(<int, Object>{1: 'a'});
      expect(map, <String, dynamic>{'1': 'a'});
    });

    test('returns null for values that are not maps', () {
      expect(JsonRead.asMap(null), isNull);
      expect(JsonRead.asMap(<dynamic>[]), isNull);
      expect(JsonRead.asMap('text'), isNull);
    });
  });

  group('asMapList', () {
    test('keeps only the entries that are maps', () {
      final list = JsonRead.asMapList(<Object?>[
        <String, dynamic>{'id': 1},
        'noise',
        null,
        <String, dynamic>{'id': 2},
      ]);
      expect(list, hasLength(2));
      expect(list.map((item) => item['id']), <Object>[1, 2]);
    });

    test('returns an empty list for a non-list value', () {
      expect(JsonRead.asMapList(<String, dynamic>{}), isEmpty);
      expect(JsonRead.asMapList(null), isEmpty);
    });
  });

  group('text', () {
    test('keeps a string, including whitespace', () {
      expect(JsonRead.text('  raw  '), '  raw  ');
    });

    test('stringifies numbers and booleans', () {
      expect(JsonRead.text(42), '42');
      expect(JsonRead.text(true), 'true');
    });

    test('falls back for null and collections', () {
      expect(JsonRead.text(null, fallback: 'none'), 'none');
      expect(JsonRead.text(<Object>[], fallback: 'none'), 'none');
    });
  });

  group('readText', () {
    test('trims and rejects an empty string', () {
      expect(JsonRead.readText('  value  '), 'value');
      expect(JsonRead.readText('   '), isNull);
      expect(JsonRead.readText(''), isNull);
    });

    test('stringifies scalars and rejects the rest', () {
      expect(JsonRead.readText(7), '7');
      expect(JsonRead.readText(false), 'false');
      expect(JsonRead.readText(<Object>[]), isNull);
      expect(JsonRead.readText(null), isNull);
    });
  });

  group('integer', () {
    test('rounds a double and parses a numeric string', () {
      expect(JsonRead.integer(19.6), 20);
      expect(JsonRead.integer(' 31 '), 31);
    });

    test('falls back for unparsable input', () {
      expect(JsonRead.integer('Sold out', fallback: -1), -1);
      expect(JsonRead.integer(null, fallback: -1), -1);
    });
  });

  group('integerOrNull', () {
    test('reads the same shapes as integer', () {
      expect(JsonRead.integerOrNull(5), 5);
      expect(JsonRead.integerOrNull('5'), 5);
      expect(JsonRead.integerOrNull(5.4), 5);
    });

    test('returns null when nothing numeric is present', () {
      expect(JsonRead.integerOrNull('Sold out'), isNull);
      expect(JsonRead.integerOrNull(null), isNull);
    });
  });

  group('decimal', () {
    test('reads doubles, ints and numeric strings', () {
      expect(JsonRead.decimal(1.5), 1.5);
      expect(JsonRead.decimal(2), 2.0);
      expect(JsonRead.decimal('2.25'), 2.25);
    });

    test('falls back for unparsable input', () {
      expect(JsonRead.decimal('x', fallback: 9), 9);
      expect(JsonRead.decimalOrNull('x'), isNull);
    });
  });

  group('boolean', () {
    test('reads native booleans and numbers', () {
      expect(JsonRead.boolean(true), isTrue);
      expect(JsonRead.boolean(1), isTrue);
      expect(JsonRead.boolean(0), isFalse);
    });

    test('reads the string forms a panel may send', () {
      expect(JsonRead.boolean('true'), isTrue);
      expect(JsonRead.boolean(' 1 '), isTrue);
      expect(JsonRead.boolean('false'), isFalse);
      expect(JsonRead.boolean('0'), isFalse);
      expect(JsonRead.boolean(''), isFalse);
    });

    test('falls back for an unrecognised string', () {
      expect(JsonRead.boolean('yes', fallback: true), isTrue);
      expect(JsonRead.boolean('yes'), isFalse);
    });

    test('booleanToInt rounds to 1 and 0', () {
      expect(JsonRead.booleanToInt(true), 1);
      expect(JsonRead.booleanToInt(false), 0);
    });
  });

  group('timestamp', () {
    test('decodes unix seconds', () {
      final time = JsonRead.timestamp(1700000000);
      expect(time, isNotNull);
      expect(time!.millisecondsSinceEpoch, 1700000000 * 1000);
    });

    test('treats null, zero and negatives as unset', () {
      expect(JsonRead.timestamp(null), isNull);
      expect(JsonRead.timestamp(0), isNull);
      expect(JsonRead.timestamp(-1), isNull);
      expect(JsonRead.timestamp(''), isNull);
    });
  });

  group('stringList', () {
    test('keeps non-empty strings and drops the rest', () {
      final list = JsonRead.stringList(<Object?>['a', ' ', null, 3, 'b']);
      expect(list, <String>['a', '3', 'b']);
    });

    test('returns an empty list for a non-list value', () {
      expect(JsonRead.stringList('a'), isEmpty);
    });
  });

  group('isTextual', () {
    test('is true for a string that carries no number', () {
      expect(JsonRead.isTextual('Sold out'), isTrue);
    });

    test('is false for numbers, numeric strings and non-strings', () {
      expect(JsonRead.isTextual('12'), isFalse);
      expect(JsonRead.isTextual(12), isFalse);
      expect(JsonRead.isTextual(null), isFalse);
    });
  });
}
