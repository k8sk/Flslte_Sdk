/// Signature of the byte fetcher: given a URL, return its raw bytes.
///
/// Supplied by the host (an HTTP client) or a test, so the validator never
/// depends on a transport.
typedef ConfigFetcher = Future<List<int>> Function(String url);
