/// Immutable description of one HTTP call.
///
/// Panel APIs build a request and hand it to `HttpClient`; no collaborator
/// touches Dio directly.
class HttpRequest {
  const HttpRequest({
    required this.path,
    this.method = 'GET',
    this.query,
    this.body,
  });

  const HttpRequest.get(this.path, {this.query}) : method = 'GET', body = null;

  const HttpRequest.post(this.path, {this.body, this.query}) : method = 'POST';

  final String path;
  final String method;
  final Map<String, dynamic>? query;
  final Object? body;

  bool get isGet => method == 'GET';
}
