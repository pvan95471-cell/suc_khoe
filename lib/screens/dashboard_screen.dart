import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:fl_chart/fl_chart.dart';
import '../models/blood_pressure_record.dart';
import '../models/blood_pressure_evaluation.dart';
import '../models/environment_data.dart';
import '../models/environment_log.dart';
import '../models/medical_profile.dart';
import '../models/sleep_data.dart';
import '../services/sqlite_service.dart';
import '../services/firebase_service.dart';
import '../services/environment_service.dart';
import '../services/ai_service.dart';
import '../services/health_service.dart';
import 'profile_screen.dart';
import 'history_screen.dart';
import 'medication_screen.dart';
import 'pdf_preview_screen.dart';
import 'environment_screen.dart';
import 'ai_health_assistant_screen.dart';
import 'login_screen.dart';
import 'register_screen.dart';
import '../utils/vietnamese_telex_formatter.dart';

/// ============================================================================
/// HỆ THỐNG MÀU SẮC THỐNG NHẤT (DESIGN SYSTEM)
/// Phong cách: Modern Healthcare + AI Dashboard + Premium Dark Mode
/// ============================================================================
class AppColors {
  static const Color background = Color(0xFF0B1220); // Nền chính #0B1220
  static const Color card = Color(0xFF151F2E); // Nền Card #151F2E
  static const Color cardElevated = Color(0xFF1E293B); // Nền Card nổi #1E293B
  static const Color primary = Color(0xFF2DD4BF); // Xanh ngọc #2DD4BF (Chính)
  static const Color secondary = Color(0xFF38BDF8); // Cyan #38BDF8 (Tâm thu, Biểu đồ, Môi trường)
  static const Color aiAccent = Color(0xFFA78BFA); // Tím lavender #A78BFA (AI, Tâm trương, Giấc ngủ)
  static const Color success = Color(0xFF34D399); // Xanh lá #34D399 (Bình thường)
  static const Color warning = Color(0xFFFBBF24); // Vàng #FBBF24 (Cần chú ý)
  static const Color danger = Color(0xFFFB7185); // Đỏ hồng #FB7185 (Cảnh báo sức khỏe)
  static const Color textPrimary = Color(0xFFFFFFFF); // Text chính trắng sáng #FFFFFF
  static const Color textSecondary = Color(0xFFCBD5E1); // Text phụ rõ nét #CBD5E1
  static const Color textMuted = Color(0xFF94A3B8); // Text ghi chú mờ #94A3B8
  static const Color border = Color(0xFF334155); // Border rõ nét #334155
}

/// Helper ánh xạ màu trạng thái sức khỏe theo chuẩn thiết kế
Color getHealthStatusColor(BloodPressureEvaluation eval) {
  if (eval.isCritical || eval.status.contains('Nguy hiểm') || eval.status.contains('Cao độ 2')) {
    return AppColors.danger;
  }
  if (eval.status.contains('Cao độ 1') || eval.status.contains('Hơi cao')) {
    return AppColors.warning;
  }
  if (eval.status.contains('Bình thường')) {
    return AppColors.success;
  }
  return AppColors.secondary;
}

/// Màn hình chính Dashboard của ứng dụng SmartHealth
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> with WidgetsBindingObserver {
  // === INSTANCES DỊCH VỤ ===
  final SqliteService _sqliteService = SqliteService();
  final FirebaseService _firebaseService = FirebaseService();
  final EnvironmentService _environmentService = EnvironmentService();
  final AiService _aiService = AiService();
  final HealthService _healthService = HealthService();

  // === CONTROLLERS NHẬP LIỆU CHỈ SỐ TIM MẠCH ===
  final TextEditingController _systolicController = TextEditingController(text: '120');
  final TextEditingController _diastolicController = TextEditingController(text: '80');
  final TextEditingController _pulseController = TextEditingController(text: '72');
  final TextEditingController _noteController = TextEditingController();
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  // === STATES DỮ LIỆU ===
  List<BloodPressureRecord> _records = [];
  bool _isLoading = true;

  // Bộ lọc thời gian biểu đồ (7 ngày hoặc 30 ngày)
  int _chartDaysFilter = 7;

  // Hồ sơ y tế cá nhân
  MedicalProfile _medicalProfile = MedicalProfile.defaultProfile();

  // Đánh giá trạng thái huyết áp hiện tại
  BloodPressureEvaluation _currentEvaluation = evaluateBloodPressure(120, 80);

  // Dữ liệu Môi trường thông minh
  EnvironmentData _environmentData = EnvironmentData.initial();
  bool _isEnvironmentLoading = false;

  // Dữ liệu Giấc ngủ & Thức giấc
  SleepData _sleepData = SleepData();
  String _sleepDuration = '6h 30m';
  bool _isSleepLoading = false;

  // Trạng thái & kết quả AI Gemini
  bool _isAiAnalyzing = false;
  bool _hasGeminiApiKey = false;
  String? _latestAiSummary;

  // Chỉ số đo mới nhất
  int _currentSystolic = 120;
  int _currentDiastolic = 80;
  int _currentPulse = 72;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initializeAllData();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _systolicController.dispose();
    _diastolicController.dispose();
    _pulseController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _handleScreenWakeInterruption();
    }
  }

  Future<void> _handleScreenWakeInterruption() async {
    final updated = await SleepData.recordScreenOnInterruption();
    if (updated != null && mounted) {
      setState(() {
        _sleepData = updated;
        _sleepDuration = updated.formattedDuration;
      });
    }
  }

  /// Khởi tạo và nạp dữ liệu từ tất cả các nguồn (SQLite, Medical Profile, GPS, Health)
  Future<void> _initializeAllData() async {
    setState(() => _isLoading = true);
    await Future.wait([
      _loadProfile(),
      _loadHistoryData(),
      _loadEnvironmentData(showErrorSnackBar: false),
      _loadSleepData(),
      _checkGeminiKeyStatus(),
    ]);

    if (mounted) {
      setState(() => _isLoading = false);
      _syncFirebaseInBackground();
    }
  }

  Future<void> _checkGeminiKeyStatus() async {
    final hasKey = await _aiService.hasApiKey();
    if (mounted) {
      setState(() => _hasGeminiApiKey = hasKey);
    }
  }

  Future<void> _loadProfile() async {
    final profile = await MedicalProfile.loadFromPrefs(_firebaseService.currentUserId);
    if (mounted) {
      setState(() => _medicalProfile = profile);
    }
  }

  // ==========================================================================
  // 1. LOGIC HUYẾT ÁP & SQLITE (OFFLINE-FIRST)
  // ==========================================================================

  Future<void> _loadHistoryData() async {
    final history = await _sqliteService.getAllBloodPressureRecords();
    if (mounted) {
      setState(() {
        _records = history;
        if (_records.isNotEmpty) {
          final latest = _records.last;
          _currentSystolic = latest.systolic;
          _currentDiastolic = latest.diastolic;
          _currentPulse = latest.heartRate;
          _currentEvaluation = evaluateBloodPressure(latest.systolic, latest.diastolic);

          _systolicController.text = latest.systolic.toString();
          _diastolicController.text = latest.diastolic.toString();
          _pulseController.text = latest.heartRate.toString();
        } else {
          _currentSystolic = 120;
          _currentDiastolic = 80;
          _currentPulse = 75;
          _currentEvaluation = evaluateBloodPressure(120, 80);

          _systolicController.text = '120';
          _diastolicController.text = '80';
          _pulseController.text = '75';
        }
      });
    }
  }

  Future<void> _handleSaveRecord() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final int? sys = int.tryParse(_systolicController.text.trim());
    final int? dia = int.tryParse(_diastolicController.text.trim());
    final int? pulse = int.tryParse(_pulseController.text.trim());
    final String note = _noteController.text.trim();

    if (sys == null || dia == null || pulse == null) return;

    final newRecord = BloodPressureRecord(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      systolic: sys,
      diastolic: dia,
      heartRate: pulse,
      timestamp: DateTime.now(),
      isSynced: false,
      note: note,
      userId: _firebaseService.currentUserId,
    );

    final eval = evaluateBloodPressure(sys, dia);

    try {
      final updatedRecords = await _sqliteService.insertAndGetAll(newRecord);

      if (mounted) {
        setState(() {
          _records = updatedRecords;
          _currentSystolic = sys;
          _currentDiastolic = dia;
          _currentPulse = pulse;
          _currentEvaluation = eval;
        });

        _noteController.clear();
        FocusScope.of(context).unfocus();

        if (eval.isCritical) {
          SystemSound.play(SystemSoundType.alert);
          HapticFeedback.heavyImpact();
          _showCriticalAlertSnackBar();
        } else if (newRecord.isDangerous) {
          _showDangerAlertSnackBar();
        } else {
          _showSuccessSnackBar(sys, dia, pulse);
        }

        _syncFirebaseInBackground();
      }
    } catch (e) {
      if (mounted) {
        _showErrorSnackBar('Lỗi khi ghi dữ liệu SQLite: $e');
      }
    }
  }

  // ==========================================================================
  // 2. LOGIC ĐỒNG BỘ ĐÁM MÂY FIREBASE
  // ==========================================================================

  Future<void> _syncFirebaseInBackground({bool isUserInitiated = false}) async {
    if (!mounted) return;

    final success = await _firebaseService.syncDataToFirebase();

    if (mounted) {
      if (isUserInitiated) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppColors.cardElevated,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            content: Text(
              success
                  ? '☁️ Đồng bộ đám mây Firebase thành công!'
                  : '⚠️ Đang chạy ngoại tuyến (SQLite bảo vệ dữ liệu trên máy). Chạm lại khi có mạng để đồng bộ.',
              style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600),
            ),
          ),
        );
      }
    }
  }

  void _showAccountBottomSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        final isLoggedIn = _firebaseService.isLoggedIn;
        final displayName = isLoggedIn ? _firebaseService.userDisplayName : _medicalProfile.fullName;
        final email = isLoggedIn ? _firebaseService.userEmail : 'Ngoại tuyến (Chưa liên kết Firebase)';

        return Container(
          decoration: const BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            border: Border(top: BorderSide(color: AppColors.border, width: 1.5)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          isLoggedIn ? AppColors.primary : AppColors.secondary,
                          AppColors.cardElevated,
                        ],
                      ),
                      shape: BoxShape.circle,
                      border: Border.all(color: isLoggedIn ? AppColors.primary : AppColors.secondary, width: 1.5),
                    ),
                    child: Center(
                      child: Text(
                        displayName.isNotEmpty ? displayName[0].toUpperCase() : 'U',
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          displayName,
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          email,
                          style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: (isLoggedIn ? AppColors.primary : AppColors.warning).withOpacity(0.15),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: isLoggedIn ? AppColors.primary : AppColors.warning),
                          ),
                          child: Text(
                            isLoggedIn ? '● Đã xác thực Firebase Cloud' : '○ Chế độ Khách (Offline SQLite)',
                            style: TextStyle(
                              color: isLoggedIn ? AppColors.primary : AppColors.warning,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              const Divider(color: AppColors.border),
              const SizedBox(height: 8),

              if (!isLoggedIn) ...[
                ListTile(
                  leading: const Icon(Icons.login_rounded, color: AppColors.primary),
                  title: const Text('Đăng Nhập Tài Khoản', style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700)),
                  subtitle: const Text('Đồng bộ dữ liệu của bạn lên đám mây Firebase', style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                  trailing: const Icon(Icons.arrow_forward_ios_rounded, color: AppColors.textSecondary, size: 14),
                  onTap: () async {
                    Navigator.pop(ctx);
                    final loggedIn = await Navigator.push<bool>(
                      context,
                      MaterialPageRoute(builder: (context) => const LoginScreen()),
                    );
                    if (loggedIn == true) {
                      await _loadProfile();
                      await _firebaseService.pullBloodPressureRecordsFromCloud();
                      await _loadHistoryData();
                      _syncFirebaseInBackground();
                      setState(() {});
                    }
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.person_add_rounded, color: AppColors.secondary),
                  title: const Text('Đăng Ký Tài Khoản Mới', style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700)),
                  subtitle: const Text('Khởi tạo tài khoản trên Firebase Auth & Firestore', style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                  trailing: const Icon(Icons.arrow_forward_ios_rounded, color: AppColors.textSecondary, size: 14),
                  onTap: () async {
                    Navigator.pop(ctx);
                    final registered = await Navigator.push<bool>(
                      context,
                      MaterialPageRoute(builder: (context) => const RegisterScreen()),
                    );
                    if (registered == true) {
                      await _loadProfile();
                      await _loadHistoryData();
                      _syncFirebaseInBackground();
                      setState(() {});
                    }
                  },
                ),
              ] else ...[
                ListTile(
                  leading: const Icon(Icons.logout_rounded, color: AppColors.danger),
                  title: const Text('Đăng Xuất Tài Khoản', style: TextStyle(color: AppColors.danger, fontWeight: FontWeight.w700)),
                  subtitle: const Text('Chuyển ứng dụng về chế độ Offline', style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                  onTap: () async {
                    Navigator.pop(ctx);
                    await _firebaseService.signOut();
                    await _loadProfile();
                    await _loadHistoryData();
                    setState(() {});
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          backgroundColor: AppColors.cardElevated,
                          content: Text('Đã đăng xuất tài khoản. Đang hiển thị lịch sử đo cục bộ.'),
                        ),
                      );
                    }
                  },
                ),
              ],

              ListTile(
                leading: const Icon(Icons.badge_rounded, color: AppColors.aiAccent),
                title: const Text('Hồ Sơ Sức Khỏe Bệnh Án', style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700)),
                subtitle: const Text('Xem & Sửa thể trạng, BMI, tiền sử bệnh nền', style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                trailing: const Icon(Icons.arrow_forward_ios_rounded, color: AppColors.textSecondary, size: 14),
                onTap: () async {
                  Navigator.pop(ctx);
                  final updated = await Navigator.push<MedicalProfile>(
                    context,
                    MaterialPageRoute(builder: (context) => const ProfileScreen()),
                  );
                  if (updated != null) {
                    setState(() => _medicalProfile = updated);
                  }
                },
              ),
              const SizedBox(height: 12),
            ],
          ),
        );
      },
    );
  }

  void _showCriticalAlertSnackBar() {
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.cardElevated,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: AppColors.danger, width: 1.5),
        ),
        duration: const Duration(seconds: 6),
        content: const Row(
          children: [
            Icon(Icons.emergency_rounded, color: AppColors.danger, size: 28),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'CẢNH BÁO: TĂNG HUYẾT ÁP KHẨN CẤP!',
                    style: TextStyle(
                      color: AppColors.danger,
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.3,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Chỉ số vượt mức 180/120 mmHg! Vui lòng liên hệ hỗ trợ y tế ngay lập tức.',
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showDangerAlertSnackBar() {
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.cardElevated,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: AppColors.warning, width: 1.5),
        ),
        duration: const Duration(seconds: 4),
        content: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: AppColors.warning, size: 26),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'CẢNH BÁO SỨC KHỎE!',
                    style: TextStyle(color: AppColors.warning, fontSize: 13, fontWeight: FontWeight.w900),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Huyết áp của bạn đang ở mức cao (>= 140/90 mmHg), vui lòng theo dõi thêm!',
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showSuccessSnackBar(int sys, int dia, int pulse) {
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.cardElevated,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: AppColors.primary, width: 1),
        ),
        content: Row(
          children: [
            const Icon(Icons.check_circle_rounded, color: AppColors.primary, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Đã lưu: $sys/$dia mmHg - $pulse BPM',
                style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  // ==========================================================================
  // 3. LOGIC MÔI TRƯỜNG THÔNG MINH
  // ==========================================================================

  Future<void> _loadEnvironmentData({bool showErrorSnackBar = true}) async {
    if (!mounted) return;
    setState(() => _isEnvironmentLoading = true);

    try {
      final envData = await _environmentService.getLiveEnvironmentData();
      if (mounted) {
        setState(() {
          _environmentData = envData;
          _isEnvironmentLoading = false;
        });

        final envLog = EnvironmentLog(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          temperature: envData.temperature,
          aqi: envData.aqi,
          timestamp: DateTime.now(),
          isSynced: false,
        );
        await _sqliteService.insertEnvironmentLog(envLog);
        _syncFirebaseInBackground();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isEnvironmentLoading = false);
        if (showErrorSnackBar) {
          _showErrorSnackBar('Cập nhật môi trường: $e');
        }
      }
    }
  }

  // ==========================================================================
  // 4. LOGIC GIẤC NGỦ (CÁ NHÂN HÓA & THEO DÕI GIÁN ĐOẠN MÀN HÌNH)
  // ==========================================================================

  Future<void> _loadSleepData() async {
    if (!mounted) return;
    setState(() => _isSleepLoading = true);

    try {
      final data = await _healthService.getSleepData();
      if (mounted) {
        setState(() {
          _sleepData = data;
          _sleepDuration = data.formattedDuration;
          _isSleepLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSleepLoading = false);
      }
    }
  }

  /// Mở BottomSheet điều chỉnh giờ ngủ, giờ dậy và số lần gián đoạn
  void _showSleepSettingsModal() {
    int tempBedHour = _sleepData.bedtimeHour;
    int tempBedMinute = _sleepData.bedtimeMinute;
    int tempWakeHour = _sleepData.wakeHour;
    int tempWakeMinute = _sleepData.wakeMinute;
    int tempInterruptions = _sleepData.interruptions;
    bool tempAutoTrack = _sleepData.autoTrackScreenOn;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        side: BorderSide(color: AppColors.border, width: 1),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final previewData = SleepData(
              bedtimeHour: tempBedHour,
              bedtimeMinute: tempBedMinute,
              wakeHour: tempWakeHour,
              wakeMinute: tempWakeMinute,
              interruptions: tempInterruptions,
              autoTrackScreenOn: tempAutoTrack,
            );

            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 16,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Thanh kéo nhỏ trên modal
                    Center(
                      child: Container(
                        width: 44,
                        height: 4,
                        decoration: BoxDecoration(
                          color: AppColors.border,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Tiêu đề BottomSheet
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: AppColors.aiAccent.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.bedtime_rounded, color: AppColors.aiAccent, size: 22),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Cài Đặt Giấc Ngủ & Gián Đoạn',
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                'Điều chỉnh giờ ngủ, giờ dậy & số lần thức giấc',
                                style: TextStyle(color: AppColors.textSecondary, fontSize: 11.5),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    // 1. CHỌN GIỜ ĐI NGỦ & GIỜ THỨC DẬY
                    const Text(
                      'Khung giờ ngủ hằng ngày',
                      style: TextStyle(color: AppColors.textPrimary, fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        // Giờ đi ngủ
                        Expanded(
                          child: InkWell(
                            onTap: () async {
                              final picked = await showTimePicker(
                                context: ctx,
                                initialTime: TimeOfDay(hour: tempBedHour, minute: tempBedMinute),
                                builder: (context, child) => _buildDarkTimePickerTheme(context, child!),
                              );
                              if (picked != null) {
                                setModalState(() {
                                  tempBedHour = picked.hour;
                                  tempBedMinute = picked.minute;
                                });
                              }
                            },
                            borderRadius: BorderRadius.circular(14),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              decoration: BoxDecoration(
                                color: AppColors.cardElevated,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: AppColors.border),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Row(
                                    children: [
                                      Icon(Icons.nightlight_round, color: AppColors.aiAccent, size: 16),
                                      SizedBox(width: 6),
                                      Text('Giờ đi ngủ', style: TextStyle(color: AppColors.textSecondary, fontSize: 11)),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    '${tempBedHour.toString().padLeft(2, '0')}:${tempBedMinute.toString().padLeft(2, '0')}',
                                    style: const TextStyle(
                                      color: AppColors.textPrimary,
                                      fontSize: 18,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),

                        // Giờ thức dậy
                        Expanded(
                          child: InkWell(
                            onTap: () async {
                              final picked = await showTimePicker(
                                context: ctx,
                                initialTime: TimeOfDay(hour: tempWakeHour, minute: tempWakeMinute),
                                builder: (context, child) => _buildDarkTimePickerTheme(context, child!),
                              );
                              if (picked != null) {
                                setModalState(() {
                                  tempWakeHour = picked.hour;
                                  tempWakeMinute = picked.minute;
                                });
                              }
                            },
                            borderRadius: BorderRadius.circular(14),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              decoration: BoxDecoration(
                                color: AppColors.cardElevated,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: AppColors.border),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Row(
                                    children: [
                                      Icon(Icons.wb_sunny_rounded, color: AppColors.secondary, size: 16),
                                      SizedBox(width: 6),
                                      Text('Giờ thức dậy', style: TextStyle(color: AppColors.textSecondary, fontSize: 11)),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    '${tempWakeHour.toString().padLeft(2, '0')}:${tempWakeMinute.toString().padLeft(2, '0')}',
                                    style: const TextStyle(
                                      color: AppColors.textPrimary,
                                      fontSize: 18,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    // 2. SỐ LẦN THỨC GIẤC / BẬT MÀN HÌNH ĐIỆN THOẠI
                    const Text(
                      'Số lần gián đoạn / thức giấc giữa đêm',
                      style: TextStyle(color: AppColors.textPrimary, fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Tính theo số lần bạn thức giấc hoặc mở màn hình điện thoại trong đêm.',
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 11),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: AppColors.cardElevated,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: AppColors.warning.withValues(alpha: 0.12),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(Icons.phonelink_ring_rounded, color: AppColors.warning, size: 18),
                              ),
                              const SizedBox(width: 10),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '$tempInterruptions lần thức giấc',
                                    style: const TextStyle(
                                      color: AppColors.textPrimary,
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  Text(
                                    tempInterruptions == 0
                                        ? 'Giấc ngủ sâu liền mạch'
                                        : 'Ước tính gián đoạn ~${previewData.awakeMinutes} phút',
                                    style: const TextStyle(color: AppColors.textSecondary, fontSize: 11),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          Row(
                            children: [
                              IconButton(
                                icon: const Icon(Icons.remove_circle_outline_rounded, color: AppColors.textSecondary),
                                onPressed: tempInterruptions > 0
                                    ? () => setModalState(() => tempInterruptions--)
                                    : null,
                              ),
                              Container(
                                constraints: const BoxConstraints(minWidth: 28),
                                alignment: Alignment.center,
                                child: Text(
                                  '$tempInterruptions',
                                  style: const TextStyle(
                                    color: AppColors.textPrimary,
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.add_circle_outline_rounded, color: AppColors.primary),
                                onPressed: tempInterruptions < 10
                                    ? () => setModalState(() => tempInterruptions++)
                                    : null,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // 3. TỰ ĐỘNG ĐẾM KHI BẬT MÁY
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.cardElevated.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.border.withValues(alpha: 0.5)),
                      ),
                      child: SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: tempAutoTrack,
                        activeColor: AppColors.aiAccent,
                        title: const Text(
                          'Tự động đếm khi mở máy trong đêm',
                          style: TextStyle(color: AppColors.textPrimary, fontSize: 12.5, fontWeight: FontWeight.w600),
                        ),
                        subtitle: const Text(
                          'Tự động tăng số lần gián đoạn khi bật sáng màn hình điện thoại trong khung giờ ngủ.',
                          style: TextStyle(color: AppColors.textSecondary, fontSize: 10.5),
                        ),
                        onChanged: (val) => setModalState(() => tempAutoTrack = val),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // 4. BẢNG XEM TRƯỚC TỔNG KẾT (LIVE PREVIEW)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          Column(
                            children: [
                              const Text('Nằm trên giường', style: TextStyle(color: AppColors.textSecondary, fontSize: 10.5)),
                              const SizedBox(height: 4),
                              Text(
                                '${previewData.totalMinutesInBed ~/ 60}h ${(previewData.totalMinutesInBed % 60).toString().padLeft(2, '0')}m',
                                style: const TextStyle(color: AppColors.textPrimary, fontSize: 13, fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                          Container(width: 1, height: 26, color: AppColors.border),
                          Column(
                            children: [
                              const Text('Ngủ thực tế', style: TextStyle(color: AppColors.textSecondary, fontSize: 10.5)),
                              const SizedBox(height: 4),
                              Text(
                                previewData.formattedDuration,
                                style: const TextStyle(color: AppColors.aiAccent, fontSize: 14, fontWeight: FontWeight.w900),
                              ),
                            ],
                          ),
                          Container(width: 1, height: 26, color: AppColors.border),
                          Column(
                            children: [
                              const Text('Chất lượng', style: TextStyle(color: AppColors.textSecondary, fontSize: 10.5)),
                              const SizedBox(height: 4),
                              Text(
                                previewData.qualityCategory,
                                style: TextStyle(
                                  color: previewData.isLackOfSleep ? AppColors.warning : AppColors.success,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    // NÚT LƯU CẬP NHẬT
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.aiAccent,
                          foregroundColor: const Color(0xFF0B1220),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          elevation: 0,
                        ),
                        icon: const Icon(Icons.check_rounded, size: 18),
                        label: const Text(
                          'Lưu Cập Nhật Giấc Ngủ',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                        ),
                        onPressed: () async {
                          final newSleepData = previewData.copyWith(lastUpdated: DateTime.now());
                          await newSleepData.saveToPrefs();
                          setState(() {
                            _sleepData = newSleepData;
                            _sleepDuration = newSleepData.formattedDuration;
                          });
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                backgroundColor: AppColors.cardElevated,
                                behavior: SnackBarBehavior.floating,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  side: const BorderSide(color: AppColors.border),
                                ),
                                content: Row(
                                  children: [
                                    const Icon(Icons.bedtime_rounded, color: AppColors.aiAccent, size: 20),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        'Đã cập nhật: ${newSleepData.formattedDuration} (${newSleepData.interruptions} lần thức giấc)',
                                        style: const TextStyle(color: AppColors.textPrimary, fontSize: 12.5),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildDarkTimePickerTheme(BuildContext context, Widget child) {
    return Theme(
      data: ThemeData.dark().copyWith(
        colorScheme: const ColorScheme.dark(
          primary: AppColors.aiAccent,
          onPrimary: Color(0xFF0B1220),
          surface: AppColors.card,
          onSurface: AppColors.textPrimary,
        ),
      ),
      child: child,
    );
  }

  // ==========================================================================
  // 5. LOGIC AI GEMINI (ĐÃ NHÚNG MEDICAL PROFILE & CHI TIẾT GIẤC NGỦ)
  // ==========================================================================

  Future<void> _handleAiAnalysis() async {
    if (_isAiAnalyzing) return;

    setState(() => _isAiAnalyzing = true);

    final currentRecord = _records.isNotEmpty
        ? _records.last
        : BloodPressureRecord(
            id: 'temp',
            systolic: _currentSystolic,
            diastolic: _currentDiastolic,
            heartRate: _currentPulse,
            timestamp: DateTime.now(),
            note: _noteController.text.trim(),
          );

    try {
      final analysisResult = await _aiService.analyzeHealthAndEnvironment(
        bpRecord: currentRecord,
        envData: _environmentData,
        sleepDuration: _sleepData.detailedSummary,
        profile: _medicalProfile,
      ).timeout(const Duration(seconds: 3));

      if (mounted) {
        setState(() {
          _isAiAnalyzing = false;
          _latestAiSummary = analysisResult;
        });
        _showAiResultDialog(analysisResult);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isAiAnalyzing = false);
        _showErrorSnackBar('Lỗi phân tích AI: $e');
      }
    }
  }

  void _showAiResultDialog(String content) {
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (context) {
        return AlertDialog(
          backgroundColor: AppColors.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: AppColors.border, width: 1.2),
          ),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.primary.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.auto_awesome_rounded, color: AppColors.primary, size: 22),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Cố vấn Y tế Gemini AI',
                      style: TextStyle(color: AppColors.textPrimary, fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    Text(
                      'Cá nhân hóa theo Bệnh án & Thể trạng',
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ],
          ),
          content: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.55,
            ),
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.cardElevated,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: Text(
                  content,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 13.5,
                    height: 1.5,
                  ),
                ),
              ),
            ),
          ),
          actions: [
            TextButton.icon(
              onPressed: () {
                Navigator.pop(context);
                _showGeminiApiKeyDialog(context);
              },
              icon: const Icon(Icons.vpn_key_rounded, size: 15, color: AppColors.secondary),
              label: const Text('Cấu hình API Key', style: TextStyle(color: AppColors.secondary, fontSize: 12.5, fontWeight: FontWeight.w700)),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Đóng', style: TextStyle(color: AppColors.textSecondary, fontWeight: FontWeight.w600)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                elevation: 0,
              ),
              onPressed: () => Navigator.pop(context),
              child: const Text('Đã hiểu', style: TextStyle(color: Color(0xFF0B1220), fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );
  }

  void _showGeminiApiKeyDialog(BuildContext context) async {
    final currentKey = await _aiService.getApiKey();
    final keyController = TextEditingController(text: currentKey);
    bool isTesting = false;

    if (!context.mounted) return;

    showDialog(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final hasKey = _hasGeminiApiKey || currentKey.isNotEmpty;
            return AlertDialog(
              backgroundColor: AppColors.card,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: const BorderSide(color: AppColors.border, width: 1.2),
              ),
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.vpn_key_rounded, color: AppColors.primary, size: 22),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Cấu hình Gemini AI',
                          style: TextStyle(color: AppColors.textPrimary, fontSize: 17, fontWeight: FontWeight.bold),
                        ),
                        Text(
                          'Google Generative AI Live Key',
                          style: TextStyle(color: AppColors.textSecondary, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: (hasKey ? AppColors.success : AppColors.secondary).withOpacity(0.12),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: (hasKey ? AppColors.success : AppColors.secondary).withOpacity(0.3)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            hasKey ? Icons.check_circle_rounded : Icons.info_outline_rounded,
                            color: hasKey ? AppColors.success : AppColors.secondary,
                            size: 14,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            hasKey ? 'Đã kích hoạt Gemini Live API' : 'Đang dùng Chế độ AI Y tế Nội bộ',
                            style: TextStyle(
                              color: hasKey ? AppColors.success : AppColors.secondary,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Google Gemini API Key:',
                      style: TextStyle(color: AppColors.textPrimary, fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: keyController,
                      style: const TextStyle(color: AppColors.textPrimary, fontSize: 13.5),
                      decoration: InputDecoration(
                        hintText: 'Dán mã API Key vào đây (AQ... hoặc AIzaSy...)',
                        hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 13),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        filled: true,
                        fillColor: AppColors.cardElevated,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.border)),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.border)),
                        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.primary)),
                        suffixIcon: keyController.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear_rounded, color: AppColors.textSecondary, size: 18),
                                onPressed: () => setDialogState(() => keyController.clear()),
                              )
                            : null,
                      ),
                      onChanged: (_) => setDialogState(() {}),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      '💡 Nhận API Key hoàn toàn miễn phí tại:\n👉 aistudio.google.com/app/apikey\n(Đăng nhập tài khoản Google và nhấn Create API key).',
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 11.5, height: 1.45),
                    ),
                  ],
                ),
              ),
              actions: [
                if (hasKey)
                  TextButton(
                    onPressed: isTesting
                        ? null
                        : () async {
                            await _aiService.clearApiKey();
                            await _checkGeminiKeyStatus();
                            if (context.mounted) {
                              Navigator.pop(dialogCtx);
                              ScaffoldMessenger.of(this.context).showSnackBar(
                                const SnackBar(
                                  backgroundColor: AppColors.cardElevated,
                                  content: Text('Đã gỡ API Key, chuyển về Chế độ AI Y tế Nội bộ.'),
                                ),
                              );
                            }
                          },
                    child: const Text('Gỡ Key', style: TextStyle(color: AppColors.danger)),
                  ),
                TextButton(
                  onPressed: () => Navigator.pop(dialogCtx),
                  child: const Text('Đóng', style: TextStyle(color: AppColors.textSecondary)),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: const Color(0xFF0B1220),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: isTesting
                      ? null
                      : () async {
                          final newKey = keyController.text.trim();
                          if (newKey.isEmpty) {
                            ScaffoldMessenger.of(this.context).showSnackBar(
                              const SnackBar(content: Text('Vui lòng nhập API Key.')),
                            );
                            return;
                          }
                          setDialogState(() => isTesting = true);
                          final isValid = await _aiService.testApiKey(newKey);
                          setDialogState(() => isTesting = false);

                          if (isValid) {
                            await _aiService.saveApiKey(newKey);
                            await _checkGeminiKeyStatus();
                            if (context.mounted) {
                              Navigator.pop(dialogCtx);
                              ScaffoldMessenger.of(this.context).showSnackBar(
                                const SnackBar(
                                  backgroundColor: AppColors.cardElevated,
                                  content: Text('🎉 Kết nối thành công với Google Gemini Live API!'),
                                ),
                              );
                            }
                          } else {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  backgroundColor: AppColors.cardElevated,
                                  content: Text('⚠️ Không thể xác thực API Key với Gemini. Vui lòng kiểm tra lại mã.'),
                                ),
                              );
                            }
                          }
                        },
                  child: isTesting
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF0B1220)))
                      : const Text('Kiểm tra & Lưu', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showErrorSnackBar(String message) {
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.cardElevated,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: AppColors.danger, width: 1),
        ),
        content: Row(
          children: [
            const Icon(Icons.info_outline_rounded, color: AppColors.danger, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(message, style: const TextStyle(color: AppColors.textPrimary, fontSize: 12)),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================================================
  // GETTERS TÍNH TOÁN DỮ LIỆU BIỂU ĐỒ (7 NGÀY / 30 NGÀY)
  // ==========================================================================
  List<BloodPressureRecord> get _filteredChartRecords {
    if (_records.isEmpty) return [];
    if (_chartDaysFilter == 7) {
      return _records.length > 7 ? _records.sublist(_records.length - 7) : _records;
    } else {
      return _records.length > 30 ? _records.sublist(_records.length - 30) : _records;
    }
  }

  List<FlSpot> get _systolicSpots {
    final recent = _filteredChartRecords;
    if (recent.isEmpty) return [];

    return List.generate(recent.length, (index) {
      return FlSpot(index.toDouble(), recent[index].systolic.toDouble());
    });
  }

  List<FlSpot> get _diastolicSpots {
    final recent = _filteredChartRecords;
    if (recent.isEmpty) return [];

    return List.generate(recent.length, (index) {
      return FlSpot(index.toDouble(), recent[index].diastolic.toDouble());
    });
  }

  // ==========================================================================
  // BUILD GIAO DIỆN CHÍNH
  // ==========================================================================
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: _isLoading
            ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
            : RefreshIndicator(
                color: AppColors.primary,
                backgroundColor: AppColors.card,
                onRefresh: () async {
                  await Future.wait([
                    _loadProfile(),
                    _loadEnvironmentData(showErrorSnackBar: true),
                    _loadSleepData(),
                    _syncFirebaseInBackground(),
                  ]);
                },
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                  padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 1. Header: Lời chào, Ngày tháng & Avatar
                      _HeaderSection(
                        profileName: _firebaseService.isLoggedIn
                            ? _firebaseService.userDisplayName
                            : _medicalProfile.fullName,
                        onAvatarTap: () => _showAccountBottomSheet(context),
                      ),
                      const SizedBox(height: 18),

                      // === THANH ĐIỀU HƯỚNG NHANH 4 CHỨC NĂNG ===
                      _buildQuickFeatureBar(context),
                      const SizedBox(height: 20),

                      // 2. KHU VỰC 1: BIỂU ĐỒ HUYẾT ÁP – BLOOD PRESSURE MONITOR (Phong cách Turing V2)
                      _BloodPressureCard(
                        formKey: _formKey,
                        systolicController: _systolicController,
                        diastolicController: _diastolicController,
                        pulseController: _pulseController,
                        noteController: _noteController,
                        chartRecords: _filteredChartRecords,
                        systolicSpots: _systolicSpots,
                        diastolicSpots: _diastolicSpots,
                        currentSystolic: _currentSystolic,
                        currentDiastolic: _currentDiastolic,
                        currentPulse: _currentPulse,
                        evaluation: _currentEvaluation,
                        selectedDays: _chartDaysFilter,
                        onDaysFilterChanged: (days) => setState(() => _chartDaysFilter = days),
                        onSave: _handleSaveRecord,
                      ),
                      const SizedBox(height: 18),

                      // 3. KHU VỰC 2: AI HEALTH INSIGHT – THẺ PHÂN TÍCH AI (Phong cách AI Health Tracker)
                      _AiAssistantCard(
                        isAnalyzing: _isAiAnalyzing,
                        latestSummary: _latestAiSummary,
                        currentSystolic: _currentSystolic,
                        currentDiastolic: _currentDiastolic,
                        sleepDuration: _sleepDuration,
                        envData: _environmentData,
                        hasApiKey: _hasGeminiApiKey,
                        onConfigTap: () => _showGeminiApiKeyDialog(context),
                        onTap: _handleAiAnalysis,
                      ),
                      const SizedBox(height: 18),

                      // 4. KHU VỰC 3: GIẤC NGỦ & MÔI TRƯỜNG (Phong cách Fitness App Dashboard)
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: _SleepCard(
                                sleepData: _sleepData,
                                isLoading: _isSleepLoading,
                                onTap: _showSleepSettingsModal,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _EnvironmentCard(
                                data: _environmentData,
                                isLoading: _isEnvironmentLoading,
                                onRefresh: () => _loadEnvironmentData(showErrorSnackBar: true),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
      ),
      floatingActionButton: _buildAiAssistantFab(context),
    );
  }

  /// Nút bấm nổi AI Health Assistant (Gradient Teal #2DD4BF & Lavender #A78BFA)
  Widget _buildAiAssistantFab(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(30),
        boxShadow: [
          BoxShadow(
            color: AppColors.aiAccent.withValues(alpha: 0.35),
            blurRadius: 16,
            spreadRadius: 1,
            offset: const Offset(0, 4),
          ),
        ],
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF2DD4BF), // Primary Teal
            Color(0xFFA78BFA), // Lavender AI Accent
          ],
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            HapticFeedback.lightImpact();
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const AiHealthAssistantScreen()),
            );
          },
          borderRadius: BorderRadius.circular(30),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(5),
                  decoration: const BoxDecoration(
                    color: Color(0xFF0B1220),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.auto_awesome_rounded,
                    color: AppColors.primary,
                    size: 17,
                  ),
                ),
                const SizedBox(width: 8),
                const Text(
                  'AI Health Assistant',
                  style: TextStyle(
                    color: Color(0xFF0B1220),
                    fontWeight: FontWeight.w900,
                    fontSize: 13,
                    letterSpacing: -0.2,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Thanh phím tắt 5 mô-đun chức năng: Cuộn ngang mượt mà (Horizontal Scroll), chống tràn tuyệt đối
  Widget _buildQuickFeatureBar(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      clipBehavior: Clip.none,
      child: Row(
        children: [
          _buildQuickActionButton(
            icon: Icons.badge_rounded,
            label: 'Hồ Sơ Y Tế',
            onTap: () async {
              final updated = await Navigator.push<MedicalProfile>(
                context,
                MaterialPageRoute(builder: (context) => const ProfileScreen()),
              );
              if (updated != null) {
                setState(() => _medicalProfile = updated);
              }
            },
          ),
          const SizedBox(width: 10),
          _buildQuickActionButton(
            icon: Icons.history_rounded,
            label: 'Lịch Sử Đo',
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const HistoryScreen()),
              );
            },
          ),
          const SizedBox(width: 10),
          _buildQuickActionButton(
            icon: Icons.medication_rounded,
            label: 'Uống Thuốc',
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const MedicationScreen()),
              );
            },
          ),
          const SizedBox(width: 10),
          _buildQuickActionButton(
            icon: Icons.public_rounded,
            label: 'Môi Trường',
            iconColor: AppColors.secondary,
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const EnvironmentScreen()),
              );
            },
          ),
          const SizedBox(width: 10),
          _buildQuickActionButton(
            icon: Icons.picture_as_pdf_rounded,
            label: 'Xuất Báo Cáo',
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => PdfPreviewScreen(
                    records: _records,
                    profile: _medicalProfile,
                  ),
                ),
              );
            },
          ),
          const SizedBox(width: 10),
          _buildQuickActionButton(
            icon: Icons.auto_awesome_rounded,
            iconColor: AppColors.aiAccent,
            label: 'Trợ Lý AI',
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const AiHealthAssistantScreen()),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActionButton({
    required IconData icon,
    required String label,
    Color? iconColor,
    required VoidCallback onTap,
  }) {
    final effectiveColor = iconColor ?? AppColors.primary;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          width: 88,
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border, width: 1.2),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: effectiveColor.withOpacity(0.14),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: effectiveColor.withOpacity(0.4), width: 1.2),
                ),
                child: Icon(icon, color: effectiveColor, size: 22),
              ),
              const SizedBox(height: 8),
              Text(
                label,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// 1. HEADER SECTION WIDGET
// ============================================================================
class _HeaderSection extends StatelessWidget {
  final String profileName;
  final VoidCallback onAvatarTap;

  const _HeaderSection({
    required this.profileName,
    required this.onAvatarTap,
  });

  String _getFormattedDate() {
    final now = DateTime.now();
    const weekdays = [
      'Chủ Nhật',
      'Thứ Hai',
      'Thứ Ba',
      'Thứ Tư',
      'Thứ Năm',
      'Thứ Sáu',
      'Thứ Bảy',
    ];
    final dayName = weekdays[now.weekday % 7];
    final day = now.day.toString().padLeft(2, '0');
    final month = now.month.toString().padLeft(2, '0');
    final year = now.year;
    return '$dayName, $day/$month/$year';
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Lời chào & Ngày tháng
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Xin chào, $profileName',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  const Icon(Icons.calendar_today_rounded, size: 14, color: AppColors.textSecondary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _getFormattedDate(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        // Avatar tài khoản
        GestureDetector(
          onTap: onAvatarTap,
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.cardElevated,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.primary.withOpacity(0.6), width: 1.8),
            ),
            child: const Center(
              child: Icon(Icons.person_rounded, color: AppColors.primary, size: 22),
            ),
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// 2. KHU VỰC 1: BIỂU ĐỒ HUYẾT ÁP – BLOOD PRESSURE MONITOR
// Phong cách tham khảo: Turing V2 – AI Smart Healthcare App
// ============================================================================
class _BloodPressureCard extends StatelessWidget {
  final GlobalKey<FormState> formKey;
  final TextEditingController systolicController;
  final TextEditingController diastolicController;
  final TextEditingController pulseController;
  final TextEditingController noteController;
  final List<BloodPressureRecord> chartRecords;
  final List<FlSpot> systolicSpots;
  final List<FlSpot> diastolicSpots;
  final int currentSystolic;
  final int currentDiastolic;
  final int currentPulse;
  final BloodPressureEvaluation evaluation;
  final int selectedDays;
  final ValueChanged<int> onDaysFilterChanged;
  final VoidCallback onSave;

  const _BloodPressureCard({
    required this.formKey,
    required this.systolicController,
    required this.diastolicController,
    required this.pulseController,
    required this.noteController,
    required this.chartRecords,
    required this.systolicSpots,
    required this.diastolicSpots,
    required this.currentSystolic,
    required this.currentDiastolic,
    required this.currentPulse,
    required this.evaluation,
    required this.selectedDays,
    required this.onDaysFilterChanged,
    required this.onSave,
  });

  @override
  Widget build(BuildContext context) {
    final double maxX = chartRecords.isEmpty
        ? 6.0
        : (chartRecords.length - 1).toDouble().clamp(1.0, 30.0);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border, width: 1),
      ),
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Header: Tiêu đề + Bộ lọc thời gian 7 ngày / 30 ngày (Dribbble Turing V2 style)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: AppColors.primary.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.monitor_heart_rounded, color: AppColors.primary, size: 20),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Chỉ Số Huyết Áp',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.2,
                            ),
                          ),
                          Text(
                            'Blood Pressure Monitor',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),

              // Bộ lọc 7 ngày / 30 ngày dạng Segmented Pill
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: AppColors.cardElevated,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildTimeFilterPill('7 ngày', 7),
                    _buildTimeFilterPill('30 ngày', 30),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // 2. Ba thông số sức khỏe cốt lõi (Systolic, Diastolic, Heart Rate)
          // Typography phân cấp rõ ràng, số liệu nổi bật, độ tương phản cao
          Form(
            key: formKey,
            child: Column(
              children: [
                Row(
                  children: [
                    // Tâm thu (Systolic - Cyan Blue #38BDF8)
                    Expanded(
                      child: _buildMetricInputBox(
                        controller: systolicController,
                        label: 'Tâm thu',
                        subLabel: 'SYS • mmHg',
                        accentColor: AppColors.secondary,
                        icon: Icons.arrow_upward_rounded,
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return 'Thiếu';
                          final val = int.tryParse(v.trim());
                          if (val == null || val < 50 || val > 260) return 'Sai';
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 8),

                    // Tâm trương (Diastolic - Lavender #A78BFA)
                    Expanded(
                      child: _buildMetricInputBox(
                        controller: diastolicController,
                        label: 'Tâm trương',
                        subLabel: 'DIA • mmHg',
                        accentColor: AppColors.aiAccent,
                        icon: Icons.arrow_downward_rounded,
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return 'Thiếu';
                          final val = int.tryParse(v.trim());
                          if (val == null || val < 30 || val > 160) return 'Sai';
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 8),

                    // Nhịp tim (Heart Rate - Primary Teal #2DD4BF)
                    Expanded(
                      child: _buildMetricInputBox(
                        controller: pulseController,
                        label: 'Nhịp tim',
                        subLabel: 'PUL • BPM',
                        accentColor: AppColors.primary,
                        icon: Icons.favorite_rounded,
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return 'Thiếu';
                          final val = int.tryParse(v.trim());
                          if (val == null || val < 30 || val > 220) return 'Sai';
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // Ô nhập Ghi chú triệu chứng + Nút Lưu Xanh Ngọc #2DD4BF
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: noteController,
                        inputFormatters: const [VietnameseTelexFormatter()],
                        style: const TextStyle(color: AppColors.textPrimary, fontSize: 15),
                        decoration: InputDecoration(
                          hintText: 'Ghi chú (sau ăn, mệt mỏi...)',
                          hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 14),
                          prefixIcon: const Icon(Icons.edit_note_rounded, color: AppColors.primary, size: 22),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                          filled: true,
                          fillColor: AppColors.cardElevated,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(color: AppColors.border),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(color: AppColors.border),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      height: 50,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: const Color(0xFF0B1220),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          elevation: 0,
                        ),
                        onPressed: onSave,
                        icon: const Icon(Icons.check_circle_rounded, color: Color(0xFF0B1220), size: 18),
                        label: const Text(
                          'Lưu',
                          style: TextStyle(
                            color: Color(0xFF0B1220),
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.3,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // 3. Đánh giá Tình trạng Sức khỏe (Nhấp nháy khi khẩn cấp)
          _BlinkingStatusWidget(evaluation: evaluation),
          const SizedBox(height: 16),

          // 4. Chú giải màu sắc biểu đồ
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    _buildLegendItem(AppColors.secondary, 'Tâm thu (SYS)'),
                    _buildLegendItem(AppColors.aiAccent, 'Tâm trương (DIA)'),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '${chartRecords.length} lần đo gần nhất',
                style: const TextStyle(color: AppColors.textSecondary, fontSize: 11),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 5. BIỂU ĐỒ HUYẾT ÁP FL_CHART NÂNG CẤP CAO CẤP
          SizedBox(
            height: 215,
            child: systolicSpots.isEmpty
                ? Container(
                    decoration: BoxDecoration(
                      color: AppColors.cardElevated.withOpacity(0.5),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.border.withOpacity(0.6)),
                    ),
                    child: const Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.show_chart_rounded, color: AppColors.textSecondary, size: 36),
                          SizedBox(height: 8),
                          Text(
                            'Chưa có dữ liệu đo trong khoảng này',
                            style: TextStyle(color: AppColors.textPrimary, fontSize: 13, fontWeight: FontWeight.w600),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Hãy nhập chỉ số đầu tiên và nhấn Lưu ở trên',
                            style: TextStyle(color: AppColors.textSecondary, fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                  )
                : LineChart(
                    LineChartData(
                      minX: 0,
                      maxX: maxX,
                      minY: 40,
                      maxY: 180,
                      borderData: FlBorderData(show: false),
                      // Tooltip tương tác hiển thị Ngày giờ, Tâm thu, Tâm trương, Nhịp tim
                      lineTouchData: LineTouchData(
                        enabled: true,
                        handleBuiltInTouches: true,
                        touchTooltipData: LineTouchTooltipData(
                          getTooltipColor: (spot) => AppColors.cardElevated,
                          tooltipBorder: const BorderSide(color: AppColors.border, width: 1),
                          tooltipRoundedRadius: 12,
                          tooltipPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          fitInsideHorizontally: true,
                          fitInsideVertically: true,
                          getTooltipItems: (List<LineBarSpot> touchedBarSpots) {
                            if (touchedBarSpots.isEmpty) return [];

                            final int spotIndex = touchedBarSpots.first.x.toInt();
                            if (spotIndex < 0 || spotIndex >= chartRecords.length) return [];

                            final record = chartRecords[spotIndex];
                            final day = record.timestamp.day.toString().padLeft(2, '0');
                            final month = record.timestamp.month.toString().padLeft(2, '0');
                            final hour = record.timestamp.hour.toString().padLeft(2, '0');
                            final minute = record.timestamp.minute.toString().padLeft(2, '0');

                            return touchedBarSpots.map((barSpot) {
                              if (barSpot.barIndex == 0) {
                                return LineTooltipItem(
                                  'Ngày $day/$month • $hour:$minute\n',
                                  const TextStyle(
                                    color: AppColors.textSecondary,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w500,
                                    height: 1.3,
                                  ),
                                  children: [
                                    TextSpan(
                                      text: 'Tâm thu: ${record.systolic} mmHg\n',
                                      style: const TextStyle(
                                        color: AppColors.secondary,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    TextSpan(
                                      text: 'Tâm trương: ${record.diastolic} mmHg\n',
                                      style: const TextStyle(
                                        color: AppColors.aiAccent,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    TextSpan(
                                      text: 'Nhịp tim: ${record.heartRate} BPM',
                                      style: const TextStyle(
                                        color: AppColors.primary,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                );
                              }
                              return null;
                            }).toList();
                          },
                        ),
                      ),
                      gridData: FlGridData(
                        show: true,
                        drawVerticalLine: false,
                        horizontalInterval: 30,
                        getDrawingHorizontalLine: (value) => const FlLine(
                          color: AppColors.border,
                          strokeWidth: 1,
                          dashArray: [4, 4],
                        ),
                      ),
                      titlesData: FlTitlesData(
                        rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                        // Trục tung: Các mốc huyết áp chuẩn (60, 90, 120, 150, 180)
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 32,
                            interval: 30,
                            getTitlesWidget: (value, meta) {
                              if (value >= 60 && value <= 180 && value % 30 == 0) {
                                return Text(
                                  '${value.toInt()}',
                                  style: const TextStyle(
                                    color: AppColors.textSecondary,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                );
                              }
                              return const SizedBox.shrink();
                            },
                          ),
                        ),
                        // Trục hoành: Ngày đo
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 26,
                            interval: (chartRecords.length > 10) ? 2 : 1,
                            getTitlesWidget: (value, meta) {
                              final int index = value.toInt();
                              if (index >= 0 && index < chartRecords.length) {
                                final record = chartRecords[index];
                                final isLatest = index == chartRecords.length - 1;
                                final day = record.timestamp.day.toString().padLeft(2, '0');
                                final month = record.timestamp.month.toString().padLeft(2, '0');
                                final label = isLatest ? 'H.nay' : '$day/$month';

                                return Padding(
                                  padding: const EdgeInsets.only(top: 6.0),
                                  child: Text(
                                    label,
                                    style: TextStyle(
                                      color: isLatest ? AppColors.primary : AppColors.textSecondary,
                                      fontSize: 10,
                                      fontWeight: isLatest ? FontWeight.w800 : FontWeight.w500,
                                    ),
                                  ),
                                );
                              }
                              return const SizedBox.shrink();
                            },
                          ),
                        ),
                      ),
                      lineBarsData: [
                        // Đường Tâm thu (Cyan Blue #38BDF8)
                        LineChartBarData(
                          spots: systolicSpots,
                          isCurved: true,
                          curveSmoothness: 0.35,
                          color: AppColors.secondary,
                          barWidth: 3.0,
                          isStrokeCapRound: true,
                          dotData: FlDotData(
                            show: true,
                            getDotPainter: (spot, percent, barData, index) => FlDotCirclePainter(
                              radius: 3.8,
                              color: AppColors.secondary,
                              strokeWidth: 2,
                              strokeColor: AppColors.card,
                            ),
                          ),
                          belowBarData: BarAreaData(
                            show: true,
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                AppColors.secondary.withOpacity(0.18),
                                AppColors.secondary.withOpacity(0.0),
                              ],
                            ),
                          ),
                        ),
                        // Đường Tâm trương (Lavender #A78BFA)
                        LineChartBarData(
                          spots: diastolicSpots,
                          isCurved: true,
                          curveSmoothness: 0.35,
                          color: AppColors.aiAccent,
                          barWidth: 2.8,
                          isStrokeCapRound: true,
                          dotData: FlDotData(
                            show: true,
                            getDotPainter: (spot, percent, barData, index) => FlDotCirclePainter(
                              radius: 3.2,
                              color: AppColors.aiAccent,
                              strokeWidth: 1.8,
                              strokeColor: AppColors.card,
                            ),
                          ),
                          belowBarData: BarAreaData(
                            show: true,
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                AppColors.aiAccent.withOpacity(0.12),
                                AppColors.aiAccent.withOpacity(0.0),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildTimeFilterPill(String text, int days) {
    final bool isSelected = selectedDays == days;
    return GestureDetector(
      onTap: () => onDaysFilterChanged(days),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary.withOpacity(0.18) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected ? AppColors.primary.withOpacity(0.5) : Colors.transparent,
            width: 1,
          ),
        ),
        child: Text(
          text,
          style: TextStyle(
            color: isSelected ? AppColors.primary : AppColors.textSecondary,
            fontSize: 11.5,
            fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _buildMetricInputBox({
    required TextEditingController controller,
    required String label,
    required String subLabel,
    required Color accentColor,
    required IconData icon,
    required String? Function(String?) validator,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
      decoration: BoxDecoration(
        color: AppColors.cardElevated,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accentColor.withOpacity(0.4), width: 1.2),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: accentColor, size: 13),
              const SizedBox(width: 3),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: accentColor,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            subLabel,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 2),
          TextFormField(
            controller: controller,
            keyboardType: TextInputType.number,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 24,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.5,
            ),
            textAlign: TextAlign.center,
            validator: validator,
            decoration: const InputDecoration(
              isDense: true,
              contentPadding: EdgeInsets.symmetric(vertical: 2),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              errorBorder: InputBorder.none,
              filled: false,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLegendItem(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(color: AppColors.textSecondary, fontSize: 11.5, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

// ============================================================================
// WIDGET TRẠNG THÁI HUYẾT ÁP NHẤP NHÁY
// ============================================================================
class _BlinkingStatusWidget extends StatefulWidget {
  final BloodPressureEvaluation evaluation;

  const _BlinkingStatusWidget({required this.evaluation});

  @override
  State<_BlinkingStatusWidget> createState() => _BlinkingStatusWidgetState();
}

class _BlinkingStatusWidgetState extends State<_BlinkingStatusWidget> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 650));
    _animation = Tween<double>(begin: 0.35, end: 1.0).animate(_controller);

    if (widget.evaluation.isCritical) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant _BlinkingStatusWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.evaluation.isCritical) {
      if (!_controller.isAnimating) {
        _controller.repeat(reverse: true);
      }
    } else {
      if (_controller.isAnimating) {
        _controller.stop();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final eval = widget.evaluation;
    final isCritical = eval.isCritical;
    final statusColor = getHealthStatusColor(eval);

    Widget bannerContent = Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.cardElevated,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: statusColor.withOpacity(0.65),
          width: isCritical ? 2.0 : 1.2,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: statusColor.withOpacity(0.18),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              isCritical ? Icons.emergency_rounded : Icons.shield_rounded,
              color: statusColor,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text(
                      'TRẠNG THÁI: ',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.4,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        eval.status.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: statusColor,
                          fontWeight: FontWeight.w900,
                          fontSize: 14,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  eval.description,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    if (isCritical) {
      return AnimatedBuilder(
        animation: _animation,
        builder: (context, child) => Opacity(opacity: _animation.value, child: child),
        child: bannerContent,
      );
    }

    return bannerContent;
  }
}

// ============================================================================
// 3. KHU VỰC 2: AI HEALTH INSIGHT – THẺ PHÂN TÍCH AI
// Phong cách tham khảo: AI Health Tracker App – Dark Mode (Dribbble)
// ============================================================================
class _AiAssistantCard extends StatelessWidget {
  final bool isAnalyzing;
  final String? latestSummary;
  final int currentSystolic;
  final int currentDiastolic;
  final String sleepDuration;
  final EnvironmentData envData;
  final bool hasApiKey;
  final VoidCallback onConfigTap;
  final VoidCallback onTap;

  const _AiAssistantCard({
    required this.isAnalyzing,
    required this.latestSummary,
    required this.currentSystolic,
    required this.currentDiastolic,
    required this.sleepDuration,
    required this.envData,
    required this.hasApiKey,
    required this.onConfigTap,
    required this.onTap,
  });

  String _cleanInsightSummary(String fullText) {
    final lines = fullText.split('\n');
    final validLines = lines
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty && !l.startsWith('🩺') && !l.startsWith('💡') && !l.startsWith('⚠️'))
        .toList();

    if (validLines.isNotEmpty) {
      final firstLine = validLines.first.replaceAll('**', '').replaceAll('*', '').replaceAll('•', '').trim();
      return firstLine.length > 120 ? '${firstLine.substring(0, 117)}...' : firstLine;
    }
    return 'Chỉ số tim mạch và môi trường của bạn đã được đối chiếu chuyên sâu.';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.card,
            const Color(0xFF131D2E),
            AppColors.cardElevated,
          ],
        ),
        border: Border.all(
          color: AppColors.aiAccent.withOpacity(0.35),
          width: 1.2,
        ),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Tiêu đề & Icon AI
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      AppColors.primary.withOpacity(0.2),
                      AppColors.aiAccent.withOpacity(0.2),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: AppColors.primary.withOpacity(0.4), width: 1),
                ),
                child: const Icon(Icons.auto_awesome_rounded, color: AppColors.primary, size: 20),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'AI HEALTH INSIGHT',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.3,
                      ),
                    ),
                    Text(
                      'Trợ lý Y tế Thông minh Gemini',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),

              // Nhãn trạng thái phân tích & Nút mở cấu hình API
              InkWell(
                onTap: onConfigTap,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  decoration: BoxDecoration(
                    color: (hasApiKey ? AppColors.success : (latestSummary != null ? AppColors.primary : AppColors.aiAccent)).withOpacity(0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: (hasApiKey ? AppColors.success : (latestSummary != null ? AppColors.primary : AppColors.aiAccent)).withOpacity(0.35),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: hasApiKey ? AppColors.success : (latestSummary != null ? AppColors.primary : AppColors.aiAccent),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        hasApiKey ? 'Gemini Live ⚡' : (latestSummary != null ? 'Đã phân tích' : 'Gemini AI'),
                        style: TextStyle(
                          color: hasApiKey ? AppColors.success : (latestSummary != null ? AppColors.primary : AppColors.aiAccent),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(Icons.settings_rounded, size: 12, color: AppColors.textSecondary),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Tóm tắt phân tích sức khỏe
          if (isAnalyzing) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.cardElevated,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.border),
              ),
              child: const Row(
                children: [
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary),
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Gemini đang tổng hợp Bệnh án, Huyết áp, Giấc ngủ & Môi trường...',
                      style: TextStyle(color: AppColors.primary, fontSize: 12, fontWeight: FontWeight.w600),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ] else if (latestSummary != null) ...[
            Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: AppColors.cardElevated.withOpacity(0.8),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.primary.withOpacity(0.2)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.tips_and_updates_rounded, color: AppColors.primary, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _cleanInsightSummary(latestSummary!),
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14,
                        height: 1.45,
                        fontWeight: FontWeight.w500,
                      ),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ] else ...[
            Text(
              'Hệ thống AI tự động đối chiếu chỉ số Huyết áp ($currentSystolic/$currentDiastolic), Giấc ngủ ($sleepDuration) và Thời tiết (AQI ${envData.aqi}) theo Bệnh án cá nhân.',
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 14,
                height: 1.45,
              ),
            ),
          ],
          const SizedBox(height: 14),

          // Nút bấm Xem phân tích chi tiết / Phân tích ngay
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: isAnalyzing ? null : onTap,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
                decoration: BoxDecoration(
                  color: AppColors.cardElevated,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.primary.withOpacity(0.5), width: 1.2),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      latestSummary != null ? Icons.insights_rounded : Icons.auto_awesome_rounded,
                      color: AppColors.primary,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        latestSummary != null ? 'Xem Báo Cáo Phân Tích Chi Tiết' : 'Phân Tích Sức Khỏe Bằng AI',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.primary,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Icon(Icons.arrow_forward_ios_rounded, color: AppColors.primary, size: 14),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// 4. KHU VỰC 3: GIẤC NGỦ & MÔI TRƯỜNG
// Phong cách tham khảo: Fitness App Dashboard (Dribbble)
// ============================================================================

/// Thẻ Theo Dõi Giấc Ngủ (Sleep Tracking) - Màu nhận diện Lavender #A78BFA
class _SleepCard extends StatelessWidget {
  final SleepData sleepData;
  final bool isLoading;
  final VoidCallback onTap;

  const _SleepCard({
    required this.sleepData,
    required this.isLoading,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bool isLackOfSleep = sleepData.isLackOfSleep;
    final Color qualityColor = isLackOfSleep ? AppColors.warning : AppColors.success;
    final double progress = sleepData.progressRatio;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.border, width: 1),
        ),
        padding: const EdgeInsets.all(14.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            // Header: Icon mặt trăng hiện đại + Tiêu đề + Icon chỉnh sửa
            Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: AppColors.aiAccent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.bedtime_rounded, color: AppColors.aiAccent, size: 18),
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Giấc Ngủ',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: AppColors.textPrimary, fontSize: 15, fontWeight: FontWeight.w800),
                      ),
                      Text(
                        'Sleep Tracking',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: AppColors.textSecondary, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
                if (isLoading)
                  const SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.aiAccent),
                  )
                else
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: AppColors.cardElevated,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Icon(Icons.tune_rounded, color: AppColors.aiAccent, size: 14),
                  ),
              ],
            ),
            const SizedBox(height: 10),

            // Tag giờ ngủ & thức
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.cardElevated,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: AppColors.border.withValues(alpha: 0.5)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.schedule_rounded, color: AppColors.textSecondary, size: 12),
                  const SizedBox(width: 4),
                  Text(
                    '${sleepData.bedtimeFormatted} → ${sleepData.wakeTimeFormatted}',
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),

            // Tổng thời lượng ngủ hiển thị nổi bật
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              runSpacing: 4,
              children: [
                Text(
                  sleepData.formattedDuration,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.5,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: qualityColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: qualityColor.withValues(alpha: 0.35)),
                  ),
                  child: Text(
                    sleepData.interruptions == 0
                        ? 'Ngủ ngon'
                        : '${sleepData.interruptions} lần thức',
                    style: TextStyle(
                      color: qualityColor,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Thanh tiến trình mục tiêu giấc ngủ (Fitness progress track)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Mục tiêu 8h', style: TextStyle(color: AppColors.textSecondary, fontSize: 11, fontWeight: FontWeight.w600)),
                    Text('${(progress * 100).toInt()}%', style: const TextStyle(color: AppColors.aiAccent, fontSize: 11, fontWeight: FontWeight.bold)),
                  ],
                ),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 5,
                    backgroundColor: AppColors.cardElevated,
                    valueColor: const AlwaysStoppedAnimation<Color>(AppColors.aiAccent),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),

            // Nguồn dữ liệu & hướng dẫn bấm
            const Row(
              children: [
                Icon(Icons.touch_app_rounded, color: AppColors.aiAccent, size: 11),
                SizedBox(width: 4),
                Expanded(
                  child: Text(
                    'Chạm để đổi giờ & số lần thức',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppColors.aiAccent, fontSize: 10, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Thẻ Theo Dõi Môi Trường (Environment Monitoring) - Màu nhận diện Cyan #38BDF8
class _EnvironmentCard extends StatelessWidget {
  final EnvironmentData data;
  final bool isLoading;
  final VoidCallback onRefresh;

  const _EnvironmentCard({required this.data, required this.isLoading, required this.onRefresh});

  String _getAqiStatus(int aqi) {
    if (aqi <= 50) return 'Tốt';
    if (aqi <= 100) return 'TB';
    return 'Kém';
  }

  Color _getAqiColor(int aqi) {
    if (aqi <= 50) return AppColors.success;
    if (aqi <= 100) return AppColors.warning;
    return AppColors.danger;
  }

  @override
  Widget build(BuildContext context) {
    final aqiColor = _getAqiColor(data.aqi);
    final aqiStatus = _getAqiStatus(data.aqi);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => const EnvironmentScreen()),
          );
        },
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border, width: 1),
          ),
          padding: const EdgeInsets.all(14.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Header: Icon môi trường + Tiêu đề + Nút refresh
              Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: AppColors.secondary.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.wb_sunny_rounded, color: AppColors.secondary, size: 18),
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Môi Trường',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: AppColors.textPrimary, fontSize: 15, fontWeight: FontWeight.w800),
                        ),
                        Text(
                          'Environment',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: AppColors.textSecondary, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  GestureDetector(
                    onTap: isLoading ? null : onRefresh,
                    child: isLoading
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.secondary),
                          )
                        : const Icon(Icons.refresh_rounded, color: AppColors.textSecondary, size: 20),
                  ),
                  const SizedBox(width: 6),
                  const Icon(Icons.arrow_forward_ios_rounded, color: AppColors.secondary, size: 13),
                ],
              ),
          const SizedBox(height: 10),

          // Lưới các thông số (Nhiệt độ, Độ ẩm, AQI)
          _buildEnvRow(Icons.thermostat_rounded, AppColors.secondary, 'Nhiệt độ', '${data.temperature.toStringAsFixed(1)}°C', null),
          const SizedBox(height: 5),
          _buildEnvRow(Icons.water_drop_rounded, AppColors.secondary, 'Độ ẩm', '${data.humidity}%', null),
          const SizedBox(height: 5),
          _buildEnvRow(Icons.air_rounded, aqiColor, 'AQI', '${data.aqi}', aqiStatus),
          const SizedBox(height: 8),

          // Khuyến nghị môi trường vắn tắt
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
            decoration: BoxDecoration(
              color: AppColors.cardElevated,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.info_outline_rounded, color: AppColors.secondary, size: 14),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    data.advice,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
    ),
    );
  }

  Widget _buildEnvRow(IconData icon, Color iconColor, String label, String value, String? badge) {
    return Row(
      children: [
        Icon(icon, color: iconColor, size: 14),
        const SizedBox(width: 5),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        Text(
          value,
          style: const TextStyle(color: AppColors.textPrimary, fontSize: 13, fontWeight: FontWeight.w800),
        ),
        if (badge != null) ...[
          const SizedBox(width: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(
              color: iconColor.withOpacity(0.15),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: iconColor.withOpacity(0.35)),
            ),
            child: Text(
              badge,
              style: TextStyle(color: iconColor, fontSize: 10.5, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ],
    );
  }
}
