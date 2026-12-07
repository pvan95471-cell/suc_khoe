import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Mô hình Dữ liệu Giấc ngủ Cá nhân hóa (Sleep Data Model)
/// Cho phép điều chỉnh giờ ngủ, giờ dậy, và số lần thức giấc/bật màn hình giữa đêm
class SleepData {
  final int bedtimeHour;
  final int bedtimeMinute;
  final int wakeHour;
  final int wakeMinute;
  final int interruptions; // Số lần bật điện thoại / thức giấc giữa đêm
  final bool autoTrackScreenOn; // Tự động ghi nhận khi bật máy trong khung giờ ngủ
  final DateTime lastUpdated;

  SleepData({
    this.bedtimeHour = 23,
    this.bedtimeMinute = 0,
    this.wakeHour = 6,
    this.wakeMinute = 30,
    this.interruptions = 1,
    this.autoTrackScreenOn = true,
    DateTime? lastUpdated,
  }) : lastUpdated = lastUpdated ?? DateTime.now();

  TimeOfDay get bedtime => TimeOfDay(hour: bedtimeHour, minute: bedtimeMinute);
  TimeOfDay get wakeTime => TimeOfDay(hour: wakeHour, minute: wakeMinute);

  String get bedtimeFormatted =>
      '${bedtimeHour.toString().padLeft(2, '0')}:${bedtimeMinute.toString().padLeft(2, '0')}';

  String get wakeTimeFormatted =>
      '${wakeHour.toString().padLeft(2, '0')}:${wakeMinute.toString().padLeft(2, '0')}';

  /// Tổng số phút nằm trên giường (In-bed duration)
  int get totalMinutesInBed {
    int bedMinutes = bedtimeHour * 60 + bedtimeMinute;
    int wakeMinutes = wakeHour * 60 + wakeMinute;
    if (wakeMinutes <= bedMinutes) {
      // Ngủ xuyên đêm (ví dụ: 23:00 tối qua đến 06:30 sáng nay)
      return (24 * 60 - bedMinutes) + wakeMinutes;
    } else {
      // Ngủ trong cùng ngày (ví dụ: 01:00 đến 07:00)
      return wakeMinutes - bedMinutes;
    }
  }

  /// Ước tính số phút bị gián đoạn (mỗi lần bật máy ~ 15 phút)
  int get awakeMinutes => (interruptions * 15).clamp(0, totalMinutesInBed ~/ 2);

  /// Thời lượng ngủ thực tế (Actual Sleep Duration)
  int get actualSleepMinutes => (totalMinutesInBed - awakeMinutes).clamp(0, 1440);

  /// Định dạng chuỗi hiển thị tổng thời lượng ngủ: "7h 15m"
  String get formattedDuration {
    final hours = actualSleepMinutes ~/ 60;
    final minutes = actualSleepMinutes % 60;
    return '${hours}h ${minutes.toString().padLeft(2, '0')}m';
  }

  /// Định dạng chuỗi chi tiết cho Gemini AI & Báo cáo Y tế
  String get detailedSummary {
    return '$formattedDuration (Đi ngủ: $bedtimeFormatted, Dậy: $wakeTimeFormatted, $interruptions lần thức giấc/bật máy giữa đêm)';
  }

  /// Tỷ lệ đạt mục tiêu giấc ngủ chuẩn 8 tiếng (0.0 -> 1.0)
  double get progressRatio => (actualSleepMinutes / (8 * 60)).clamp(0.0, 1.0);

  /// Đánh giá chất lượng giấc ngủ
  String get qualityCategory {
    if (actualSleepMinutes < 300) return 'Thiếu ngủ nghiêm trọng';
    if (actualSleepMinutes < 360) return 'Thiếu ngủ';
    if (interruptions >= 4) return 'Chập chờn';
    if (interruptions >= 2) return 'Khá tốt';
    return 'Giấc ngủ ngon';
  }

  bool get isLackOfSleep => actualSleepMinutes < 390 || interruptions >= 3;

  static const String _prefKey = 'smarthealth_custom_sleep_data';
  static const String _prefLastInterruptionDate = 'smarthealth_last_interruption_date';

  /// Đọc dữ liệu giấc ngủ từ SharedPreferences
  static Future<SleepData> loadFromPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = prefs.getString(_prefKey);
      if (jsonStr != null && jsonStr.isNotEmpty) {
        final map = jsonDecode(jsonStr) as Map<String, dynamic>;
        return SleepData.fromMap(map);
      }
    } catch (_) {}
    return SleepData();
  }

  /// Lưu cài đặt giấc ngủ vào SharedPreferences
  Future<bool> saveToPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return await prefs.setString(_prefKey, jsonEncode(toMap()));
    } catch (_) {
      return false;
    }
  }

  /// Tự động ghi nhận 1 lần thức giấc khi người dùng bật màn hình điện thoại trong khung giờ ngủ
  static Future<SleepData?> recordScreenOnInterruption() async {
    final current = await loadFromPrefs();
    if (!current.autoTrackScreenOn) return null;

    final now = DateTime.now();
    final currentMinutes = now.hour * 60 + now.minute;
    final bedMinutes = current.bedtimeHour * 60 + current.bedtimeMinute;
    final wakeMinutes = current.wakeHour * 60 + current.wakeMinute;

    bool isDuringSleepWindow = false;
    if (wakeMinutes <= bedMinutes) {
      // Ngủ xuyên đêm (ví dụ: từ 23:00 đến 06:30)
      isDuringSleepWindow = currentMinutes >= bedMinutes || currentMinutes < wakeMinutes;
    } else {
      isDuringSleepWindow = currentMinutes >= bedMinutes && currentMinutes < wakeMinutes;
    }

    // Nếu không nằm trong khung giờ ngủ thì không ghi nhận
    if (!isDuringSleepWindow) return null;

    // Tránh cộng dồn liên tục nếu bật/tắt màn hình trong vòng 15 phút
    final prefs = await SharedPreferences.getInstance();
    final lastTimeStr = prefs.getString(_prefLastInterruptionDate);
    if (lastTimeStr != null) {
      final lastTime = DateTime.tryParse(lastTimeStr);
      if (lastTime != null && now.difference(lastTime).inMinutes < 15) {
        return null;
      }
    }

    await prefs.setString(_prefLastInterruptionDate, now.toIso8601String());
    final updated = current.copyWith(
      interruptions: current.interruptions + 1,
      lastUpdated: now,
    );
    await updated.saveToPrefs();
    return updated;
  }

  SleepData copyWith({
    int? bedtimeHour,
    int? bedtimeMinute,
    int? wakeHour,
    int? wakeMinute,
    int? interruptions,
    bool? autoTrackScreenOn,
    DateTime? lastUpdated,
  }) {
    return SleepData(
      bedtimeHour: bedtimeHour ?? this.bedtimeHour,
      bedtimeMinute: bedtimeMinute ?? this.bedtimeMinute,
      wakeHour: wakeHour ?? this.wakeHour,
      wakeMinute: wakeMinute ?? this.wakeMinute,
      interruptions: interruptions ?? this.interruptions,
      autoTrackScreenOn: autoTrackScreenOn ?? this.autoTrackScreenOn,
      lastUpdated: lastUpdated ?? this.lastUpdated,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'bedtimeHour': bedtimeHour,
      'bedtimeMinute': bedtimeMinute,
      'wakeHour': wakeHour,
      'wakeMinute': wakeMinute,
      'interruptions': interruptions,
      'autoTrackScreenOn': autoTrackScreenOn,
      'lastUpdated': lastUpdated.toIso8601String(),
    };
  }

  factory SleepData.fromMap(Map<String, dynamic> map) {
    return SleepData(
      bedtimeHour: map['bedtimeHour'] as int? ?? 23,
      bedtimeMinute: map['bedtimeMinute'] as int? ?? 0,
      wakeHour: map['wakeHour'] as int? ?? 6,
      wakeMinute: map['wakeMinute'] as int? ?? 30,
      interruptions: map['interruptions'] as int? ?? 1,
      autoTrackScreenOn: map['autoTrackScreenOn'] as bool? ?? true,
      lastUpdated: map['lastUpdated'] != null
          ? DateTime.tryParse(map['lastUpdated'] as String) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}
