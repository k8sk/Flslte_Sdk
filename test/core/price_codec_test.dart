import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('toCents', () {
    test('treats a decimal amount as currency and scales by 100', () {
      expect(PriceCodec.toCents(19.9, PriceFormat.decimal), 1990);
      expect(PriceCodec.toCents('19.9', PriceFormat.decimal), 1990);
      expect(PriceCodec.toCents(18, PriceFormat.decimal), 1800);
    });

    test('treats a cents amount as already scaled', () {
      expect(PriceCodec.toCents(1990, PriceFormat.cents), 1990);
      expect(PriceCodec.toCents('1990', PriceFormat.cents), 1990);
    });

    test('rounds a fractional cent to the nearest integer', () {
      expect(PriceCodec.toCents(0.005, PriceFormat.decimal), 1);
      expect(PriceCodec.toCents(19.994, PriceFormat.decimal), 1999);
    });

    test('returns null when no number is present', () {
      expect(PriceCodec.toCents(null, PriceFormat.cents), isNull);
      expect(PriceCodec.toCents('Sold out', PriceFormat.cents), isNull);
      expect(PriceCodec.toCents(<Object>[], PriceFormat.decimal), isNull);
    });

    test('keeps zero distinct from absent', () {
      expect(PriceCodec.toCents(0, PriceFormat.cents), 0);
      expect(PriceCodec.toCents('0', PriceFormat.decimal), 0);
    });
  });

  group('fromCents', () {
    test('returns cents unchanged for the cents format', () {
      expect(PriceCodec.fromCents(1990, PriceFormat.cents), 1990);
    });

    test('divides back into currency for the decimal format', () {
      expect(PriceCodec.fromCents(1990, PriceFormat.decimal), 19.9);
    });
  });

  group('isPurchasable', () {
    test('requires a positive amount', () {
      expect(PriceCodec.isPurchasable(1), isTrue);
      expect(PriceCodec.isPurchasable(0), isFalse);
      expect(PriceCodec.isPurchasable(-1), isFalse);
      expect(PriceCodec.isPurchasable(null), isFalse);
    });
  });

  group('round trip', () {
    test('decimal survives a toCents/fromCents cycle', () {
      const format = PriceFormat.decimal;
      final cents = PriceCodec.toCents(19.9, format);
      expect(PriceCodec.fromCents(cents!, format), 19.9);
    });
  });
}
