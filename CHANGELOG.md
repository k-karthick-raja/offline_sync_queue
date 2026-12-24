## 0.1.0

- First release.
- FIFO action queue with enqueue and ordered processing.
- Retry with exponential backoff and a dead-letter list after max attempts.
- Pluggable storage: in-memory store, plus a JSON file store for disk persistence.
