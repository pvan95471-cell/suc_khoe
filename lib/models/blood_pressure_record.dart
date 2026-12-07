import 'dart:convert';
import 'blood_pressure_evaluation.dart';

/// Mô hình dữ liệu đại diện cho một bản ghi đo Huyết áp & Tim mạch
/// Hỗ trợ kiến trúc Offline-First và ghi chú triệu chứng người dùng
class BloodPressureRecord {
  /// Định danh duy nhất của bản ghi
  final String id;

  /// Huyết áp tâm thu (mmHg)
  final int systolic;

  /// Huyết áp tâm trương (mmHg)
  final int diastolic;

  /// Nhịp tim (BPM)
  final int heartRate;

  /// Thời điểm đo
  final DateTime timestamp;

  /// Cờ xác định dữ liệu đã được đồng bộ lên Firebase hay chưa
  final bool isSynced;

  /// Ghi chú người dùng (Ví dụ: "Chóng mặt", "Sau khi uống thuốc", "Sau tập thể thao")
  final String note;

  /// Định danh tài khoản sở hữu bản ghi (Phân tách dữ liệu đa người dùng)
  final String userId;

  const BloodPressureRecord({
    required this.id,
    required this.systolic,
    required this.diastolic,
    required this.heartRate,
    required this.timestamp,
    this.isSynced = false,
    this.note = '',
    this.userId = 'guest_user',
  });

  /// Đánh giá tình trạng huyết áp theo tiêu chuẩn quốc tế
  BloodPressureEvaluation get evaluation => evaluateBloodPressure(systolic, diastolic);

  /// Phân loại y tế dạng chuỗi (Bình thường, Hơi cao, Cao độ 1, Cao độ 2, Nguy hiểm)
  String get classification => evaluation.status;

  /// Kiểm tra xem chỉ số huyết áp có ở mức nguy hiểm hay không (>= 140 hoặc <= 90)
  bool get isDangerous => systolic >= 140 || systolic <= 90;

  /// Chuyển đổi đối tượng sang Map để lưu trữ SQLite hoặc Firestore
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'systolic': systolic,
      'diastolic': diastolic,
      'heart_rate': heartRate,
      'timestamp': timestamp.toIso8601String(),
      'is_synced': isSynced ? 1 : 0,
      'note': note,
      'user_id': userId,
    };
  }

  /// Khởi tạo đối tượng từ Map dữ liệu lấy từ SQLite hoặc Firestore
  factory BloodPressureRecord.fromMap(Map<String, dynamic> map) {
    // Xử lý cờ is_synced tương thích cả SQLite (int 0/1) và Firestore/JSON (bool)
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

    return BloodPressureRecord(
      id: (map['id'] as String?) ?? '',
      systolic: ((map['systolic'] ?? 120) as num).toInt(),
      diastolic: ((map['diastolic'] ?? 80) as num).toInt(),
      heartRate: (((map['heart_rate'] ?? map['heartRate']) ?? 75) as num).toInt(),
      timestamp: parsedTime,
      isSynced: synced,
      note: (map['note'] as String?) ?? '',
      userId: (map['user_id'] as String?) ?? (map['userId'] as String?) ?? 'guest_user',
    );
  }

  /// Chuyển đổi sang chuỗi JSON
  String toJson() => json.encode(toMap());

  /// Khởi tạo đối tượng từ chuỗi JSON
  factory BloodPressureRecord.fromJson(String source) =>
      BloodPressureRecord.fromMap(json.decode(source) as Map<String, dynamic>);

  /// Hỗ trợ tạo bản sao với giá trị thay đổi
  BloodPressureRecord copyWith({
    String? id,
    int? systolic,
    int? diastolic,
    int? heartRate,
    DateTime? timestamp,
    bool? isSynced,
    String? note,
    String? userId,
  }) {
    return BloodPressureRecord(
      id: id ?? this.id,
      systolic: systolic ?? this.systolic,
      diastolic: diastolic ?? this.diastolic,
      heartRate: heartRate ?? this.heartRate,
      timestamp: timestamp ?? this.timestamp,
      isSynced: isSynced ?? this.isSynced,
      note: note ?? this.note,
      userId: userId ?? this.userId,
    );
  }

  @override
  String toString() {
    return 'BloodPressureRecord(id: $id, $systolic/$diastolic mmHg, $heartRate BPM, user: $userId, note: "$note", isSynced: $isSynced)';
  }
}
