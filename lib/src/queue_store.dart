import 'sync_action.dart';

/// Where queued actions are kept between app restarts.
///
/// Implement this over the storage your app already uses, or use one of
/// the built-in stores.
abstract interface class QueueStore {
  /// Reads every stored action, oldest first.
  Future<List<SyncAction>> load();

  /// Replaces the stored actions with [actions].
  Future<void> save(List<SyncAction> actions);

  /// Deletes every stored action.
  Future<void> clear();
}

/// Keeps actions in memory only. Good for tests and previews.
class InMemoryQueueStore implements QueueStore {
  InMemoryQueueStore([List<SyncAction>? initial])
      : _actions = List.of(initial ?? const []);

  List<SyncAction> _actions;

  @override
  Future<List<SyncAction>> load() async => List.of(_actions);

  @override
  Future<void> save(List<SyncAction> actions) async {
    _actions = List.of(actions);
  }

  @override
  Future<void> clear() async {
    _actions = [];
  }
}
