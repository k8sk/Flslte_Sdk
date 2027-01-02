import 'package:flslte_sdk/src/core/config/http_config.dart';
import 'package:flslte_sdk/src/core/config/log_config.dart';
import 'package:flslte_sdk/src/core/http/interceptors/body_interceptor.dart';
import 'package:flslte_sdk/src/core/logging/sdk_logger.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final interceptor = BodyInterceptor(
    httpConfig: const HttpConfig(
      obfuscationPrefix: 'MAGIC',
      enableAutoDeobfuscation: true,
    ),
    logger: SdkLogger(const LogConfig()),
  );

  group('deobfuscation marker', () {
    test('a leading marker is stripped', () {
      expect(interceptor.decode('MAGIC{"a":1}'), <String, dynamic>{'a': 1});
    });

    test('the same text inside a value survives', () {
      expect(interceptor.decode('{"a":"MAGIC"}'), <String, dynamic>{
        'a': 'MAGIC',
      });
    });

    test('a body without the marker is untouched', () {
      expect(interceptor.decode('{"a":2}'), <String, dynamic>{'a': 2});
    });
  });
}
