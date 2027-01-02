# Example

`offline_action_queue_example.dart` shows the full flow in one file:

1. Create a queue backed by a JSON file on disk.
2. Enqueue a `transaction.create` action with an idempotency key.
3. Call `process()` to sync it and print what is still pending.

Run it from the package root:

```sh
dart pub get
dart run example/offline_action_queue_example.dart
```

In a real app, replace the `print` in the handler with your API call, and
call `process()` on app start and whenever connectivity returns.
