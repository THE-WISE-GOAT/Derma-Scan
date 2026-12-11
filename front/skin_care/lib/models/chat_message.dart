class ChatMessage {
  final int? id;
  final int? scanId;
  final String role;
  final String content;
  final DateTime createdAt;

  const ChatMessage({
    this.id,
    this.scanId,
    required this.role,
    required this.content,
    required this.createdAt,
  });

  bool get isUser => role == 'user';

  factory ChatMessage.fromMap(Map<String, Object?> map) {
    return ChatMessage(
      id: map['id'] as int?,
      scanId: map['scan_id'] as int?,
      role: (map['role'] ?? 'assistant').toString(),
      content: (map['content'] ?? '').toString(),
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        (map['created_at'] as int?) ?? 0,
      ),
    );
  }

  Map<String, Object?> toMap() => {
        'scan_id': scanId,
        'role': role,
        'content': content,
        'created_at': createdAt.millisecondsSinceEpoch,
      };

  ChatMessage copyWith({int? id}) => ChatMessage(
        id: id ?? this.id,
        scanId: scanId,
        role: role,
        content: content,
        createdAt: createdAt,
      );
}
