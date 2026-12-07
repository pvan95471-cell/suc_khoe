import 'package:health/health.dart';
import '../models/sleep_data.dart';

/// Dịch vụ kết nối Dữ liệu Sức khỏe (Health Service)
/// Tích hợp cả Google Health Connect / Apple Health và Hệ thống Giấc ngủ tùy chỉnh của người dùng
class HealthService {
  static final HealthService _instance = HealthService._internal();
  factory HealthService() => _instance;
  HealthService._internal();

  final Health _health = Health();

  static const List<HealthDataType> _healthTypes = [
    HealthDataType.SLEEP_ASLEEP,
    HealthDataType.SLEEP_IN_BED,
    HealthDataType.SLEEP_SESSION,
  ];

  /// Lấy toàn bộ thông số Giấc ngủ (Giờ ngủ, giờ dậy, gián đoạn)
  Future<SleepData> getSleepData() async {
    final customData = await SleepData.loadFromPrefs();
    return customData;
  }

  /// HÀM: Lấy dữ liệu thời lượng giấc ngủ đêm hôm trước
  /// Trả về định dạng chuỗi: "7h 15m"
  Future<String> fetchLastNightSleepDuration() async {
    try {
      // 1. Thử lấy từ thiết bị đeo (Health Connect / HealthKit) nếu có
      await _health.configure();

      bool? hasPermissions = await _health.hasPermissions(_healthTypes);
      if (hasPermissions != true) {
        final authorized = await _health.requestAuthorization(_healthTypes);
        if (!authorized) {
          final custom = await SleepData.loadFromPrefs();
          return custom.formattedDuration;
        }
      }

      final now = DateTime.now();
      final yesterday = now.subtract(const Duration(hours: 24));

      final List<HealthDataPoint> healthData = await _health.getHealthDataFromTypes(
        types: _healthTypes,
        startTime: yesterday,
        endTime: now,
      );

      int totalSleepMinutes = 0;
      for (var point in healthData) {
        final duration = point.dateTo.difference(point.dateFrom).inMinutes;
        if (duration > 0 && duration < 900) {
          totalSleepMinutes += duration;
        }
      }

      if (totalSleepMinutes > 0) {
        final hours = totalSleepMinutes ~/ 60;
        final minutes = totalSleepMinutes % 60;
        return '${hours}h ${minutes.toString().padLeft(2, '0')}m';
      }
    } catch (_) {}

    // 2. Mặc định đọc từ cấu hình Giấc ngủ cá nhân hóa của người dùng
    final custom = await SleepData.loadFromPrefs();
    return custom.formattedDuration;
  }
}
