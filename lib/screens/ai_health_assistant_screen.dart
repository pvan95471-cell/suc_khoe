import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/ai_daily_analysis.dart';
import '../models/ai_chat_message.dart';
import '../models/blood_pressure_record.dart';
import '../models/environment_data.dart';
import '../models/medical_profile.dart';
import '../models/sleep_data.dart';
import '../services/ai_assistant_service.dart';
import '../services/environment_service.dart';
import '../services/health_service.dart';
import '../services/sqlite_service.dart';
import '../services/firebase_service.dart';
import '../widgets/app_design_system.dart';

/// Màn hình Trợ Lý AI Sức Khỏe (AI Health Assistant Screen)
/// Tích hợp Phân tích sức khỏe đa chiều hôm nay & Trò chuyện tương tác với Gemini AI
class AiHealthAssistantScreen extends StatefulWidget {
  const AiHealthAssistantScreen({super.key});

  @override
  State<AiHealthAssistantScreen> createState() => _AiHealthAssistantScreenState();
}

class _AiHealthAssistantScreenState extends State<AiHealthAssistantScreen> {
  final AiAssistantService _assistantService = AiAssistantService();
  final SqliteService _sqliteService = SqliteService();
  final EnvironmentService _envService = EnvironmentService();
  final HealthService _healthService = HealthService();
  final FirebaseService _firebaseService = FirebaseService();

  final TextEditingController _chatController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FocusNode _focusNode = FocusNode();

  // Dữ liệu lâm sàng
  MedicalProfile _profile = MedicalProfile.defaultProfile();
  BloodPressureRecord? _todayRecord;
  List<BloodPressureRecord> _recentHistory = [];
  EnvironmentData? _envData;
  SleepData? _sleepData;

  // Trạng thái phân tích hôm nay
  AiDailyAnalysis? _dailyAnalysis;
  bool _isAnalysisLoading = true;
  bool _isAnalysisExpanded = true;

  // Trạng thái trò chuyện
  AiConversation? _currentConversation;
  List<AiChatMessage> _messages = [];
  bool _isSending = false;
  int _remainingDailyChats = 15;

  final List<String> _suggestedPrompts = [
    'Chỉ số huyết áp hôm nay của tôi có đáng chú ý không?',
    'Vì sao huyết áp của tôi thay đổi trong những ngày gần đây?',
    'Thời tiết hôm nay có điều gì cần lưu ý đối với sức khỏe?',
    'Tôi nên thay đổi thói quen sinh hoạt như thế nào?',
    'Tôi cần chuẩn bị những thông tin gì khi đi khám?',
  ];

  @override
  void initState() {
    super.initState();
    _initializeAssistant();
  }

  @override
  void dispose() {
    _chatController.dispose();
    _scrollController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _initializeAssistant() async {
    setState(() => _isAnalysisLoading = true);

    // 1. Tải hồ sơ y tế, lịch sử đo, môi trường và giấc ngủ
    final profile = await MedicalProfile.loadFromPrefs(_firebaseService.currentUserId);
    final allRecords = await _sqliteService.getAllBloodPressureRecords();
    final env = await _envService.getLiveEnvironmentData();
    final sleep = await _healthService.getSleepData();

    // Tìm bản ghi hôm nay (hoặc bản ghi mới nhất)
    final now = DateTime.now();
    BloodPressureRecord? today;
    for (final r in allRecords) {
      if (r.timestamp.year == now.year &&
          r.timestamp.month == now.month &&
          r.timestamp.day == now.day) {
        today = r;
        break;
      }
    }
    // Nếu hôm nay chưa đo, lấy bản ghi gần nhất làm tham chiếu
    today ??= allRecords.isNotEmpty ? allRecords.first : null;

    if (mounted) {
      setState(() {
        _profile = profile;
        _todayRecord = today;
        _recentHistory = allRecords.take(10).toList();
        _envData = env;
        _sleepData = sleep;
      });
    }

    // 2. Tải bản phân tích sức khỏe trong ngày
    await _loadDailyAnalysis(forceRefresh: false);

    // 3. Khởi tạo cuộc trò chuyện
    await _initializeChatSession();
  }

  Future<void> _loadDailyAnalysis({bool forceRefresh = false}) async {
    setState(() => _isAnalysisLoading = true);

    try {
      final analysis = await _assistantService.getOrGenerateDailyAnalysis(
        todayRecord: _todayRecord,
        recentHistory: _recentHistory,
        envData: _envData,
        sleepData: _sleepData,
        profile: _profile,
        forceRefresh: forceRefresh,
      );

      if (mounted) {
        setState(() {
          _dailyAnalysis = analysis;
          _isAnalysisLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isAnalysisLoading = false);
      }
    }
  }

  Future<void> _initializeChatSession() async {
    final convs = await _assistantService.getConversations();
    AiConversation current;
    if (convs.isNotEmpty) {
      current = convs.first;
    } else {
      current = await _assistantService.createNewConversation();
    }

    final msgs = await _assistantService.getMessages(current.id);
    final remaining = await _assistantService.getRemainingDailyChats(_firebaseService.currentUserId);

    // Nếu cuộc trò chuyện mới tinh, thêm tin nhắn chào mừng từ AI (chỉ 'Chào bạn!' không kèm tên)
    if (msgs.isEmpty) {
      final welcomeMsg = AiChatMessage(
        id: 'welcome_${DateTime.now().millisecondsSinceEpoch}',
        conversationId: current.id,
        role: 'model',
        content: 'Chào bạn! Tôi là AI Health Assistant – Trợ lý AI Sức khỏe của bạn.\n\nTôi đã đồng bộ chỉ số huyết áp, nhịp tim, dữ liệu giấc ngủ và thời tiết hôm nay. Bạn muốn tìm hiểu hoặc cần lời khuyên gì về sức khỏe lúc này?',
      );
      msgs.add(welcomeMsg);
    }

    if (mounted) {
      setState(() {
        _currentConversation = current;
        _messages = msgs;
        _remainingDailyChats = remaining;
      });
      _scrollToBottom();
    }
  }

  Future<void> _startNewConversation() async {
    final newConv = await _assistantService.createNewConversation();
    final welcomeMsg = AiChatMessage(
      id: 'welcome_${DateTime.now().millisecondsSinceEpoch}',
      conversationId: newConv.id,
      role: 'model',
      content: 'Đã bắt đầu cuộc trò chuyện mới. Tôi đã sẵn sàng hỗ trợ giải đáp thắc mắc về sức khỏe của bạn!',
    );

    setState(() {
      _currentConversation = newConv;
      _messages = [welcomeMsg];
    });

    _scrollToBottom();
  }

  Future<void> _switchConversation(AiConversation conv) async {
    final msgs = await _assistantService.getMessages(conv.id);
    if (mounted) {
      setState(() {
        _currentConversation = conv;
        _messages = msgs;
      });
      Navigator.pop(context);
      _scrollToBottom();
    }
  }

  void _showConversationsBottomSheet() async {
    final convs = await _assistantService.getConversations();

    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Lịch Sử Trò Chuyện',
                    style: TextStyle(color: AppColors.textPrimary, fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  TextButton.icon(
                    icon: const Icon(Icons.add_rounded, color: AppColors.primary, size: 18),
                    label: const Text('Cuộc trò chuyện mới', style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.bold)),
                    onPressed: () {
                      Navigator.pop(ctx);
                      _startNewConversation();
                    },
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (convs.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: Text('Chưa có lịch sử trò chuyện.', style: TextStyle(color: AppColors.textSecondary)),
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: convs.length,
                    separatorBuilder: (_, __) => const Divider(color: AppColors.border, height: 1),
                    itemBuilder: (context, index) {
                      final c = convs[index];
                      final isSelected = c.id == _currentConversation?.id;
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          backgroundColor: isSelected ? AppColors.primary.withValues(alpha: 0.15) : AppColors.cardElevated,
                          child: Icon(
                            Icons.chat_bubble_outline_rounded,
                            color: isSelected ? AppColors.primary : AppColors.textSecondary,
                            size: 18,
                          ),
                        ),
                        title: Text(
                          c.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: isSelected ? AppColors.primary : AppColors.textPrimary,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                            fontSize: 14,
                          ),
                        ),
                        subtitle: Text(
                          DateFormat('dd/MM/yyyy HH:mm').format(c.updatedAt),
                          style: const TextStyle(color: AppColors.textSecondary, fontSize: 11),
                        ),
                        onTap: () => _switchConversation(c),
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _handleSendMessage([String? predefinedText]) async {
    final text = (predefinedText ?? _chatController.text).trim();
    if (text.isEmpty || _isSending) return;

    // Kiểm tra hạn ngạch câu hỏi hàng ngày để bảo vệ Token
    if (_remainingDailyChats <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.cardElevated,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: AppColors.warning, width: 1),
          ),
          content: const Row(
            children: [
              Icon(Icons.bolt_rounded, color: AppColors.warning, size: 20),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Bạn đã sử dụng hết 15 câu hỏi AI của hôm nay để kiểm soát token. Hạn ngạch sẽ tự động làm mới vào 00:00 ngày mai!',
                  style: TextStyle(color: AppColors.textPrimary, fontSize: 12.5),
                ),
              ),
            ],
          ),
        ),
      );
      return;
    }

    if (predefinedText == null) {
      _chatController.clear();
    }
    _focusNode.unfocus();

    final conv = _currentConversation ?? await _assistantService.createNewConversation();

    final tempUserMsg = AiChatMessage(
      id: 'temp_user_${DateTime.now().millisecondsSinceEpoch}',
      conversationId: conv.id,
      role: 'user',
      content: text,
    );

    setState(() {
      _currentConversation = conv;
      _messages.add(tempUserMsg);
      _isSending = true;
    });

    _scrollToBottom();

    try {
      final aiMsg = await _assistantService.sendMessage(
        conversationId: conv.id,
        userText: text,
        history: _messages.where((m) => m.id != tempUserMsg.id).toList(),
        todayRecord: _todayRecord,
        recentHistory: _recentHistory,
        envData: _envData,
        sleepData: _sleepData,
        profile: _profile,
      );

      final updatedRemaining = await _assistantService.getRemainingDailyChats(_firebaseService.currentUserId);

      if (mounted) {
        setState(() {
          _messages.removeWhere((m) => m.id == tempUserMsg.id);
          _messages.add(tempUserMsg);
          _messages.add(aiMsg);
          _isSending = false;
          _remainingDailyChats = updatedRemaining;
        });
        _scrollToBottom();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSending = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppColors.cardElevated,
            content: Text('Lỗi trò chuyện: $e. Đang sử dụng chế độ dự phòng.'),
          ),
        );
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent + 80,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: CustomAppBar(
        title: 'AI Health Assistant',
        subtitle: 'Trợ lý theo dõi sức khỏe cá nhân',
        actions: [
          IconButton(
            tooltip: 'Lịch sử trò chuyện',
            icon: const Icon(Icons.history_rounded, color: AppColors.textPrimary),
            onPressed: _showConversationsBottomSheet,
          ),
          IconButton(
            tooltip: 'Làm mới phân tích',
            icon: const Icon(Icons.refresh_rounded, color: AppColors.primary),
            onPressed: () => _loadDailyAnalysis(forceRefresh: true),
          ),
          IconButton(
            tooltip: 'Cuộc trò chuyện mới',
            icon: const Icon(Icons.add_comment_rounded, color: AppColors.aiAccent),
            onPressed: _startNewConversation,
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              controller: _scrollController,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ==========================================================
                  // PHẦN A: BẢNG PHÂN TÍCH SỨC KHỎE HÔM NAY (EXPANDABLE)
                  // ==========================================================
                  _buildDailyAnalysisCard(),

                  const SizedBox(height: 18),

                  // ==========================================================
                  // GỢI Ý CÂU HỎI NHANH (PROMPT CHIPS)
                  // ==========================================================
                  const Row(
                    children: [
                      Icon(Icons.tips_and_updates_rounded, color: AppColors.warning, size: 16),
                      SizedBox(width: 6),
                      Text(
                        'Câu hỏi gợi ý nhanh:',
                        style: TextStyle(color: AppColors.textSecondary, fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 38,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _suggestedPrompts.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        final prompt = _suggestedPrompts[index];
                        return ActionChip(
                          backgroundColor: AppColors.cardElevated,
                          side: const BorderSide(color: AppColors.border),
                          label: Text(
                            prompt,
                            style: const TextStyle(color: AppColors.textPrimary, fontSize: 11.5),
                          ),
                          onPressed: () => _handleSendMessage(prompt),
                        );
                      },
                    ),
                  ),

                  const SizedBox(height: 18),

                  // ==========================================================
                  // PHẦN B: KHU VỰC TRÒ CHUYỆN VỚI GEMINI AI
                  // ==========================================================
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.15),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.smart_toy_rounded, color: AppColors.primary, size: 16),
                          ),
                          const SizedBox(width: 8),
                          const Text(
                            'Trò Chuyện Trực Tiếp Với AI',
                            style: TextStyle(color: AppColors.textPrimary, fontSize: 14.5, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(
                          color: _remainingDailyChats > 0
                              ? AppColors.primary.withValues(alpha: 0.12)
                              : AppColors.warning.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: _remainingDailyChats > 0
                                ? AppColors.primary.withValues(alpha: 0.35)
                                : AppColors.warning.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.bolt_rounded,
                              size: 13,
                              color: _remainingDailyChats > 0 ? AppColors.primary : AppColors.warning,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'Hạn ngạch: $_remainingDailyChats/15',
                              style: TextStyle(
                                color: _remainingDailyChats > 0 ? AppColors.primary : AppColors.warning,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Danh sách các tin nhắn trò chuyện
                  ListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _messages.length,
                    itemBuilder: (context, index) {
                      final msg = _messages[index];
                      return _buildChatBubble(msg);
                    },
                  ),

                  // Trạng thái đang suy nghĩ (Loading state)
                  if (_isSending)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: AppColors.aiAccent.withValues(alpha: 0.15),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.smart_toy_rounded, color: AppColors.aiAccent, size: 16),
                          ),
                          const SizedBox(width: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            decoration: BoxDecoration(
                              color: AppColors.card,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: AppColors.aiAccent.withValues(alpha: 0.3)),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.aiAccent),
                                ),
                                SizedBox(width: 8),
                                Text(
                                  'Bác sĩ AI đang phân tích dữ liệu...',
                                  style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),

          // ==========================================================
          // THANH NHẬP LIỆU CHAT Ở ĐÁY MÀN HÌNH
          // ==========================================================
          _buildChatInputBar(),
        ],
      ),
    );
  }

  /// Card Phân tích sức khỏe hôm nay
  Widget _buildDailyAnalysisCard() {
    final today = _todayRecord;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.aiAccent.withValues(alpha: 0.35), width: 1.2),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.card,
            AppColors.aiAccent.withValues(alpha: 0.06),
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Card có nút thu gọn/mở rộng
          InkWell(
            onTap: () => setState(() => _isAnalysisExpanded = !_isAnalysisExpanded),
            borderRadius: BorderRadius.circular(20),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: AppColors.aiAccent.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.auto_awesome_rounded, color: AppColors.aiAccent, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Phân Tích Sức Khỏe Hôm Nay (${DateFormat('dd/MM/yyyy').format(DateTime.now())})',
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          _todayRecord != null
                              ? 'Chỉ số đo gần nhất: ${_todayRecord!.systolic}/${_todayRecord!.diastolic} mmHg'
                              : 'Chưa có bản ghi đo trong ngày hôm nay',
                          style: const TextStyle(color: AppColors.textSecondary, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    _isAnalysisExpanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                    color: AppColors.textSecondary,
                  ),
                ],
              ),
            ),
          ),

          if (_isAnalysisExpanded) ...[
            const Divider(color: AppColors.border, height: 1),

            // Dải Snapshot tóm tắt nhanh
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _buildSnapshotChip(
                    Icons.favorite_rounded,
                    today != null ? '${today.systolic}/${today.diastolic} mmHg' : 'Chưa đo',
                    AppColors.primary,
                  ),
                  _buildSnapshotChip(
                    Icons.monitor_heart_rounded,
                    today != null ? '${today.heartRate} BPM' : '--',
                    AppColors.secondary,
                  ),
                  _buildSnapshotChip(
                    Icons.air_rounded,
                    _envData != null ? 'AQI ${_envData!.aqi}' : 'AQI --',
                    AppColors.secondary,
                  ),
                  _buildSnapshotChip(
                    Icons.bedtime_rounded,
                    _sleepData != null ? _sleepData!.formattedDuration : '6h 30m',
                    AppColors.aiAccent,
                  ),
                ],
              ),
            ),

            // Nội dung 6 phần phân tích chi tiết
            if (_isAnalysisLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(
                  child: Column(
                    children: [
                      CircularProgressIndicator(color: AppColors.aiAccent, strokeWidth: 2.5),
                      SizedBox(height: 12),
                      Text(
                        'Bác sĩ Trợ lý AI đang tổng hợp số liệu...',
                        style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
              )
            else if (_dailyAnalysis != null) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 16),
                child: Column(
                  children: [
                    _buildStructuredCard(
                      '1. Tổng quan sức khỏe hôm nay',
                      _dailyAnalysis!.overallSummary,
                      Icons.assignment_rounded,
                      AppColors.primary,
                    ),
                    const SizedBox(height: 10),
                    _buildStructuredCard(
                      '2. Nhận xét về chỉ số huyết áp',
                      _dailyAnalysis!.bloodPressureEvaluation,
                      Icons.speed_rounded,
                      AppColors.secondary,
                    ),
                    const SizedBox(height: 10),
                    _buildStructuredCard(
                      '3. Nhận xét về nhịp tim',
                      _dailyAnalysis!.heartRateEvaluation,
                      Icons.monitor_heart_rounded,
                      AppColors.primary,
                    ),
                    const SizedBox(height: 10),
                    _buildStructuredCard(
                      '4. Những dữ liệu cần chú ý',
                      _dailyAnalysis!.notableConcerns,
                      Icons.warning_amber_rounded,
                      AppColors.warning,
                    ),
                    const SizedBox(height: 10),
                    _buildStructuredCard(
                      '5. Mối liên hệ môi trường & tim mạch',
                      _dailyAnalysis!.environmentCorrelation,
                      Icons.cloud_sync_rounded,
                      AppColors.secondary,
                    ),
                    const SizedBox(height: 10),
                    _buildStructuredCard(
                      '6. Khuyến nghị theo dõi sức khỏe',
                      _dailyAnalysis!.lifestyleRecommendations,
                      Icons.health_and_safety_rounded,
                      AppColors.aiAccent,
                    ),
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildSnapshotChip(IconData icon, String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.cardElevated,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 13),
          const SizedBox(width: 5),
          Text(
            text,
            style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  Widget _buildStructuredCard(String title, String content, IconData icon, Color color) {
    if (content.trim().isEmpty) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.cardElevated,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 16),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: color,
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            content.trim(),
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 12,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }

  /// Bong bóng tin nhắn Chat
  Widget _buildChatBubble(AiChatMessage message) {
    final isUser = message.isUser;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isUser) ...[
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: AppColors.aiAccent.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.smart_toy_rounded, color: AppColors.aiAccent, size: 16),
            ),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: isUser ? AppColors.primary.withValues(alpha: 0.2) : AppColors.cardElevated,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(16),
                  topRight: const Radius.circular(16),
                  bottomLeft: Radius.circular(isUser ? 16 : 4),
                  bottomRight: Radius.circular(isUser ? 4 : 16),
                ),
                border: Border.all(
                  color: isUser ? AppColors.primary.withValues(alpha: 0.4) : AppColors.border,
                ),
              ),
              child: Column(
                crossAxisAlignment: isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                children: [
                  Text(
                    message.content,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 13,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    DateFormat('HH:mm').format(message.timestamp),
                    style: TextStyle(
                      color: AppColors.textSecondary.withValues(alpha: 0.7),
                      fontSize: 9.5,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (isUser) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.person_rounded, color: AppColors.primary, size: 16),
            ),
          ],
        ],
      ),
    );
  }

  /// Khung nhập liệu tin nhắn Chat
  Widget _buildChatInputBar() {
    return Container(
      padding: EdgeInsets.only(
        left: 14,
        right: 14,
        top: 10,
        bottom: MediaQuery.of(context).viewInsets.bottom + 12,
      ),
      decoration: const BoxDecoration(
        color: AppColors.card,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.cardElevated,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: AppColors.border),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  controller: _chatController,
                  focusNode: _focusNode,
                  style: const TextStyle(color: AppColors.textPrimary, fontSize: 13.5),
                  decoration: const InputDecoration(
                    hintText: 'Hỏi Bác sĩ Trợ lý AI về sức khỏe...',
                    hintStyle: TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(vertical: 12),
                  ),
                  onSubmitted: (_) => _handleSendMessage(),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              decoration: const BoxDecoration(
                color: AppColors.primary,
                shape: BoxShape.circle,
              ),
              child: IconButton(
                icon: const Icon(Icons.send_rounded, color: Color(0xFF0B1220), size: 19),
                onPressed: _isSending ? null : () => _handleSendMessage(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
