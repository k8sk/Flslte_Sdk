/// Runs [tasks] with at most [limit] in flight at once.
///
/// A probe sweep must not open one socket per endpoint on every tick, so the
/// resolver funnels probes through this. Results keep the input order, which
/// keeps a sweep deterministic for tests.
Future<List<T>> runLimited<T>(
  List<Future<T> Function()> tasks,
  int limit,
) async {
  final results = List<T?>.filled(tasks.length, null);
  var next = 0;

  Future<void> worker() async {
    while (true) {
      final index = next;
      if (index >= tasks.length) {
        return;
      }
      next = index + 1;
      results[index] = await tasks[index]();
    }
  }

  // A non-positive limit would start no worker, leave every slot null, and let
  // a sweep interpret that as "all probes were cancelled".
  final effectiveLimit = limit < 1 ? 1 : limit;
  final workerCount = effectiveLimit < tasks.length
      ? effectiveLimit
      : tasks.length;
  await Future.wait(<Future<void>>[
    for (var i = 0; i < workerCount; i++) worker(),
  ]);
  return results.cast<T>();
}
