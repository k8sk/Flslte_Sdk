import 'package:flslte_sdk/flslte_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final base = DateTime.utc(2026, 11, 30, 12);

  group('endpoint-attributable failures', () {
    test('count toward opening the node', () {
      // Threshold is 3: two faults degrade, the third opens.
      final health = EndpointHealth();
      health.observe(ProbeVerdict.transportFault, base);
      health.observe(ProbeVerdict.transportFault, base);
      expect(health.state, EndpointState.degraded);
      expect(health.consecutiveFailures, 2);
      health.observe(ProbeVerdict.transportFault, base);
      expect(health.state, EndpointState.open);
      expect(health.openedAt, base);
    });

    test('a degraded node rejoins on the first good probe', () {
      final health = EndpointHealth();
      health.observe(ProbeVerdict.transportFault, base);
      health.observe(ProbeVerdict.healthy, base, latency: 40);
      expect(health.state, EndpointState.healthy);
      expect(health.consecutiveFailures, 0);
      expect(health.latencyMillis, 40);
    });

    test('a degraded node also rejoins on the first good probe', () {
      final health = EndpointHealth();
      health.observe(ProbeVerdict.degraded, base);
      health.observe(ProbeVerdict.healthy, base, latency: 40);
      expect(health.state, EndpointState.healthy);
      expect(health.consecutiveFailures, 0);
    });
  });

  group('classification', () {
    test('a 5xx degrades but does not open on the first fault', () {
      final health = EndpointHealth();
      health.observe(ProbeVerdict.degraded, base);
      expect(health.state, EndpointState.degraded);
      expect(health.consecutiveFailures, 1);
    });

    test('repeated 5xx count toward the threshold and then open', () {
      // Regression: a degraded verdict used to be recorded through the success
      // path, which reset the counter, so an endpoint that only ever 5xxed was
      // never taken out of rotation.
      final health = EndpointHealth();
      health.observe(ProbeVerdict.degraded, base);
      health.observe(ProbeVerdict.degraded, base);
      expect(health.consecutiveFailures, 2);
      expect(health.state, EndpointState.degraded);
      health.observe(ProbeVerdict.degraded, base);
      expect(health.state, EndpointState.open);
    });

    test('401/403 and other 4xx leave a healthy node untouched', () {
      final health = EndpointHealth();
      health.observe(ProbeVerdict.healthy, base, latency: 30);
      health.observe(ProbeVerdict.neutral, base);
      expect(health.state, EndpointState.healthy);
      expect(health.consecutiveFailures, 0);
    });

    test('a neutral result never strands an endpoint in checking', () {
      // Regression: a probe path that needs auth answers 401, which maps to
      // neutral. Leaving the state at `checking` ranked the node below every
      // healthy peer for the rest of the process. It must not be promoted to
      // healthy either — neutral says nothing about the node's health.
      final health = EndpointHealth(state: EndpointState.checking);
      health.observe(ProbeVerdict.neutral, base);
      expect(health.state, EndpointState.unknown);
      expect(health.state.isSelectable, isTrue);
    });

    test('a neutral result does not rescue a failed half-open trial', () {
      // A half-open probe that neither succeeds nor fails must not advance
      // recovery; the node stays out until a real success arrives.
      final health = EndpointHealth(state: EndpointState.halfOpen);
      health.observe(ProbeVerdict.neutral, base);
      expect(health.state, EndpointState.halfOpen);
    });

    test('a certificate error isolates the node', () {
      final health = EndpointHealth();
      health.observe(ProbeVerdict.healthy, base, latency: 30);
      health.observe(ProbeVerdict.certificateError, base);
      expect(health.state, EndpointState.unhealthy);
      expect(health.lastReason, 'certificate rejected');
    });
  });

  group('recovery threshold', () {
    test('an opened node needs the full recovery window', () {
      final health = EndpointHealth();
      for (var i = 0; i < NetworkConstants.failureThreshold; i++) {
        health.observe(ProbeVerdict.transportFault, base);
      }
      expect(health.state, EndpointState.open);

      health.observe(ProbeVerdict.healthy, base, latency: 20);
      expect(
        health.state,
        EndpointState.open,
        reason: 'one success must not reopen the node',
      );

      health.observe(ProbeVerdict.healthy, base, latency: 20);
      expect(health.state, EndpointState.healthy);
      expect(health.openedAt, isNull);
    });
  });

  group('cooldown', () {
    test('an open node is not trialled before the cooldown elapses', () {
      final health = EndpointHealth();
      for (var i = 0; i < NetworkConstants.failureThreshold; i++) {
        health.observe(ProbeVerdict.transportFault, base);
      }
      expect(health.readyForTrial(base), isFalse);
      final later = base.add(NetworkConstants.openCooldown);
      expect(health.readyForTrial(later), isTrue);
    });
  });

  group('latency average', () {
    test('uses the first sample as-is and then an EWMA', () {
      final health = EndpointHealth();
      health.observe(ProbeVerdict.healthy, base, latency: 100);
      expect(health.latencyMillis, 100);
      health.observe(ProbeVerdict.healthy, base, latency: 200);
      // 0.3 * 200 + 0.7 * 100 = 130
      expect(health.latencyMillis, 130);
    });
  });

  group('ProbePolicy', () {
    test('maps the status classes the spec distinguishes', () {
      expect(ProbePolicy.verdictFor(200), ProbeVerdict.healthy);
      expect(ProbePolicy.verdictFor(502), ProbeVerdict.degraded);
      expect(ProbePolicy.verdictFor(401), ProbeVerdict.neutral);
      expect(ProbePolicy.verdictFor(429), ProbeVerdict.neutral);
      expect(ProbePolicy.verdictFor(422), ProbeVerdict.neutral);
      expect(ProbePolicy.verdictFor(null), ProbeVerdict.transportFault);
    });
  });
}
