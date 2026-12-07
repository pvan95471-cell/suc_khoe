/// Mô hình Tin nhắn Trò chuyện với Trợ lý AI (AI Chat Message)
/// Tương thích với Cloud Firestore: users/{uid}/ai_conversations/{convId}/messages/{msgId}
class AiChatMessage {
  final String id;
  final String conversationId;
  final String role; // 'user' hoặc 'model'
  final String content;
  final DateTime timestamp;

  AiChatMessage({
    required this.id,
    required this.conversationId,
    required this.role,
    required this.content,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();

  bool get isUser => role == 'user';

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'conversation_id': conversationId,
      'role': role,
      'content': content,
      'timestamp': timestamp.toIso8601String(),
    };
  }

  factory AiChatMessage.fromMap(Map<String, dynamic> map, {String? docId}) {
    return AiChatMessage(
      id: docId ?? (map['id'] as String? ?? DateTime.now().millisecondsSinceEpoch.toString()),
      conversationId: map['conversation_id'] as String? ?? 'default',
      role: map['role'] as String? ?? 'model',
      content: map['content'] as String? ?? '',
      timestamp: map['timestamp'] != null
          ? DateTime.tryParse(map['timestamp'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}

/// Mô hình Phiên hội thoại với Trợ lý AI (AI Conversation Session)
/// users/{uid}/ai_conversations/{conversationId}
class AiConversation {
  final String id;
  final String title;
  final DateTime createdAt;
  final DateTime updatedAt;

  AiConversation({
    required this.id,
    required this.title,
    DateTime? createdAt,
    DateTime? updatedAt,
  })  : createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now();

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  factory AiConversation.fromMap(Map<String, dynamic> map, {String? docId}) {
    return AiConversation(
      id: docId ?? (map['id'] as String? ?? 'conv_${DateTime.now().millisecondsSinceEpoch}'),
      title: map['title'] as String? ?? 'Cuộc trò chuyện sức khỏe',
      createdAt: map['created_at'] != null
          ? DateTime.tryParse(map['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      updatedAt: map['updated_at'] != null
          ? DateTime.tryParse(map['updated_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}
