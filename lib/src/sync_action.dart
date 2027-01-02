/// Whether an action is still waiting to sync or has given up.
enum SyncActionStatus { pending, dead }

/// One queued write, for example "create transaction" with its data.
///
/// The [id] doubles as an idempotency key: enqueueing the same id twice
/// keeps only the first copy, and a server can use it to ignore repeats.
class SyncAction {
  const SyncAction({
    required this.id,
    required this.type,
    required this.payload,
    required this.createdAt,
    this.attempts = 0,
    this.nextRetryAt,
    this.lastError,
    this.status = SyncActionStatus.pending,
  });

  /// Unique id, also used as the idempotency key.
  final String id;

  /// What the action is, for example `transaction.create`.
  final String type;

  /// JSON-safe data for the action.
  final Map<String, Object?> payload;

  /// When the action was enqueued.
  final DateTime createdAt;

  /// How many times processing has failed so far.
  final int attempts;

  /// Earliest time the action may be tried again. Null means due now.
  final DateTime? nextRetryAt;

  /// Error from the most recent failed attempt, if any.
  final String? lastError;

  /// Whether the action is pending or in the dead-letter list.
  final SyncActionStatus status;

  /// True when the action is pending and its retry time has arrived.
  bool isDue(DateTime now) =>
      status == SyncActionStatus.pending &&
      (nextRetryAt == null || !nextRetryAt!.isAfter(now));

  /// Returns a copy with the given fields replaced.
  SyncAction copyWith({
    int? attempts,
    DateTime? nextRetryAt,
    String? lastError,
    SyncActionStatus? status,
    bool clearNextRetryAt = false,
  }) {
    return SyncAction(
      id: id,
      type: type,
      payload: payload,
      createdAt: createdAt,
      attempts: attempts ?? this.attempts,
      nextRetryAt: clearNextRetryAt ? null : (nextRetryAt ?? this.nextRetryAt),
      lastError: lastError ?? this.lastError,
      status: status ?? this.status,
    );
  }

  /// JSON form used by the built-in stores.
  Map<String, Object?> toJson() => {
        'id': id,
        'type': type,
        'payload': payload,
        'createdAt': createdAt.toIso8601String(),
        'attempts': attempts,
        'nextRetryAt': nextRetryAt?.toIso8601String(),
        'lastError': lastError,
        'status': status.name,
      };

  /// Restores an action saved with [toJson].
  factory SyncAction.fromJson(Map<String, Object?> json) {
    return SyncAction(
      id: json['id']! as String,
      type: json['type']! as String,
      payload: Map<String, Object?>.from(json['payload']! as Map),
      createdAt: DateTime.parse(json['createdAt']! as String),
      attempts: (json['attempts'] as num?)?.toInt() ?? 0,
      nextRetryAt: json['nextRetryAt'] == null
          ? null
          : DateTime.parse(json['nextRetryAt']! as String),
      lastError: json['lastError'] as String?,
      status: SyncActionStatus.values.firstWhere(
        (value) => value.name == json['status'],
        orElse: () => SyncActionStatus.pending,
      ),
    );
  }
}
