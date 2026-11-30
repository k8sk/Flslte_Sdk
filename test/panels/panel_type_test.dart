import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PanelType alias', () {
    test('xiaoV2board resolves to the v2board panel', () {
      // The fork keeps the V2Board name and contract, so a deployment that
      // writes it in its config must not be rejected.
      expect(PanelType.parse('xiaoV2board'), PanelType.v2board);
      expect(PanelType.parse('XiaoV2Board'), PanelType.v2board);
      expect(PanelType.parse('  xiaov2board  '), PanelType.v2board);
    });

    test('the canonical names still resolve to themselves', () {
      expect(PanelType.parse('xboard'), PanelType.xboard);
      expect(PanelType.parse('v2board'), PanelType.v2board);
    });

    test('an unknown panel is still rejected', () {
      expect(() => PanelType.parse('v3board'), throwsA(isA<ConfigException>()));
    });

    test('the alias changes no wire behaviour', () {
      // The resolved profile is the V2Board one, so paths and auth are shared.
      expect(PanelType.parse('xiaoV2Board').value, 'v2board');
      expect(PanelType.parse('xiaoV2Board') == PanelType.v2board, isTrue);
    });
  });
}
