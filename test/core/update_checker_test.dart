import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/config_fixture.dart';

AppVersion _v(String text) => AppVersion.tryParse(text)!;

Map<String, dynamic> _doc({
  String version = '1.5.0',
  int versionCode = 15,
  String? minimum,
  bool force = false,
  Map<String, dynamic>? platforms,
}) => <String, dynamic>{
  'version': version,
  'version_code': versionCode,
  'minimum_supported_version': ?minimum,
  'force_update': force,
  'release_notes': 'fixes',
  'platforms':
      platforms ??
      <String, dynamic>{
        'android': <String, dynamic>{
          'url': 'https://dl.test/app.apk',
          'sha256': sha256Hex(utf8Bytes('apk')),
        },
      },
};

void main() {
  const checker = UpdateChecker();

  group('parsing app_update.json', () {
    test('reads version, minimum and platforms', () {
      final info = AppUpdateInfo.tryFromJson(_doc(minimum: '1.2.0'))!;
      expect(info.version.raw, '1.5.0');
      expect(info.versionCode, 15);
      expect(info.minimumSupportedVersion!.raw, '1.2.0');
      expect(info.artifactFor('android')!.url, 'https://dl.test/app.apk');
    });

    test('returns null for an unreadable document', () {
      expect(AppUpdateInfo.tryFromJson(null), isNull);
      expect(AppUpdateInfo.tryFromJson(<String, dynamic>{}), isNull);
      expect(
        AppUpdateInfo.tryFromJson(<String, dynamic>{'version': 'nonsense'}),
        isNull,
      );
    });

    test('skips a platform entry without a url', () {
      final info = AppUpdateInfo.tryFromJson(
        _doc(
          platforms: <String, dynamic>{
            'android': <String, dynamic>{'sha256': 'abc'},
          },
        ),
      )!;
      expect(info.artifactFor('android'), isNull);
    });
  });

  group('decision', () {
    test('current build needs nothing', () {
      final decision = checker.evaluate(
        installed: _v('1.5.0'),
        info: AppUpdateInfo.tryFromJson(_doc()),
      );
      expect(decision.urgency, UpdateUrgency.none);
      expect(decision.requiresUpdate, isFalse);
    });

    test('a newer build is optional when the publisher says so', () {
      final decision = checker.evaluate(
        installed: _v('1.0.0'),
        info: AppUpdateInfo.tryFromJson(_doc()),
      );
      expect(decision.urgency, UpdateUrgency.optional);
      expect(decision.isForced, isFalse);
    });

    test('force_update makes it forced', () {
      final decision = checker.evaluate(
        installed: _v('1.0.0'),
        info: AppUpdateInfo.tryFromJson(_doc(force: true)),
      );
      expect(decision.urgency, UpdateUrgency.forced);
    });

    test('below minimum_supported_version is forced even without the flag', () {
      // A server that stopped accepting the old client must not be overridden
      // by its own "force_update: false".
      final decision = checker.evaluate(
        installed: _v('1.1.0'),
        info: AppUpdateInfo.tryFromJson(_doc(minimum: '1.2.0')),
      );
      expect(decision.urgency, UpdateUrgency.forced);
    });

    test('at or above the minimum is not forced by the minimum alone', () {
      final decision = checker.evaluate(
        installed: _v('1.2.0'),
        info: AppUpdateInfo.tryFromJson(_doc(minimum: '1.2.0')),
      );
      expect(decision.isForced, isFalse);
    });

    test(
      'an installed build ahead of the published one does not downgrade',
      () {
        final decision = checker.evaluate(
          installed: _v('2.0.0'),
          info: AppUpdateInfo.tryFromJson(_doc()),
        );
        expect(decision.urgency, UpdateUrgency.none);
      },
    );

    test('missing inputs never force an update', () {
      expect(
        checker.evaluate(installed: null, info: null).urgency,
        UpdateUrgency.none,
      );
      expect(
        checker.evaluate(installed: _v('1.0.0'), info: null).urgency,
        UpdateUrgency.none,
      );
    });
  });
}
