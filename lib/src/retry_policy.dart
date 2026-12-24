import 'dart:math';

/// How long to wait between attempts, and when to give up.
class RetryPolicy {
  const RetryPolicy({
    this.maxAttempts = 5,
    this.initialDelay = const Duration(seconds: 2),
    this.maxDelay = const Duration(minutes: 2),
    this.backoffMultiplier = 2,
  });

  /// Failed attempts allowed before an action moves to the dead-letter list.
  final int maxAttempts;
  final Duration initialDelay;
  final Duration maxDelay;
  final double backoffMultiplier;

  /// Delay before the next try after [attempts] failures (1-based).
  Duration delayForAttempt(int attempts) {
    final scaled =
        initialDelay.inMilliseconds * pow(backoffMultiplier, attempts - 1);
    final capped = min(scaled, maxDelay.inMilliseconds.toDouble());
    return Duration(milliseconds: capped.round());
  }
}
