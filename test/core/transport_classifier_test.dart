import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('TransportClassifier.classify', () {
    test('network and timeout faults count against the endpoint', () {
      expect(
        TransportClassifier.classify(const NetworkException('x')),
        ProbeVerdict.transportFault,
      );
      expect(
        TransportClassifier.classify(const RequestTimeoutException('x')),
        ProbeVerdict.transportFault,
      );
    });

    test('a certificate error isolates the endpoint', () {
      expect(
        TransportClassifier.classify(const CertificateException('x')),
        ProbeVerdict.certificateError,
      );
    });

    test('a gateway status degrades the endpoint', () {
      for (final status in <int>[502, 503, 504]) {
        expect(
          TransportClassifier.classify(
            ApiException('down', statusCode: status),
          ),
          ProbeVerdict.degraded,
          reason: '$status blames the node',
        );
      }
    });

    test('a plain 500 does not, because panels use it for business errors', () {
      // V2Board reports every business failure through HTTP 500; retrying or
      // failing over on one would be wrong.
      expect(
        TransportClassifier.classify(
          const ApiException('bad coupon', statusCode: 500),
        ),
        ProbeVerdict.neutral,
      );
    });

    test('auth and validation failures never move the endpoint', () {
      expect(
        TransportClassifier.classify(
          const AuthException('nope', statusCode: 401),
        ),
        ProbeVerdict.neutral,
      );
      expect(
        TransportClassifier.classify(
          const ApiException('bad', statusCode: 422),
        ),
        ProbeVerdict.neutral,
      );
      expect(
        TransportClassifier.classify(
          const ApiException('slow down', statusCode: 429),
        ),
        ProbeVerdict.neutral,
      );
    });

    test('a cancellation is neutral', () {
      expect(
        TransportClassifier.classify(const RequestCancelledException('x')),
        ProbeVerdict.neutral,
      );
    });
  });

  group('TransportClassifier.isEndpointFault', () {
    test('true only for faults another endpoint could survive', () {
      expect(
        TransportClassifier.isEndpointFault(const NetworkException('x')),
        isTrue,
      );
      expect(
        TransportClassifier.isEndpointFault(
          const ApiException('x', statusCode: 502),
        ),
        isTrue,
      );
      expect(
        TransportClassifier.isEndpointFault(
          const ApiException('x', statusCode: 500),
        ),
        isFalse,
        reason: 'a business 500 is not fixed by resending elsewhere',
      );
      expect(
        TransportClassifier.isEndpointFault(
          const AuthException('x', statusCode: 401),
        ),
        isFalse,
      );
      expect(
        TransportClassifier.isEndpointFault(const CertificateException('x')),
        isFalse,
        reason: 'a bad certificate is not fixed by another endpoint',
      );
    });
  });
}
