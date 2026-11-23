import 'api_envelope.dart';

/// Decodes a raw response body into an [ApiEnvelope].
///
/// Each panel supplies its own implementation; the HTTP layer only knows this
/// interface. Implementations must never throw for a well-formed HTTP reply —
/// an unsuccessful business result is expressed through `isSuccess == false`.
abstract interface class EnvelopeParser {
  /// Decodes [body]. [body] is whatever the transport produced: usually a
  /// `Map`, but a plain string or list for a few endpoints.
  ApiEnvelope<Object?> parse(Object? body);

  /// Extracts an error message from a non-2xx [body] without requiring a
  /// successful envelope. Returns `null` when nothing usable is present.
  String? extractErrorMessage(Object? body);
}
