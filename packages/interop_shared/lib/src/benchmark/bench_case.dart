/// One kind of call to measure. Each run performs exactly one call.
class BenchCase {
  const BenchCase({
    required this.id,
    required this.iterations,
    required this.run,
    this.verify,
  });

  /// The API method, for example `getGreeting`.
  final String id;

  /// Measured calls per round, before the runner's scale is applied.
  final int iterations;

  /// Makes one call; timed until the Future completes.
  final Future<void> Function() run;

  /// Checks the call once before measuring. Throws if it does not work.
  final Future<void> Function()? verify;
}
