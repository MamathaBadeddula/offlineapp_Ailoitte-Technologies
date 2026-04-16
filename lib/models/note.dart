class Note {
  const Note({
    required this.id,
    required this.text,
    required this.liked,
    required this.updatedAt,
    required this.version,
  });

  final String id;
  final String text;
  final bool liked;
  final DateTime updatedAt;
  final int version;

  Note copyWith({
    String? id,
    String? text,
    bool? liked,
    DateTime? updatedAt,
    int? version,
  }) {
    return Note(
      id: id ?? this.id,
      text: text ?? this.text,
      liked: liked ?? this.liked,
      updatedAt: updatedAt ?? this.updatedAt,
      version: version ?? this.version,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'text': text,
      'liked': liked,
      'updatedAt': updatedAt.toIso8601String(),
      'version': version,
    };
  }

  factory Note.fromMap(Map<dynamic, dynamic> map) {
    return Note(
      id: map['id'] as String,
      text: map['text'] as String,
      liked: map['liked'] as bool? ?? false,
      updatedAt: DateTime.parse(map['updatedAt'] as String),
      version: map['version'] as int? ?? 1,
    );
  }
}
