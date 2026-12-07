import 'dart:async';
import 'package:flutter/material.dart';
import '../models/medication_reminder.dart';
import '../services/notification_service.dart';
import '../widgets/app_design_system.dart';

/// Màn hình Nhắc Nhở Uống Thuốc Hằng Ngày (MedicationScreen)
/// Thiết kế chuẩn Modern Healthcare + AI Dashboard + Premium Dark Mode
class MedicationScreen extends StatefulWidget {
  const MedicationScreen({super.key});

  @override
  State<MedicationScreen> createState() => _MedicationScreenState();
}

class _MedicationScreenState extends State<MedicationScreen> {
  final NotificationService _notificationService = NotificationService();
  List<MedicationReminder> _reminders = [];
  bool _isLoading = true;
  int _countdownSeconds = 0;
  Timer? _countdownTimer;

  @override
  void initState() {
    super.initState();
    _loadReminders();
    _requestNotificationPermission();
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  Future<void> _requestNotificationPermission() async {
    await _notificationService.requestPermissions();
  }

  /// Kích hoạt kiểm tra thông báo sau 5 giây (Hẹn giờ chính xác)
  Future<void> _trigger5sTestNotification() async {
    _countdownTimer?.cancel();

    // 1. Lên lịch thông báo sau 5 giây (AlarmManager RTC chuẩn)
    await _notificationService.scheduleTestNotificationInSeconds(
      seconds: 5,
      medicineName: 'Amlodipine 5mg (Thuốc Huyết Áp)',
      dosage: '1 viên sau khi ăn',
    );

    // 2. Kích hoạt đếm ngược 5 giây trên màn hình
    setState(() => _countdownSeconds = 5);

    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        if (_countdownSeconds > 1) {
          _countdownSeconds--;
        } else {
          _countdownSeconds = 0;
          timer.cancel();
        }
      });
    });

    // 3. Hiển thị thông báo hướng dẫn người dùng bấm Home
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFF151F2E),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 6),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: AppColors.primary, width: 1.2),
          ),
          content: const Row(
            children: [
              Icon(Icons.timer_outlined, color: AppColors.primary, size: 24),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '⏰ Đã hẹn thông báo sau 5 giây!',
                      style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.bold, fontSize: 13.5),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Hãy bấm phím HOME hoặc vuốt thoát app ngay để kiểm tra thông báo nổi.',
                      style: TextStyle(color: AppColors.textPrimary, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }
  }

  Future<void> _loadReminders() async {
    setState(() => _isLoading = true);
    final list = await MedicationReminder.loadAll();
    if (mounted) {
      setState(() {
        _reminders = list;
        _isLoading = false;
      });
    }
  }

  Future<void> _toggleReminder(int index, bool value) async {
    final updated = _reminders[index].copyWith(isActive: value);
    setState(() {
      _reminders[index] = updated;
    });

    await MedicationReminder.saveAll(_reminders);

    if (value) {
      await _notificationService.scheduleDailyReminder(updated);
    } else {
      await _notificationService.cancelReminder(updated.id);
    }
  }

  Future<void> _deleteReminder(int index) async {
    final item = _reminders[index];
    await _notificationService.cancelReminder(item.id);

    setState(() {
      _reminders.removeAt(index);
    });

    await MedicationReminder.saveAll(_reminders);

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
              const Icon(Icons.check_circle_rounded, color: AppColors.primary, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Đã xóa lịch uống thuốc "${item.medicineName}"',
                  style: const TextStyle(color: AppColors.textPrimary),
                ),
              ),
            ],
          ),
        ),
      );
    }
  }

  /// Mở BottomSheet thêm thuốc mới với phong cách thống nhất
  void _openAddMedicationModal() {
    final nameController = TextEditingController();
    final dosageController = TextEditingController(text: '1 viên sau khi ăn');
    TimeOfDay selectedTime = const TimeOfDay(hour: 8, minute: 0);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        side: BorderSide(color: AppColors.border, width: 1),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(context).viewInsets.bottom + 28,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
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
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.medication_rounded, color: AppColors.primary, size: 22),
                      ),
                      const SizedBox(width: 12),
                      const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Thêm Lịch Uống Thuốc',
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            'Đặt thông báo nhắc nhở hằng ngày đúng giờ',
                            style: TextStyle(color: AppColors.textSecondary, fontSize: 11),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  TextField(
                    controller: nameController,
                    style: const TextStyle(color: AppColors.textPrimary, fontSize: 14),
                    decoration: InputDecoration(
                      labelText: 'Tên thuốc (Ví dụ: Amlodipine 5mg)',
                      labelStyle: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
                      prefixIcon: const Icon(Icons.medication_rounded, color: AppColors.primary, size: 20),
                      filled: true,
                      fillColor: AppColors.cardElevated,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: AppColors.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: AppColors.border),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: dosageController,
                    style: const TextStyle(color: AppColors.textPrimary, fontSize: 14),
                    decoration: InputDecoration(
                      labelText: 'Liều dùng & Hướng dẫn (Ví dụ: 1 viên sau ăn)',
                      labelStyle: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
                      prefixIcon: const Icon(Icons.description_rounded, color: AppColors.secondary, size: 20),
                      filled: true,
                      fillColor: AppColors.cardElevated,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: AppColors.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: AppColors.border),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: AppColors.secondary, width: 1.5),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Bộ chọn giờ uống thuốc
                  InkWell(
                    onTap: () async {
                      final picked = await showTimePicker(
                        context: context,
                        initialTime: selectedTime,
                        builder: (context, child) {
                          return Theme(
                            data: ThemeData.dark().copyWith(
                              colorScheme: const ColorScheme.dark(
                                primary: AppColors.primary,
                                onPrimary: Color(0xFF0B1220),
                                surface: AppColors.card,
                                onSurface: AppColors.textPrimary,
                              ),
                              dialogBackgroundColor: AppColors.card,
                            ),
                            child: child!,
                          );
                        },
                      );
                      if (picked != null) {
                        setModalState(() => selectedTime = picked);
                      }
                    },
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      decoration: BoxDecoration(
                        color: AppColors.cardElevated,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.alarm_rounded, color: AppColors.secondary, size: 20),
                              SizedBox(width: 10),
                              Text('Giờ uống hằng ngày:', style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                            ],
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppColors.secondary.withOpacity(0.15),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: AppColors.secondary.withOpacity(0.35)),
                            ),
                            child: Text(
                              '${selectedTime.hour.toString().padLeft(2, '0')}:${selectedTime.minute.toString().padLeft(2, '0')}',
                              style: const TextStyle(
                                color: AppColors.secondary,
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),

                  // Nút Lưu & Kích hoạt Báo thức (Xanh Ngọc #2DD4BF)
                  SizedBox(
                    width: double.infinity,
                    child: AppPrimaryButton(
                      label: 'Lưu & Bật Báo Thức',
                      icon: Icons.alarm_add_rounded,
                      onPressed: () async {
                        final name = nameController.text.trim();
                        if (name.isEmpty) return;

                        final newReminder = MedicationReminder(
                          id: DateTime.now().millisecondsSinceEpoch ~/ 1000,
                          medicineName: name,
                          dosage: dosageController.text.trim(),
                          hour: selectedTime.hour,
                          minute: selectedTime.minute,
                          isActive: true,
                        );

                        setState(() {
                          _reminders.add(newReminder);
                        });

                        await MedicationReminder.saveAll(_reminders);
                        await _notificationService.scheduleDailyReminder(newReminder);

                        if (context.mounted) {
                          Navigator.pop(context);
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
                                  const Icon(Icons.alarm_on_rounded, color: AppColors.primary, size: 20),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      'Đã đặt lịch uống "${newReminder.medicineName}" lúc ${newReminder.hour.toString().padLeft(2, '0')}:${newReminder.minute.toString().padLeft(2, '0')} hằng ngày!',
                                      style: const TextStyle(color: AppColors.textPrimary, fontSize: 13),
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
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: CustomAppBar(
        title: 'Nhắc Nhở Uống Thuốc',
        subtitle: '${_reminders.where((r) => r.isActive).length}/${_reminders.length} đơn đang kích hoạt',
        actions: [
          IconButton(
            tooltip: 'Thử nghiệm thông báo ngay',
            icon: const Icon(Icons.notification_add_rounded, color: AppColors.primary),
            onPressed: () async {
              await _notificationService.showInstantTestNotification();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    backgroundColor: AppColors.cardElevated,
                    behavior: SnackBarBehavior.floating,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: const BorderSide(color: AppColors.border),
                    ),
                    content: const Row(
                      children: [
                        Icon(Icons.check_circle_rounded, color: AppColors.primary, size: 20),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '🔔 Đã gửi thông báo thử nghiệm! Kiểm tra trên thanh trạng thái / màn hình máy ảo.',
                            style: TextStyle(color: AppColors.textPrimary, fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: const Color(0xFF0B1220),
        elevation: 0,
        icon: const Icon(Icons.add_alarm_rounded, color: Color(0xFF0B1220)),
        label: const Text(
          'Thêm Thuốc',
          style: TextStyle(color: Color(0xFF0B1220), fontWeight: FontWeight.w800, fontSize: 13.5),
        ),
        onPressed: _openAddMedicationModal,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
          : ListView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 80),
              children: [
                // 1. Thẻ kiểm tra thông báo sau 5 giây (Heads-up banner khi thoát app)
                _buildTestNotificationCard(),

                // 2. Tiêu đề danh sách thuốc
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Lịch Uống Thuốc Hằng Ngày',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.2,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${_reminders.where((r) => r.isActive).length}/${_reminders.length} Đang bật',
                          style: const TextStyle(
                            color: AppColors.primary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // 3. Danh sách hoặc Trạng thái trống
                if (_reminders.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 20),
                    child: AppEmptyState(
                      icon: Icons.medication_liquid_rounded,
                      title: 'Chưa có lịch nhắc nhở uống thuốc',
                      subtitle: 'Tạo lịch uống thuốc định kỳ để không bỏ lỡ cữ thuốc hỗ trợ tim mạch.',
                      actionLabel: 'Thêm lịch đầu tiên',
                      onAction: _openAddMedicationModal,
                    ),
                  )
                else
                  ...List.generate(_reminders.length, (index) {
                    final item = _reminders[index];
                    return Container(
                      margin: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.card,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: item.isActive ? AppColors.primary.withOpacity(0.4) : AppColors.border,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: item.isActive
                                  ? AppColors.primary.withOpacity(0.12)
                                  : AppColors.cardElevated,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.medication_rounded,
                              color: item.isActive ? AppColors.primary : AppColors.textSecondary,
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        item.medicineName,
                                        style: const TextStyle(
                                          color: AppColors.textPrimary,
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    AppStatusBadge(
                                      text: item.isActive ? 'Đang bật' : 'Đã tắt',
                                      color: item.isActive ? AppColors.success : AppColors.textSecondary,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  item.dosage,
                                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    Icon(
                                      Icons.alarm_rounded,
                                      color: item.isActive ? AppColors.secondary : AppColors.textSecondary,
                                      size: 14,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      'Hằng ngày lúc ${item.formattedTime}',
                                      style: TextStyle(
                                        color: item.isActive ? AppColors.secondary : AppColors.textSecondary,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Switch(
                            value: item.isActive,
                            activeColor: AppColors.primary,
                            activeTrackColor: AppColors.primary.withOpacity(0.3),
                            inactiveThumbColor: AppColors.textSecondary,
                            inactiveTrackColor: AppColors.cardElevated,
                            onChanged: (val) => _toggleReminder(index, val),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline_rounded, color: AppColors.textSecondary, size: 20),
                            onPressed: () => _deleteReminder(index),
                          ),
                        ],
                      ),
                    );
                  }),
              ],
            ),
    );
  }

  /// Thẻ Thử nghiệm Thông báo Nổi sau 5 giây (Kể cả khi thoát ứng dụng)
  Widget _buildTestNotificationCard() {
    final isCountingDown = _countdownSeconds > 0;

    return Container(
      margin: const EdgeInsets.fromLTRB(18, 14, 18, 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isCountingDown ? AppColors.primary : AppColors.primary.withOpacity(0.35),
          width: 1.2,
        ),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.card,
            AppColors.primary.withOpacity(isCountingDown ? 0.12 : 0.05),
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.primary.withOpacity(0.18),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.notifications_active_rounded, color: AppColors.primary, size: 20),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Thử Nghiệm Thông Báo Sau 5 Giây',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      'Kiểm tra chuông báo & banner nổi khi bấm HOME / thoát app',
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            isCountingDown
                ? '⏳ Đang đếm ngược: $_countdownSeconds giây nữa sẽ có thông báo!\n👉 Hãy nhấn nút HOME hoặc khóa màn hình ngay bây giờ để kiểm tra.'
                : 'Nhấn nút bên dưới rồi bấm nút HOME hoặc vuốt thoát ứng dụng. Đúng 5 giây sau hệ thống sẽ kích hoạt chuông báo và thả banner nhắc nhở xuống màn hình chính.',
            style: TextStyle(
              color: isCountingDown ? AppColors.primary : AppColors.textSecondary,
              fontSize: 12,
              height: 1.45,
              fontWeight: isCountingDown ? FontWeight.w600 : FontWeight.normal,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              // Nút Test 5 Giây
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isCountingDown ? AppColors.secondary : AppColors.primary,
                    foregroundColor: const Color(0xFF0B1220),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    elevation: 0,
                  ),
                  onPressed: isCountingDown ? null : _trigger5sTestNotification,
                  icon: isCountingDown
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF0B1220)),
                        )
                      : const Icon(Icons.timer_outlined, size: 18),
                  label: Text(
                    isCountingDown ? 'Đếm ngược: ${_countdownSeconds}s...' : 'Test Thông Báo Sau 5 Giây',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Nút Test Tức Thì
              IconButton(
                tooltip: 'Test ngay lập tức',
                style: IconButton.styleFrom(
                  backgroundColor: AppColors.cardElevated,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: const BorderSide(color: AppColors.border),
                  ),
                ),
                icon: const Icon(Icons.flash_on_rounded, color: AppColors.secondary, size: 20),
                onPressed: () async {
                  await _notificationService.showInstantTestNotification();
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        backgroundColor: AppColors.cardElevated,
                        content: Text('🔔 Đã bắn thông báo tức thì lên màn hình!'),
                        duration: Duration(seconds: 2),
                      ),
                    );
                  }
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}
