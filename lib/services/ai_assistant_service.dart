import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/ai_daily_analysis.dart';
import '../models/ai_chat_message.dart';
import '../models/blood_pressure_record.dart';
import '../models/environment_data.dart';
import '../models/medical_profile.dart';
import '../models/sleep_data.dart';
import 'ai_service.dart';
import 'firebase_service.dart';

/// Dịch vụ Trợ lý AI Sức khỏe (AI Health Assistant Service)
/// Quản lý dữ liệu phân tích hằng ngày và lịch sử trò chuyện trực tiếp
/// Lưu trữ trên Cloud Firestore:
/// - users/{uid}/ai_daily_analysis/{date}
/// - users/{uid}/ai_conversations/{conversationId}
/// - users/{uid}/ai_conversations/{conversationId}/messages/{messageId}
/// Đồng thời có bộ nhớ đệm cục bộ Offline-first bằng SharedPreferences
class AiAssistantService {
  static final AiAssistantService _instance = AiAssistantService._internal();
  factory AiAssistantService() => _instance;
  AiAssistantService._internal();

  final AiService _aiService = AiService();
  final FirebaseService _firebaseService = FirebaseService();

  FirebaseFirestore? get _firestore {
    try {
      return FirebaseFirestore.instance;
    } catch (_) {
      return null;
    }
  }

  String get _currentUserId {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null && !user.isAnonymous) {
      return user.uid;
    }
    final email = _firebaseService.userEmail;
    if (email.isNotEmpty && email != 'Khách (Offline)') {
      return 'user_${email.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_')}';
    }
    return 'local_patient_user';
  }

  // ============================================================================
  // 1. PHÂN TÍCH SỨC KHỎE HẰNG NGÀY (DAILY HEALTH ANALYSIS)
  // ============================================================================

  /// Lấy hoặc tạo mới bản phân tích sức khỏe hôm nay
  /// Tránh gọi Gemini API nhiều lần nếu dữ liệu đo chưa thay đổi
  Future<AiDailyAnalysis> getOrGenerateDailyAnalysis({
    required BloodPressureRecord? todayRecord,
    required List<BloodPressureRecord> recentHistory,
    required EnvironmentData? envData,
    required SleepData? sleepData,
    required MedicalProfile profile,
    bool forceRefresh = false,
  }) async {
    final todayKey = DateFormat('yyyy-MM-dd').format(DateTime.now());

    // 1. Nếu không bắt buộc làm mới, kiểm tra dữ liệu đã lưu trong ngày
    if (!forceRefresh) {
      final cached = await getSavedDailyAnalysis(todayKey);
      if (cached != null) {
        // Kiểm tra xem dữ liệu có thay đổi đáng kể không
        if (todayRecord == null && cached.healthSnapshot.isEmpty) {
          return cached;
        }
        if (todayRecord != null && cached.healthSnapshot.isNotEmpty) {
          final cachedSys = cached.healthSnapshot['systolic'];
          final cachedDia = cached.healthSnapshot['diastolic'];
          final cachedPul = cached.healthSnapshot['heart_rate'];
          // Nếu các chỉ số huyết áp đo gần nhất trùng khớp -> dùng lại phân tích đã lưu
          if (cachedSys == todayRecord.systolic &&
              cachedDia == todayRecord.diastolic &&
              cachedPul == todayRecord.heartRate) {
            return cached;
          }
        }
      }
    }

    // 2. Tạo bản phân tích mới bằng Gemini AI hiện có
    final analysis = await _aiService.generateComprehensiveDailyAnalysis(
      todayRecord: todayRecord,
      recentHistory: recentHistory,
      envData: envData,
      sleepData: sleepData,
      profile: profile,
      dateKey: todayKey,
    );

    // 3. Lưu vào Firestore và bộ nhớ đệm cục bộ
    await saveDailyAnalysis(analysis);

    return analysis;
  }

  /// Đọc bản phân tích đã lưu của ngày chỉ định
  Future<AiDailyAnalysis?> getSavedDailyAnalysis(String dateKey) async {
    // 1. Thử lấy từ Cloud Firestore
    try {
      final firestore = _firestore;
      if (firestore != null) {
        final doc = await firestore
            .collection('users')
            .doc(_currentUserId)
            .collection('ai_daily_analysis')
            .doc(dateKey)
            .get();
        if (doc.exists && doc.data() != null) {
          return AiDailyAnalysis.fromMap(doc.data()!, docId: doc.id);
        }
      }
    } catch (_) {}

    // 2. Thử lấy từ bộ nhớ đệm SharedPreferences cục bộ
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = 'smarthealth_ai_daily_$dateKey';
      final jsonStr = prefs.getString(key);
      if (jsonStr != null && jsonStr.isNotEmpty) {
        final map = jsonDecode(jsonStr) as Map<String, dynamic>;
        return AiDailyAnalysis.fromMap(map, docId: dateKey);
      }
    } catch (_) {}

    return null;
  }

  /// Lưu bản phân tích ngày vào Firestore và bộ nhớ máy
  Future<void> saveDailyAnalysis(AiDailyAnalysis analysis) async {
    // Lưu cục bộ SharedPreferences (Offline-first)
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'smarthealth_ai_daily_${analysis.dateKey}',
        jsonEncode(analysis.toMap()),
      );
    } catch (_) {}

    // Lưu lên Firestore
    try {
      final firestore = _firestore;
      if (firestore != null) {
        await firestore
            .collection('users')
            .doc(_currentUserId)
            .collection('ai_daily_analysis')
            .doc(analysis.dateKey)
            .set(analysis.toMap(), SetOptions(merge: true));
      }
    } catch (_) {}
  }

  // ============================================================================
  // 2. TRÒ CHUYỆN VỚI GEMINI AI (AI CONVERSATIONS & MESSAGES)
  // ============================================================================

  /// Tạo cuộc hội thoại mới
  Future<AiConversation> createNewConversation({String? initialTitle}) async {
    final convId = 'conv_${DateTime.now().millisecondsSinceEpoch}';
    final title = initialTitle ?? 'Tư vấn sức khỏe ${DateFormat('dd/MM HH:mm').format(DateTime.now())}';
    final conversation = AiConversation(id: convId, title: title);

    // Lưu vào Firestore
    try {
      final firestore = _firestore;
      if (firestore != null) {
        await firestore
            .collection('users')
            .doc(_currentUserId)
            .collection('ai_conversations')
            .doc(convId)
            .set(conversation.toMap());
      }
    } catch (_) {}

    // Lưu vào danh sách hội thoại cục bộ
    await _saveLocalConversation(conversation);

    return conversation;
  }

  /// Lấy danh sách các cuộc trò chuyện gần đây
  Future<List<AiConversation>> getConversations() async {
    final List<AiConversation> list = [];

    // 1. Thử đọc từ Firestore
    try {
      final firestore = _firestore;
      if (firestore != null) {
        final snap = await firestore
            .collection('users')
            .doc(_currentUserId)
            .collection('ai_conversations')
            .orderBy('updated_at', descending: true)
            .limit(20)
            .get();

        for (final doc in snap.docs) {
          list.add(AiConversation.fromMap(doc.data(), docId: doc.id));
        }
      }
    } catch (_) {}

    if (list.isNotEmpty) return list;

    // 2. Đọc từ bộ nhớ đệm cục bộ
    return await _loadLocalConversations();
  }

  /// Lấy danh sách tin nhắn của một cuộc hội thoại
  Future<List<AiChatMessage>> getMessages(String conversationId) async {
    final List<AiChatMessage> list = [];

    // 1. Thử đọc từ Firestore
    try {
      final firestore = _firestore;
      if (firestore != null) {
        final snap = await firestore
            .collection('users')
            .doc(_currentUserId)
            .collection('ai_conversations')
            .doc(conversationId)
            .collection('messages')
            .orderBy('timestamp', descending: false)
            .get();

        for (final doc in snap.docs) {
          list.add(AiChatMessage.fromMap(doc.data(), docId: doc.id));
        }
      }
    } catch (_) {}

    final result = list.isNotEmpty ? list : await _loadLocalMessages(conversationId);

    // Chuẩn hóa tin nhắn chào mừng: chỉ hiển thị 'Chào bạn!' không kèm tên người dùng khác
    return result.map((m) {
      if (m.role == 'model' && (m.content.contains('Xin chào') || m.content.contains('Chào bạn'))) {
        if (m.content.contains('Tôi là AI Health Assistant')) {
          return AiChatMessage(
            id: m.id,
            conversationId: m.conversationId,
            role: m.role,
            content: 'Chào bạn! Tôi là AI Health Assistant – Trợ lý AI Sức khỏe của bạn.\n\nTôi đã đồng bộ chỉ số huyết áp, nhịp tim, dữ liệu giấc ngủ và thời tiết hôm nay. Bạn muốn tìm hiểu hoặc cần lời khuyên gì về sức khỏe lúc này?',
            timestamp: m.timestamp,
          );
        }
      }
      return m;
    }).toList();
  }

  // ============================================================================
  // HẠN NGẠCH TRÒ CHUYỆN AI HẰNG NGÀY (TOKEN & QUOTA PROTECTION)
  // ============================================================================
  /// Giới hạn tối đa 15 câu hỏi / ngày để chống cạn kiệt Token Gemini API
  static const int maxDailyQuestions = 15;

  /// Lấy số lượt câu hỏi AI còn lại trong ngày của người dùng
  Future<int> getRemainingDailyChats([String? userId]) async {
    try {
      final uid = userId ?? _currentUserId;
      final todayKey = DateFormat('yyyy-MM-dd').format(DateTime.now());
      final prefs = await SharedPreferences.getInstance();
      final count = prefs.getInt('smarthealth_ai_chat_count_${uid}_$todayKey') ?? 0;
      final remaining = maxDailyQuestions - count;
      return remaining > 0 ? remaining : 0;
    } catch (_) {
      return maxDailyQuestions;
    }
  }

  /// Tăng số câu hỏi đã gửi trong ngày
  Future<void> incrementDailyChatCount([String? userId]) async {
    try {
      final uid = userId ?? _currentUserId;
      final todayKey = DateFormat('yyyy-MM-dd').format(DateTime.now());
      final prefs = await SharedPreferences.getInstance();
      final count = prefs.getInt('smarthealth_ai_chat_count_${uid}_$todayKey') ?? 0;
      await prefs.setInt('smarthealth_ai_chat_count_${uid}_$todayKey', count + 1);
    } catch (_) {}
  }

  /// Gửi tin nhắn của người dùng và nhận phản hồi từ Gemini AI
  Future<AiChatMessage> sendMessage({
    required String conversationId,
    required String userText,
    required List<AiChatMessage> history,
    required BloodPressureRecord? todayRecord,
    required List<BloodPressureRecord> recentHistory,
    required EnvironmentData? envData,
    required SleepData? sleepData,
    required MedicalProfile profile,
  }) async {
    final userMsgId = 'msg_${DateTime.now().millisecondsSinceEpoch}_user';
    final userMessage = AiChatMessage(
      id: userMsgId,
      conversationId: conversationId,
      role: 'user',
      content: userText,
    );

    // Lưu tin nhắn người dùng
    await _saveMessage(userMessage);

    // 1. Kiểm tra hạn ngạch Token hôm nay trước khi gọi API
    final remaining = await getRemainingDailyChats();
    if (remaining <= 0) {
      final quotaMsgId = 'msg_${DateTime.now().millisecondsSinceEpoch}_quota';
      final quotaMessage = AiChatMessage(
        id: quotaMsgId,
        conversationId: conversationId,
        role: 'model',
        content: '⚡ **Hạn ngạch AI hôm nay đã đạt mức tối đa (15/15 câu hỏi)** nhằm bảo vệ tài nguyên và kiểm soát token của hệ thống.\n\nHạn ngạch sẽ tự động làm mới vào 00:00 ngày mai. Bạn vẫn có thể xem lại bản phân tích sức khỏe hôm nay và đo huyết áp như bình thường!',
      );
      await _saveMessage(quotaMessage);
      await _touchConversation(conversationId, userText);
      return quotaMessage;
    }

    // 2. Gọi Gemini AI thông qua AiService
    final aiResponseText = await _aiService.chatWithHealthAssistant(
      userMessage: userText,
      conversationHistory: history,
      todayRecord: todayRecord,
      recentHistory: recentHistory,
      envData: envData,
      sleepData: sleepData,
      profile: profile,
    );

    // Ghi nhận sử dụng hạn ngạch thành công
    await incrementDailyChatCount();

    final aiMsgId = 'msg_${DateTime.now().millisecondsSinceEpoch}_ai';
    final aiMessage = AiChatMessage(
      id: aiMsgId,
      conversationId: conversationId,
      role: 'model',
      content: aiResponseText,
    );

    // Lưu phản hồi AI
    await _saveMessage(aiMessage);

    // Cập nhật thời gian cuộc hội thoại
    await _touchConversation(conversationId, userText);

    return aiMessage;
  }

  // ============================================================================
  // 3. LƯU TRỮ PHỤ TRỢ (FIRESTORE & LOCAL PREFERENCES)
  // ============================================================================

  Future<void> _saveMessage(AiChatMessage msg) async {
    // Lưu cục bộ
    final localList = await _loadLocalMessages(msg.conversationId);
    localList.add(msg);
    await _saveLocalMessages(msg.conversationId, localList);

    // Lưu Firestore
    try {
      final firestore = _firestore;
      if (firestore != null) {
        await firestore
            .collection('users')
            .doc(_currentUserId)
            .collection('ai_conversations')
            .doc(msg.conversationId)
            .collection('messages')
            .doc(msg.id)
            .set(msg.toMap());
      }
    } catch (_) {}
  }

  Future<void> _touchConversation(String convId, String latestSnippet) async {
    final now = DateTime.now();
    try {
      final firestore = _firestore;
      if (firestore != null) {
        await firestore
            .collection('users')
            .doc(_currentUserId)
            .collection('ai_conversations')
            .doc(convId)
            .update({
          'updated_at': now.toIso8601String(),
        });
      }
    } catch (_) {}

    // Cập nhật danh sách cục bộ
    final list = await _loadLocalConversations();
    final idx = list.indexWhere((c) => c.id == convId);
    if (idx >= 0) {
      final updated = AiConversation(
        id: list[idx].id,
        title: list[idx].title,
        createdAt: list[idx].createdAt,
        updatedAt: now,
      );
      list[idx] = updated;
      await _saveLocalConversationsList(list);
    }
  }

  Future<List<AiConversation>> _loadLocalConversations() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = prefs.getString('smarthealth_local_ai_convs_$_currentUserId') ??
          prefs.getString('smarthealth_local_ai_convs');
      if (jsonStr != null && jsonStr.isNotEmpty) {
        final list = (jsonDecode(jsonStr) as List<dynamic>)
            .map((e) => AiConversation.fromMap(e as Map<String, dynamic>))
            .toList();
        list.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
        return list;
      }
    } catch (_) {}
    return [];
  }

  Future<void> _saveLocalConversation(AiConversation conv) async {
    final list = await _loadLocalConversations();
    list.removeWhere((c) => c.id == conv.id);
    list.insert(0, conv);
    await _saveLocalConversationsList(list);
  }

  Future<void> _saveLocalConversationsList(List<AiConversation> list) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'smarthealth_local_ai_convs_$_currentUserId',
        jsonEncode(list.map((c) => c.toMap()).toList()),
      );
    } catch (_) {}
  }

  Future<List<AiChatMessage>> _loadLocalMessages(String convId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = prefs.getString('smarthealth_local_ai_msgs_${_currentUserId}_$convId') ??
          prefs.getString('smarthealth_local_ai_msgs_$convId');
      if (jsonStr != null && jsonStr.isNotEmpty) {
        return (jsonDecode(jsonStr) as List<dynamic>)
            .map((e) => AiChatMessage.fromMap(e as Map<String, dynamic>))
            .toList();
      }
    } catch (_) {}
    return [];
  }

  Future<void> _saveLocalMessages(String convId, List<AiChatMessage> msgs) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'smarthealth_local_ai_msgs_${_currentUserId}_$convId',
        jsonEncode(msgs.map((m) => m.toMap()).toList()),
      );
    } catch (_) {}
  }
}
