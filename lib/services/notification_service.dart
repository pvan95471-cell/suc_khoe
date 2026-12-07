import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import '../models/medication_reminder.dart';

/// Dịch vụ Lên lịch & Đẩy thông báo Uống thuốc (Notification Service)
/// Sử dụng `flutter_local_notifications` và `timezone` để hẹn giờ chính xác hằng ngày
class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();

  bool _isInitialized = false;

  static const String channelId = 'smarthealth_medication_reminder_v3';
  static const String channelName = 'Nhắc Nhở Uống Thuốc & Tim Mạch';
  static const String channelDescription =
      'Thông báo ưu tiên cao nhất, hiển thị biểu ngữ nổi nhắc nhở uống thuốc định kỳ bảo vệ tim mạch';

  /// Khởi tạo múi giờ địa phương chính xác (tránh bị lệch múi giờ UTC)
  void _initLocalTimezone() {
    tz.initializeTimeZones();
    try {
      final now = DateTime.now();
      final offsetMs = now.timeZoneOffset.inMilliseconds;
      String? matchedKey;
      for (final entry in tz.timeZoneDatabase.locations.entries) {
        if (entry.value.currentTimeZone.offset == offsetMs) {
          matchedKey = entry.key;
          if (entry.key.contains('Ho_Chi_Minh') ||
              entry.key.contains('Saigon') ||
              entry.key.contains('Bangkok') ||
              entry.key.contains('Hanoi')) {
            break;
          }
        }
      }
      if (matchedKey != null) {
        tz.setLocalLocation(tz.getLocation(matchedKey));
      } else {
        tz.setLocalLocation(tz.getLocation('Asia/Ho_Chi_Minh'));
      }
    } catch (_) {
      try {
        tz.setLocalLocation(tz.getLocation('Asia/Ho_Chi_Minh'));
      } catch (_) {}
    }
  }

  /// Khởi tạo cấu hình Notification & Channel trên Android/iOS
  Future<void> initialize() async {
    if (_isInitialized) return;

    // 1. Cấu hình múi giờ địa phương chính xác
    _initLocalTimezone();

    // 2. Cấu hình icon thông báo trên Android (@mipmap/ic_launcher)
    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');

    // 3. Cấu hình quyền thông báo trên iOS
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _notificationsPlugin.initialize(initSettings);

    // 4. Tạo Notification Channel với mức ưu tiên cao nhất (Importance.max)
    // để đảm bảo hiển thị Heads-up Banner ra ngoài màn hình chính và màn hình khóa
    final androidImpl = _notificationsPlugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (androidImpl != null) {
      const channel = AndroidNotificationChannel(
        channelId,
        channelName,
        description: channelDescription,
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
        showBadge: true,
      );
      await androidImpl.createNotificationChannel(channel);
    }

    // 5. Xin quyền thông báo (POST_NOTIFICATIONS & SCHEDULE_EXACT_ALARM)
    await requestPermissions();

    _isInitialized = true;
  }

  /// Yêu cầu cấp quyền thông báo và báo thức chính xác trên Android 13+ / 14+
  Future<bool> requestPermissions() async {
    final androidImpl = _notificationsPlugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (androidImpl != null) {
      final notifGranted = await androidImpl.requestNotificationsPermission();
      try {
        await androidImpl.requestExactAlarmsPermission();
      } catch (_) {}
      return notifGranted ?? false;
    }
    return true;
  }

  /// Kiểm tra xem quyền thông báo đã được cấp trên Android hay chưa
  Future<bool> areNotificationsEnabled() async {
    final androidImpl = _notificationsPlugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (androidImpl != null) {
      final enabled = await androidImpl.areNotificationsEnabled();
      return enabled ?? true;
    }
    return true;
  }

  /// LÊN LỊCH THÔNG BÁO UỐNG THUỐC LẶP LẠI HẰNG NGÀY
  /// Tự động hiển thị Heads-up Banner trên màn hình khóa và màn hình chính
  Future<void> scheduleDailyReminder(MedicationReminder reminder) async {
    await initialize();

    if (!reminder.isActive) {
      await cancelReminder(reminder.id);
      return;
    }

    final scheduledDate = _nextInstanceOfTime(reminder.hour, reminder.minute);

    const androidDetails = AndroidNotificationDetails(
      channelId,
      channelName,
      channelDescription: channelDescription,
      importance: Importance.max,
      priority: Priority.max,
      playSound: true,
      enableVibration: true,
      visibility: NotificationVisibility.public,
      category: AndroidNotificationCategory.alarm,
      ticker: 'Nhắc nhở uống thuốc SmartHealth',
      fullScreenIntent: true,
      styleInformation: BigTextStyleInformation(''),
    );

    const notificationDetails = NotificationDetails(
      android: androidDetails,
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );

    try {
      await _notificationsPlugin.zonedSchedule(
        reminder.id,
        '💊 Nhắc nhở: Đã đến giờ uống ${reminder.medicineName}',
        'Liều dùng: ${reminder.dosage}. Hãy uống thuốc đúng giờ và theo dõi huyết áp!',
        scheduledDate,
        notificationDetails,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    } catch (_) {
      // Dự phòng nếu Android 14+ chặn Exact Alarm
      await _notificationsPlugin.zonedSchedule(
        reminder.id,
        '💊 Nhắc nhở: Đã đến giờ uống ${reminder.medicineName}',
        'Liều dùng: ${reminder.dosage}. Hãy uống thuốc đúng giờ và theo dõi huyết áp!',
        scheduledDate,
        notificationDetails,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    }
  }

  /// LÊN LỊCH THÔNG BÁO THỬ NGHIỆM SAU 5 GIÂY (Test thông báo sau 5 giây)
  /// ĐẢM BẢO HIỂN THỊ NỔI LÊN MÀN HÌNH CHÍNH (Heads-up Notification Banner)
  /// Kể cả khi người dùng bấm phím Home hoặc vuốt thoát ứng dụng hoàn toàn.
  Future<void> scheduleTestNotificationInSeconds({
    int seconds = 5,
    String medicineName = 'Amlodipine 5mg (Huyết Áp)',
    String dosage = '1 viên sau khi ăn',
  }) async {
    await initialize();
    await requestPermissions();

    final scheduledDate = tz.TZDateTime.now(tz.local).add(Duration(seconds: seconds));

    final androidDetails = AndroidNotificationDetails(
      channelId,
      channelName,
      channelDescription: channelDescription,
      importance: Importance.max,
      priority: Priority.max,
      playSound: true,
      enableVibration: true,
      visibility: NotificationVisibility.public,
      category: AndroidNotificationCategory.alarm,
      ticker: '⏰ Đã đến giờ uống thuốc!',
      fullScreenIntent: true,
      styleInformation: BigTextStyleInformation(
        'Đã đến giờ uống $medicineName ($dosage). Vui lòng uống với nước ấm và nghỉ ngơi 15 phút để bảo vệ huyết áp!',
        contentTitle: '💊 Nhắc Nhở Uống Thuốc: $medicineName',
        summaryText: 'Nhắc nhở SmartHealth (Thử nghiệm ${seconds}s)',
      ),
    );

    final notificationDetails = NotificationDetails(
      android: androidDetails,
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );

    const int testId = 777777;

    try {
      await _notificationsPlugin.zonedSchedule(
        testId,
        '💊 Nhắc Nhở Uống Thuốc: $medicineName',
        'Liều dùng: $dosage. Hãy uống thuốc đúng giờ bảo vệ tim mạch!',
        scheduledDate,
        notificationDetails,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
    } catch (_) {
      await _notificationsPlugin.zonedSchedule(
        testId,
        '💊 Nhắc Nhở Uống Thuốc: $medicineName',
        'Liều dùng: $dosage. Hãy uống thuốc đúng giờ bảo vệ tim mạch!',
        scheduledDate,
        notificationDetails,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
    }
  }

  /// Gửi thông báo thử nghiệm ngay lập tức để người dùng kiểm tra âm thanh & banner
  Future<void> showInstantTestNotification({
    String title = '💊 Nhắc nhở Uống Thuốc (Thông báo Thử nghiệm)',
    String body = 'Hệ thống thông báo của SmartHealth đã hoạt động chuẩn xác trên màn hình!',
  }) async {
    await initialize();

    const androidDetails = AndroidNotificationDetails(
      channelId,
      channelName,
      channelDescription: channelDescription,
      importance: Importance.max,
      priority: Priority.max,
      playSound: true,
      enableVibration: true,
      visibility: NotificationVisibility.public,
      category: AndroidNotificationCategory.alarm,
      fullScreenIntent: true,
      ticker: 'Nhắc nhở uống thuốc SmartHealth',
      styleInformation: BigTextStyleInformation(''),
    );

    const notificationDetails = NotificationDetails(
      android: androidDetails,
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );

    await _notificationsPlugin.show(
      888888,
      title,
      body,
      notificationDetails,
    );
  }

  /// Tính toán thời điểm tiếp theo trong ngày để kích hoạt
  tz.TZDateTime _nextInstanceOfTime(int hour, int minute) {
    final tz.TZDateTime now = tz.TZDateTime.now(tz.local);
    tz.TZDateTime scheduledDate = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );

    // Nếu giờ hẹn hôm nay đã trôi qua, dời lịch sang cùng giờ ngày mai
    if (scheduledDate.isBefore(now)) {
      scheduledDate = scheduledDate.add(const Duration(days: 1));
    }
    return scheduledDate;
  }

  /// Hủy thông báo của một thuốc
  Future<void> cancelReminder(int id) async {
    await _notificationsPlugin.cancel(id);
  }

  /// Hủy toàn bộ thông báo
  Future<void> cancelAll() async {
    await _notificationsPlugin.cancelAll();
  }
}
