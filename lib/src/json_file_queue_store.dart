import 'dart:convert';
import 'dart:io';

import 'queue_store.dart';
import 'sync_action.dart';

/// Persists the queue as JSON in a single file.
///
/// Writes go to a temporary file first and are then renamed over the
/// target, so a crash mid-write cannot leave a half-written queue.
/// Not available on the web; implement [QueueStore] there instead.
class JsonFileQueueStore implements QueueStore {
  /// Creates a store that keeps the queue in [file] as JSON.
  JsonFileQueueStore(this.file);

  /// File the queue is persisted to.
  final File file;

  @override
  Future<List<SyncAction>> load() async {
    if (!await file.exists()) return [];
    final text = await file.readAsString();
    if (text.trim().isEmpty) return [];
    final decoded = jsonDecode(text) as List;
    return [
      for (final item in decoded)
        SyncAction.fromJson(Map<String, Object?>.from(item as Map)),
    ];
  }

  @override
  Future<void> save(List<SyncAction> actions) async {
    await file.parent.create(recursive: true);
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(
      jsonEncode([for (final action in actions) action.toJson()]),
      flush: true,
    );
    await temp.rename(file.path);
  }

  @override
  Future<void> clear() async {
    if (await file.exists()) await file.delete();
  }
}
