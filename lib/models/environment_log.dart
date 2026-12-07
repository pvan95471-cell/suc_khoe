import 'dart:convert';

/// Mô hình dữ liệu nhật ký Môi trường (Environment Log)
/// Dùng để lưu vết lịch sử ô nhiễm và nhiệt độ vào SQLite & đồng bộ Firebase
class EnvironmentLog {
  final String id;
  final double temperature;
  final int aqi;
  final DateTime timestamp;
  final bool isSynced;

  const EnvironmentLog({
    required this.id,
    required this.temperature,
    required this.aqi,
    required this.timestamp,
    this.isSynced = false,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'temperature': temperature,
      'aqi': aqi,
      'timestamp': timestamp.toIso8601String(),
      'is_synced': isSynced ? 1 : 0,
    };
  }

  factory EnvironmentLog.fromMap(Map<String, dynamic> map) {
    // Xử lý cờ is_synced an toàn cho cả SQLite (int 0/1) và Firestore/JSON (bool)
    bool synced = false;
    final rawSynced = map['is_synced'] ?? map['isSynced'];
    if (rawSynced is bool) {
      synced = rawSynced;
    } else if (rawSynced is num) {
      synced = rawSynced.toInt() == 1;
    }

    // Xử lý timestamp an toàn cho ISO String, DateTime, hoặc Firestore Timestamp
    DateTime parsedTime;
    final rawTime = map['timestamp'];
    if (rawTime is DateTime) {
      parsedTime = rawTime;
    } else if (rawTime is String) {
      parsedTime = DateTime.tryParse(rawTime) ?? DateTime.now();
    } else {
      try {
        parsedTime = (rawTime as dynamic).toDate() as DateTime;
      } catch (_) {
        parsedTime = DateTime.now();
      }
    }

    return EnvironmentLog(
      id: (map['id'] as String?) ?? '',
      temperature: ((map['temperature'] ?? 25.0) as num).toDouble(),
      aqi: ((map['aqi'] ?? 50) as num).toInt(),
      timestamp: parsedTime,
      isSynced: synced,
    );
  }

  String toJson() => json.encode(toMap());

  factory EnvironmentLog.fromJson(String source) =>
      EnvironmentLog.fromMap(json.decode(source) as Map<String, dynamic>);

  EnvironmentLog copyWith({
    String? id,
    double? temperature,
    int? aqi,
    DateTime? timestamp,
    bool? isSynced,
  }) {
    return EnvironmentLog(
      id: id ?? this.id,
      temperature: temperature ?? this.temperature,
      aqi: aqi ?? this.aqi,
      timestamp: timestamp ?? this.timestamp,
      isSynced: isSynced ?? this.isSynced,
    );
  }
}

