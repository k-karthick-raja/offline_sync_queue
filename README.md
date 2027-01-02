# offline_action_queue

A small offline-first action queue for Dart and Flutter. Queue writes while
the device is offline, keep them safely on disk, and retry with backoff when
the connection is back.

Pure Dart, no dependencies. It does not detect connectivity or talk to your
server — your app decides when to process the queue and how each action is
sent. That keeps the package simple and easy to test.

## Features

- Persist actions before `enqueue` returns, so they survive restarts
- FIFO processing with exponential backoff and a dead-letter list
- Idempotent enqueue with your own action id
- Pluggable storage: JSON file, in-memory, or your own `QueueStore`
- Pure Dart, zero dependencies — works in Flutter and plain Dart

## Getting started

Add the package to your `pubspec.yaml`:

```yaml
dependencies:
  offline_action_queue: ^0.1.0
```

## Use

```dart
import 'dart:io';

import 'package:offline_action_queue/io.dart';
import 'package:offline_action_queue/offline_action_queue.dart';

final queue = OfflineActionQueue(
  store: JsonFileQueueStore(File('queue.json')),
  handler: (action) async {
    // Send the action to your backend here.
    // Throw if it fails, and the queue will retry with backoff.
    await api.createTransaction(action.payload);
  },
);

// Works online or offline: the action is saved locally first.
await queue.enqueue(
  'transaction.create',
  {'amount': 499, 'category': 'groceries'},
  id: 'txn-1', // optional idempotency key
);

// Call this on app start and whenever connectivity returns.
await queue.process();
```

In a Flutter app, put the queue file in your app documents directory
(for example with `path_provider`).

## How it behaves

- **Saved before it returns.** `enqueue` persists the action first, so it
  survives an app restart or crash.
- **Order is kept.** Actions process oldest first. A failure stops the run,
  so a newer action never overtakes a stuck older one.
- **Retries back off.** Failed actions wait longer between attempts
  (2s, 4s, 8s, ... by default) instead of hammering the server.
- **Nothing is silently lost.** After the maximum attempts an action moves
  to the dead-letter list, where you can inspect it and retry it later with
  `retryDeadLetters()`.
- **Idempotent enqueue.** Pass your own `id` and enqueueing the same action
  twice keeps only the first copy.

## Storage

| Store | Import | Use |
| --- | --- | --- |
| `JsonFileQueueStore` | `package:offline_action_queue/io.dart` | Disk persistence on mobile and desktop |
| `InMemoryQueueStore` | `package:offline_action_queue/offline_action_queue.dart` | Tests and previews |
| Your own `QueueStore` | — | SQLite, Hive, shared preferences, web storage |

## Roadmap

- Connectivity helper for Flutter apps
- Priority lanes
- Shared-preferences store for small queues

## Additional information

Issues and feature requests are welcome on the
[GitHub repository](https://github.com/k-karthick-raja/offline_sync_queue/issues).
The package does not detect connectivity and does not talk to your server;
your app decides when to call `process()` and how each action is sent.

## License

MIT
