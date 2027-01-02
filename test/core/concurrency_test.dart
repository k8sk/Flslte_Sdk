import 'package:flslte_sdk/src/core/network/concurrency.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('runLimited', () {
    test('preserves input order', () async {
      final tasks = <Future<int> Function()>[
        () async => 1,
        () async => 2,
        () async => 3,
        () async => 4,
      ];

      expect(await runLimited(tasks, 2), <int>[1, 2, 3, 4]);
    });

    test('never runs more than the limit at once', () async {
      var active = 0;
      var peak = 0;
      final tasks = <Future<void> Function()>[
        for (var i = 0; i < 8; i++)
          () async {
            active++;
            peak = active > peak ? active : peak;
            await Future<void>.delayed(const Duration(milliseconds: 5));
            active--;
          },
      ];

      await runLimited(tasks, 3);

      expect(peak, lessThanOrEqualTo(3));
    });

    test('a non-positive limit still runs every task', () async {
      var ran = 0;
      final tasks = <Future<int> Function()>[
        for (var i = 0; i < 3; i++)
          () async {
            ran++;
            return i;
          },
      ];

      expect(await runLimited(tasks, 0), <int>[0, 1, 2]);
      expect(ran, 3);
    });
  });
}
