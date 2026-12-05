import '../network/retry_safety.dart';

/// Immutable description of one HTTP call.
///
/// Panel APIs build a request and hand it to `HttpClient`; no collaborator
/// touches Dio directly.
///
/// [retrySafety] travels with the request because a resend decision belongs to
/// the endpoint, not the verb: `resetSecurity` and `inviteSave` are GETs that
/// change state and must never be replayed.
class HttpRequest {
  HttpRequest({
    required this.path,
    this.method = 'GET',
    this.query,
    this.body,
    RetrySafety? retrySafety,
  }) : retrySafety = retrySafety ?? RetrySafety.unknown;

  HttpRequest.get(this.path, {this.query, RetrySafety? retrySafety})
    : method = 'GET',
      body = null,
      retrySafety = retrySafety ?? RetrySafety.safe;

  HttpRequest.post(this.path, {this.body, this.query, RetrySafety? retrySafety})
    : method = 'POST',
      retrySafety = retrySafety ?? RetrySafety.never;

  final String path;
  final String method;
  final Map<String, dynamic>? query;
  final Object? body;

  /// Whether a failed send may be retried; defaults to fail-closed.
  final RetrySafety retrySafety;

  bool get isGet => method == 'GET';
}
