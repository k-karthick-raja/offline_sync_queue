import 'queue_store.dart';
import 'retry_policy.dart';
import 'sync_action.dart';

/// Sends one action to your backend. Throw to signal a failure worth
/// retrying; return normally when the action is safely stored remotely.
typedef ActionHandler = Future<void> Function(SyncAction action);

/// What one [OfflineActionQueue.process] run did.
class ProcessResult {
  const ProcessResult({
    required this.succeeded,
    required this.failed,
    required this.deadLettered,
  });

  /// Actions that synced successfully in this run.
  final int succeeded;

  /// Failed but still pending for a later retry.
  final int failed;

  /// Failed for the last time and moved to the dead-letter list.
  final int deadLettered;
}

/// A FIFO queue for writes made while offline.
///
/// Enqueue first, process when online. Actions are saved to the [store]
/// before [enqueue] returns, so they survive an app restart. Processing
/// runs in enqueue order; a failure schedules a retry with backoff and
/// stops the run, so newer actions never overtake a stuck older one.
class OfflineActionQueue {
  OfflineActionQueue({
    required this.store,
    required this.handler,
    this.retryPolicy = const RetryPolicy(),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  /// Where queued actions are persisted between restarts.
  final QueueStore store;

  /// Sends one action to your backend; throw to retry it later.
  final ActionHandler handler;

  /// Backoff and max-attempt settings for failed actions.
  final RetryPolicy retryPolicy;
  final DateTime Function() _clock;

  List<SyncAction>? _actions;
  int _counter = 0;
  bool _processing = false;

  Future<List<SyncAction>> _load() async {
    return _actions ??= await store.load();
  }

  Future<void> _save() => store.save(_actions!);

  /// Adds an action and persists it before returning.
  ///
  /// Pass your own [id] to make enqueue idempotent: if an action with
  /// that id is already queued, it is returned unchanged.
  Future<SyncAction> enqueue(
    String type,
    Map<String, Object?> payload, {
    String? id,
  }) async {
    final actions = await _load();
    if (id != null) {
      for (final existing in actions) {
        if (existing.id == id) return existing;
      }
    }
    final now = _clock();
    final action = SyncAction(
      id: id ?? '${now.microsecondsSinceEpoch}-${_counter++}',
      type: type,
      payload: payload,
      createdAt: now,
    );
    actions.add(action);
    await _save();
    return action;
  }

  /// Actions still waiting to sync, oldest first.
  Future<List<SyncAction>> pending() async {
    final actions = await _load();
    return [
      for (final action in actions)
        if (action.status == SyncActionStatus.pending) action,
    ];
  }

  /// Actions that used up all attempts. They stay stored until retried
  /// with [retryDeadLetters] or removed with [clear].
  Future<List<SyncAction>> deadLetters() async {
    final actions = await _load();
    return [
      for (final action in actions)
        if (action.status == SyncActionStatus.dead) action,
    ];
  }

  /// Tries every due action in order. Call this on app start, when
  /// connectivity returns, or from a timer.
  Future<ProcessResult> process() async {
    if (_processing) {
      return const ProcessResult(succeeded: 0, failed: 0, deadLettered: 0);
    }
    _processing = true;
    var succeeded = 0;
    var failed = 0;
    var deadLettered = 0;
    try {
      final actions = await _load();
      while (true) {
        final index = actions.indexWhere(
          (action) => action.status == SyncActionStatus.pending,
        );
        if (index == -1) break;
        final action = actions[index];
        if (!action.isDue(_clock())) break;
        try {
          await handler(action);
          actions.removeAt(index);
          succeeded++;
          await _save();
        } catch (error) {
          final attempts = action.attempts + 1;
          if (attempts >= retryPolicy.maxAttempts) {
            actions[index] = action.copyWith(
              attempts: attempts,
              lastError: error.toString(),
              status: SyncActionStatus.dead,
              clearNextRetryAt: true,
            );
            deadLettered++;
          } else {
            actions[index] = action.copyWith(
              attempts: attempts,
              lastError: error.toString(),
              nextRetryAt:
                  _clock().add(retryPolicy.delayForAttempt(attempts)),
            );
            failed++;
          }
          await _save();
          break;
        }
      }
    } finally {
      _processing = false;
    }
    return ProcessResult(
      succeeded: succeeded,
      failed: failed,
      deadLettered: deadLettered,
    );
  }

  /// Puts every dead-letter action back to pending with attempts reset.
  Future<void> retryDeadLetters() async {
    final actions = await _load();
    for (var i = 0; i < actions.length; i++) {
      final action = actions[i];
      if (action.status == SyncActionStatus.dead) {
        actions[i] = action.copyWith(
          attempts: 0,
          status: SyncActionStatus.pending,
          clearNextRetryAt: true,
        );
      }
    }
    await _save();
  }

  /// Removes every queued and dead-letter action.
  Future<void> clear() async {
    _actions = [];
    await store.clear();
  }
}
