import 'dart:io';

import 'package:offline_action_queue/io.dart';
import 'package:offline_action_queue/offline_action_queue.dart';
import 'package:test/test.dart';

void main() {
  group('OfflineActionQueue', () {
    test('processes actions in enqueue order and removes them', () async {
      final sent = <String>[];
      final queue = OfflineActionQueue(
        store: InMemoryQueueStore(),
        handler: (action) async => sent.add(action.type),
      );

      await queue.enqueue('transaction.create', {'amount': 100});
      await queue.enqueue('transaction.create', {'amount': 200});
      final result = await queue.process();

      expect(sent, ['transaction.create', 'transaction.create']);
      expect(result.succeeded, 2);
      expect(await queue.pending(), isEmpty);
    });

    test('enqueue with a repeated id keeps only the first copy', () async {
      final queue = OfflineActionQueue(
        store: InMemoryQueueStore(),
        handler: (_) async {},
      );

      await queue.enqueue('note.create', {'text': 'a'}, id: 'note-1');
      await queue.enqueue('note.create', {'text': 'b'}, id: 'note-1');

      final pending = await queue.pending();
      expect(pending, hasLength(1));
      expect(pending.single.payload['text'], 'a');
    });

    test('a failure stops the run and schedules a backoff retry', () async {
      var now = DateTime(2026, 12, 24, 10);
      var calls = 0;
      final queue = OfflineActionQueue(
        store: InMemoryQueueStore(),
        clock: () => now,
        handler: (_) async {
          calls++;
          throw StateError('offline');
        },
      );

      await queue.enqueue('a', {});
      await queue.enqueue('b', {});
      final first = await queue.process();

      expect(first.failed, 1);
      expect(calls, 1, reason: 'newer actions must not overtake');
      expect((await queue.pending()).first.attempts, 1);

      // Not due yet, so processing again does nothing.
      await queue.process();
      expect(calls, 1);

      // After the backoff delay it is tried again.
      now = now.add(const Duration(seconds: 3));
      await queue.process();
      expect(calls, 2);
    });

    test('actions move to dead letters after max attempts', () async {
      var now = DateTime(2026, 12, 24, 10);
      final queue = OfflineActionQueue(
        store: InMemoryQueueStore(),
        clock: () => now,
        retryPolicy: const RetryPolicy(
          maxAttempts: 2,
          initialDelay: Duration(seconds: 1),
        ),
        handler: (_) async => throw StateError('server down'),
      );

      await queue.enqueue('a', {});
      await queue.process();
      now = now.add(const Duration(seconds: 2));
      final result = await queue.process();

      expect(result.deadLettered, 1);
      expect(await queue.pending(), isEmpty);
      expect(await queue.deadLetters(), hasLength(1));

      await queue.retryDeadLetters();
      expect(await queue.pending(), hasLength(1));
      expect((await queue.pending()).single.attempts, 0);
    });
  });

  group('RetryPolicy', () {
    test('delay doubles each attempt and is capped', () {
      const policy = RetryPolicy(
        initialDelay: Duration(seconds: 2),
        maxDelay: Duration(seconds: 10),
      );

      expect(policy.delayForAttempt(1), const Duration(seconds: 2));
      expect(policy.delayForAttempt(2), const Duration(seconds: 4));
      expect(policy.delayForAttempt(3), const Duration(seconds: 8));
      expect(policy.delayForAttempt(4), const Duration(seconds: 10));
    });
  });

  group('JsonFileQueueStore', () {
    test('actions survive a reload from disk', () async {
      final dir = await Directory.systemTemp.createTemp('queue_test');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/queue.json');

      final queue = OfflineActionQueue(
        store: JsonFileQueueStore(file),
        handler: (_) async {},
      );
      await queue.enqueue(
        'transaction.create',
        {'amount': 499, 'category': 'groceries'},
        id: 'txn-1',
      );

      final reloaded = OfflineActionQueue(
        store: JsonFileQueueStore(file),
        handler: (_) async {},
      );
      final pending = await reloaded.pending();

      expect(pending, hasLength(1));
      expect(pending.single.id, 'txn-1');
      expect(pending.single.payload['amount'], 499);
    });
  });
}
