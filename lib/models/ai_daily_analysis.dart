/// Mô hình Lưu trữ Bản phân tích Sức khỏe AI Hằng Ngày (AI Daily Analysis)
/// Tương thích với cấu trúc Cloud Firestore: users/{uid}/ai_daily_analysis/{date}
class AiDailyAnalysis {
  final String dateKey; // Định dạng YYYY-MM-DD (Ví dụ: 2026-11-16)
  final String overallSummary; // 1. Tổng quan sức khỏe hôm nay
  final String bloodPressureEvaluation; // 2. Nhận xét về chỉ số huyết áp
  final String heartRateEvaluation; // 3. Nhận xét về nhịp tim
  final String notableConcerns; // 4. Những dữ liệu cần chú ý
  final String environmentCorrelation; // 5. Mối liên hệ môi trường & tim mạch
  final String lifestyleRecommendations; // 6. Khuyến nghị theo dõi sức khỏe
  final Map<String, dynamic> healthSnapshot; // Snapshot chỉ số SYS, DIA, PUL, Sleep
  final Map<String, dynamic> environmentSnapshot; // Snapshot AQI, PM2.5, Temp, Humidity
  final DateTime createdAt;

  AiDailyAnalysis({
    required this.dateKey,
    required this.overallSummary,
    required this.bloodPressureEvaluation,
    required this.heartRateEvaluation,
    required this.notableConcerns,
    required this.environmentCorrelation,
    required this.lifestyleRecommendations,
    required this.healthSnapshot,
    required this.environmentSnapshot,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  Map<String, dynamic> toMap() {
    return {
      'date_key': dateKey,
      'summary': overallSummary,
      'blood_pressure_evaluation': bloodPressureEvaluation,
      'heart_rate_evaluation': heartRateEvaluation,
      'notable_concerns': notableConcerns,
      'environment_correlation': environmentCorrelation,
      'recommendations': lifestyleRecommendations,
      'health_data_snapshot': healthSnapshot,
      'environment_snapshot': environmentSnapshot,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory AiDailyAnalysis.fromMap(Map<String, dynamic> map, {String? docId}) {
    return AiDailyAnalysis(
      dateKey: docId ?? (map['date_key'] as String? ?? ''),
      overallSummary: map['summary'] as String? ?? 'Chưa có dữ liệu tổng quan.',
      bloodPressureEvaluation: map['blood_pressure_evaluation'] as String? ?? '',
      heartRateEvaluation: map['heart_rate_evaluation'] as String? ?? '',
      notableConcerns: map['notable_concerns'] as String? ?? '',
      environmentCorrelation: map['environment_correlation'] as String? ?? '',
      lifestyleRecommendations: map['recommendations'] as String? ?? '',
      healthSnapshot: (map['health_data_snapshot'] as Map<dynamic, dynamic>?)?.cast<String, dynamic>() ?? {},
      environmentSnapshot: (map['environment_snapshot'] as Map<dynamic, dynamic>?)?.cast<String, dynamic>() ?? {},
      createdAt: map['created_at'] != null
          ? DateTime.tryParse(map['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}
