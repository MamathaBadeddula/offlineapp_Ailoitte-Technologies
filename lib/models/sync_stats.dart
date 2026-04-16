class SyncStats {
  const SyncStats({
    required this.successCount,
    required this.failureCount,
    required this.pendingCount,
    required this.lastSyncAt,
    required this.events,
  });

  final int successCount;
  final int failureCount;
  final int pendingCount;
  final DateTime? lastSyncAt;
  final List<String> events;

  SyncStats copyWith({
    int? successCount,
    int? failureCount,
    int? pendingCount,
    DateTime? lastSyncAt,
    List<String>? events,
  }) {
    return SyncStats(
      successCount: successCount ?? this.successCount,
      failureCount: failureCount ?? this.failureCount,
      pendingCount: pendingCount ?? this.pendingCount,
      lastSyncAt: lastSyncAt ?? this.lastSyncAt,
      events: events ?? this.events,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'successCount': successCount,
      'failureCount': failureCount,
      'pendingCount': pendingCount,
      'lastSyncAt': lastSyncAt?.toIso8601String(),
      'events': events,
    };
  }

  factory SyncStats.fromMap(Map<dynamic, dynamic> map) {
    return SyncStats(
      successCount: map['successCount'] as int? ?? 0,
      failureCount: map['failureCount'] as int? ?? 0,
      pendingCount: map['pendingCount'] as int? ?? 0,
      lastSyncAt: map['lastSyncAt'] == null
          ? null
          : DateTime.parse(map['lastSyncAt'] as String),
      events: List<String>.from(map['events'] as List? ?? <String>[]),
    );
  }

  static SyncStats empty() => const SyncStats(
        successCount: 0,
        failureCount: 0,
        pendingCount: 0,
        lastSyncAt: null,
        events: <String>[],
      );
}
