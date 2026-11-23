import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// One request captured by [MockAdapter].
class RecordedRequest {
  RecordedRequest({
    required this.method,
    required this.uri,
    required this.headers,
    required this.body,
  });

  final String method;
  final Uri uri;
  final Map<String, dynamic> headers;
  final String body;

  /// Decoded JSON body, or `null` when the body was not JSON.
  Object? get jsonBody => body.isEmpty ? null : jsonDecode(body);

  String get path => uri.path;

  Map<String, String> get query => uri.queryParameters;

  @override
  String toString() => '$method $uri';
}

/// A `dio` adapter that answers from a queue instead of the network.
///
/// Requests are recorded in [requests] so a test can assert the exact path,
/// query, headers and body the SDK produced, and each reply is taken from
/// [replies] in order. Running out of replies, or a reply left unconsumed,
/// fails the assertion that follows.
class MockAdapter implements HttpClientAdapter {
  MockAdapter([List<MockReply> replies = const <MockReply>[]])
    : _replies = List<MockReply>.of(replies);

  final List<MockReply> _replies;
  final List<RecordedRequest> requests = <RecordedRequest>[];

  /// Queues one more reply. Used by tests that assert between calls.
  void enqueue(MockReply reply) => _replies.add(reply);

  /// Replies that were queued but never requested.
  int get pendingReplyCount => _replies.length;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final body = requestStream == null
        ? ''
        : await requestStream.map((chunk) => utf8.decode(chunk)).join();
    requests.add(
      RecordedRequest(
        method: options.method,
        uri: options.uri,
        headers: Map<String, dynamic>.of(options.headers),
        body: body,
      ),
    );
    if (_replies.isEmpty) {
      throw StateError(
        'MockAdapter has no reply queued for ${options.method} ${options.uri}',
      );
    }
    final reply = _replies.removeAt(0);
    return ResponseBody.fromString(
      reply.body,
      reply.statusCode,
      headers: <String, List<String>>{
        Headers.contentTypeHeader: <String>[Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// One canned response for [MockAdapter].
class MockReply {
  const MockReply(this.body, {this.statusCode = 200});

  /// JSON payload. A `String` is sent verbatim so a test can supply a body the
  /// SDK must reject.
  const MockReply.raw(this.body, {this.statusCode = 200});

  /// JSON shorthand for a trusted payload object.
  factory MockReply.json(Object? value, {int statusCode = 200}) =>
      MockReply(jsonEncode(value), statusCode: statusCode);

  final String body;
  final int statusCode;
}
