enum QueueActionType { addNote, toggleLike }

class QueueAction {
  const QueueAction({
    required this.actionId,
    required this.entityId,
    required this.type,
    required this.payload,
    required this.attemptCount,
    required this.nextAttemptAt,
    required this.createdAt,
  });

  final String actionId;
  final String entityId;
  final QueueActionType type;
  final Map<String, dynamic> payload;
  final int attemptCount;
  final DateTime nextAttemptAt;
  final DateTime createdAt;

  QueueAction copyWith({
    String? actionId,
    String? entityId,
    QueueActionType? type,
    Map<String, dynamic>? payload,
    int? attemptCount,
    DateTime? nextAttemptAt,
    DateTime? createdAt,
  }) {
    return QueueAction(
      actionId: actionId ?? this.actionId,
      entityId: entityId ?? this.entityId,
      type: type ?? this.type,
      payload: payload ?? this.payload,
      attemptCount: attemptCount ?? this.attemptCount,
      nextAttemptAt: nextAttemptAt ?? this.nextAttemptAt,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'actionId': actionId,
      'entityId': entityId,
      'type': type.name,
      'payload': payload,
      'attemptCount': attemptCount,
      'nextAttemptAt': nextAttemptAt.toIso8601String(),
      'createdAt': createdAt.toIso8601String(),
    };
  }

  factory QueueAction.fromMap(Map<dynamic, dynamic> map) {
    return QueueAction(
      actionId: map['actionId'] as String,
      entityId: map['entityId'] as String,
      type: QueueActionType.values.byName(map['type'] as String),
      payload: Map<String, dynamic>.from(
        map['payload'] as Map? ?? <String, dynamic>{},
      ),
      attemptCount: map['attemptCount'] as int? ?? 0,
      nextAttemptAt: DateTime.parse(map['nextAttemptAt'] as String),
      createdAt: DateTime.parse(map['createdAt'] as String),
    );
  }
}
