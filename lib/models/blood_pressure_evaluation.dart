import 'package:flutter/material.dart';

/// Kết quả đánh giá chỉ số Huyết áp thông minh
class BloodPressureEvaluation {
  /// Tên trạng thái (Bình thường, Hơi cao, Cao độ 1, Cao độ 2, Nguy hiểm)
  final String status;

  /// Màu sắc đại diện cho mức độ cảnh báo
  final Color color;

  /// Cờ đánh dấu tình trạng khẩn cấp (> 180 hoặc > 120) cần nhấp nháy và chuông báo
  final bool isCritical;

  /// Diễn giải chi tiết hỗ trợ người bệnh
  final String description;

  const BloodPressureEvaluation({
    required this.status,
    required this.color,
    this.isCritical = false,
    required this.description,
  });
}

/// THUẬT TOÁN CẢNH BÁO HUYẾT ÁP THÔNG MINH (SMART LOGIC)
/// Phân loại chính xác dựa trên bảng phân loại Y tế chuẩn quốc tế (AHA/ESH):
/// 1. Nguy hiểm:  Tâm thu > 180  HOẶC Tâm trương > 120 -> Nhấp nháy Đỏ cờ + Chuông báo
/// 2. Cao độ 2:   Tâm thu >= 140 HOẶC Tâm trương >= 90  -> Đỏ thẫm
/// 3. Cao độ 1:   Tâm thu 130-139 HOẶC Tâm trương 80-89  -> Màu Cam
/// 4. Hơi cao:    Tâm thu 120-129 VÀ  Tâm trương < 80   -> Màu Vàng
/// 5. Bình thường: Tâm thu < 120  VÀ  Tâm trương < 80   -> Màu Xanh lá
BloodPressureEvaluation evaluateBloodPressure(int systolic, int diastolic) {
  // 1. Mức NGUY HIỂM (Cơn tăng huyết áp khẩn cấp)
  if (systolic > 180 || diastolic > 120) {
    return const BloodPressureEvaluation(
      status: 'Nguy hiểm',
      color: Color(0xFFFF003F), // Đỏ cờ rực sáng
      isCritical: true,
      description: 'Cơn tăng huyết áp khẩn cấp! Vui lòng liên hệ hỗ trợ y tế ngay lập tức.',
    );
  }

  // 2. Mức CAO ĐỘ 2 (Tăng huyết áp giai đoạn 2)
  if (systolic >= 140 || diastolic >= 90) {
    return const BloodPressureEvaluation(
      status: 'Cao độ 2',
      color: Color(0xFFDC2626), // Đỏ thẫm
      description: 'Huyết áp đang ở mức cao. Cần nghỉ ngơi tại chỗ và theo dõi sát sao.',
    );
  }

  // 3. Mức CAO ĐỘ 1 (Tăng huyết áp giai đoạn 1)
  if ((systolic >= 130 && systolic <= 139) || (diastolic >= 80 && diastolic <= 89)) {
    return const BloodPressureEvaluation(
      status: 'Cao độ 1',
      color: Color(0xFFF97316), // Màu Cam
      description: 'Huyết áp bắt đầu vượt ngưỡng an toàn. Hạn chế căng thẳng và thức ăn mặn.',
    );
  }

  // 4. Mức HƠI CAO (Huyết áp bình thường cao / Tiền tăng huyết áp)
  if ((systolic >= 120 && systolic <= 129) && diastolic < 80) {
    return const BloodPressureEvaluation(
      status: 'Hơi cao',
      color: Color(0xFFFBBF24), // Màu Vàng
      description: 'Huyết áp hơi cao hơn chuẩn lý tưởng. Cần uống đủ nước và vận động nhẹ.',
    );
  }

  // 5. Mức BÌNH THƯỜNG (Lý tưởng)
  if (systolic < 120 && diastolic < 80) {
    return const BloodPressureEvaluation(
      status: 'Bình thường',
      color: Color(0xFF4ADE80), // Màu Xanh lá
      description: 'Chỉ số huyết áp và nhịp tim của bạn rất tuyệt vời. Hãy duy trì nhé!',
    );
  }

  // Trường hợp huyết áp thấp hoặc các trường hợp ngoại lệ
  return const BloodPressureEvaluation(
    status: 'Cần theo dõi',
    color: Color(0xFF60A5FA), // Xanh lam
    description: 'Chỉ số đo cần được đối chiếu thêm với các thời điểm khác trong ngày.',
  );
}

