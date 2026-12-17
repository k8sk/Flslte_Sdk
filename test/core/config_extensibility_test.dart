import 'dart:convert';

import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

/// The remote config must carry app-defined documents, not only the ones the
/// SDK reads itself. A deployment adds a file by naming it in `index.json`;
/// neither the manifest nor the validator keeps a list of known names.
void main() {
  group('an unknown file name survives the manifest', () {
    test('a manifest may describe any file name', () {
      // The shape a publisher writes for a feature this SDK has never heard of:
      // a support block, an experiment flag, anything.
      final manifest = ConfigManifest.tryParse(
        utf8.encode(
          jsonEncode({
            'generation': 7,
            'files': {
              'panels.json': {
                'version': 1,
                'sha256': 'a' * 64,
                'required': true,
              },
              'app_update.json': {
                'version': 1,
                'sha256': 'b' * 64,
                'required': false,
              },
              'support.json': {
                'version': 1,
                'sha256': 'c' * 64,
                'required': false,
              },
            },
          }),
        ),
      );

      expect(manifest, isNotNull);
      expect(
        manifest!.files.keys,
        containsAll(<String>['panels.json', 'app_update.json', 'support.json']),
        reason: 'an app-defined document needs no entry in the SDK',
      );
    });

    test(
      'a required flag decides whether a missing file rejects the snapshot',
      () {
        final manifest = ConfigManifest.tryParse(
          utf8.encode(
            jsonEncode({
              'generation': 1,
              'files': {
                'panels.json': {
                  'version': 1,
                  'sha256': 'a' * 64,
                  'required': true,
                },
                'support.json': {
                  'version': 1,
                  'sha256': 'c' * 64,
                  'required': false,
                },
              },
            }),
          ),
        );

        expect(manifest!.files['panels.json']!.required, isTrue);
        expect(
          manifest.files['support.json']!.required,
          isFalse,
          reason:
              'a feature document may be optional while the core one is not',
        );
      },
    );
  });

  group('panels.json tolerates fields it does not read', () {
    test('an unknown top-level and endpoint field is ignored, not fatal', () {
      final config = PanelsConfig.tryFromJson({
        'cluster_id': 'main',
        'panel_type': 'xboard',
        // A deployment may add its own switches; the parser reads what it
        // knows and leaves the rest alone.
        'support_telegram': '@flslte_support',
        'endpoints': [
          {
            'id': 'a',
            'base_url': 'https://api-a.example.com',
            'priority': 1,
            'region': 'hk',
          },
        ],
      });

      expect(config, isNotNull);
      expect(config!.isUsable, isTrue);
      expect(config.endpoints.single.id, 'a');
      expect(
        config.rejected,
        isEmpty,
        reason: 'an unknown field is not a malformed endpoint',
      );
    });

    test(
      'a disabled or cleartext endpoint is recorded rather than dropped',
      () {
        final config = PanelsConfig.tryFromJson({
          'endpoints': [
            {
              'id': 'off',
              'base_url': 'https://a.example.com',
              'enabled': false,
            },
            {'id': 'clear', 'base_url': 'http://b.example.com'},
          ],
        });

        expect(config!.endpoints, isEmpty);
        expect(config.rejected['off'], 'disabled');
        expect(config.rejected['clear'], 'cleartext http is not permitted');
      },
    );
  });
}
