import 'dart:io';

import 'package:offline_action_queue/io.dart';
import 'package:offline_action_queue/offline_action_queue.dart';

Future<void> main() async {
  final queue = OfflineActionQueue(
    store: JsonFileQueueStore(File('queue.json')),
    handler: (action) async {
      // Send the action to your backend here.
      // Throw if it fails, and the queue will retry with backoff.
      print('Syncing ${action.type}: ${action.payload}');
    },
  );

  // Works online or offline: the action is saved locally first.
  await queue.enqueue(
    'transaction.create',
    {'amount': 499, 'category': 'groceries'},
    id: 'txn-1',
  );

  // Call this on app start and whenever connectivity returns.
  final result = await queue.process();
  print('Synced ${result.succeeded}, still pending: '
      '${(await queue.pending()).length}');
}
