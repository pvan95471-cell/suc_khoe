import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Mô hình Hồ sơ y tế cá nhân (Medical Profile)
/// Quản lý thông tin thể trạng, BMI và tiền sử bệnh lý nền
class MedicalProfile {
  final String fullName;
  final int age;
  final String gender; // 'Nam' hoặc 'Nữ'
  final double height; // cm
  final double weight; // kg
  final List<String> conditions; // Danh sách tiền sử bệnh lý

  const MedicalProfile({
    required this.fullName,
    required this.age,
    required this.gender,
    required this.height,
    required this.weight,
    required this.conditions,
  });

  /// Các thuộc tính getter tương thích
  double get heightCm => height;
  double get weightKg => weight;
  List<String> get preExistingConditions => conditions;

  /// Hồ sơ mẫu mặc định ban đầu
  factory MedicalProfile.defaultProfile() {
    return const MedicalProfile(
      fullName: 'Nguyễn Tuấn Anh',
      age: 55,
      gender: 'Nam',
      height: 170.0,
      weight: 75.0,
      conditions: ['Mỡ máu cao', 'Huyết áp di truyền'],
    );
  }

  /// Tính chỉ số khối cơ thể (BMI) = Cân nặng (kg) / (Chiều cao (m) ^ 2)
  double get bmi {
    if (height <= 0) return 0.0;
    final heightInMeters = height / 100;
    return weight / (heightInMeters * heightInMeters);
  }

  /// Phân loại thể trạng theo chuẩn BMI châu Á (WHO/WPRO):
  /// - Dưới 18.5: Thiếu cân
  /// - 18.5 đến 22.9: Bình thường
  /// - 23.0 đến 24.9: Thừa cân
  /// - Từ 25.0 trở lên: Béo phì
  String get bmiCategory {
    final value = bmi;
    if (value < 18.5) return 'Thiếu cân';
    if (value < 23.0) return 'Bình thường';
    if (value < 25.0) return 'Thừa cân';
    return 'Béo phì';
  }

  /// Màu sắc trực quan tương ứng với phân loại BMI
  Color get bmiColor {
    final value = bmi;
    if (value < 18.5) return const Color(0xFF60A5FA); // Xanh lam
    if (value < 23.0) return const Color(0xFF4ADE80); // Xanh lá
    if (value < 25.0) return const Color(0xFFFBBF24); // Vàng
    return const Color(0xFFEF4444); // Đỏ
  }

  /// Định dạng chuỗi tiền sử bệnh nền
  String get conditionsFormatted {
    if (conditions.isEmpty) return 'Không ghi nhận';
    return conditions.join(', ');
  }

  Map<String, dynamic> toMap() {
    return {
      'fullName': fullName,
      'age': age,
      'gender': gender,
      'height': height,
      'weight': weight,
      'conditions': conditions,
    };
  }

  factory MedicalProfile.fromMap(Map<String, dynamic> map) {
    return MedicalProfile(
      fullName: (map['fullName'] as String?) ?? 'Người dùng',
      age: (map['age'] as num?)?.toInt() ?? 50,
      gender: (map['gender'] as String?) ?? 'Nam',
      height: (map['height'] as num?)?.toDouble() ?? 170.0,
      weight: (map['weight'] as num?)?.toDouble() ?? 70.0,
      conditions: (map['conditions'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
    );
  }

  String toJson() => json.encode(toMap());

  factory MedicalProfile.fromJson(String source) =>
      MedicalProfile.fromMap(json.decode(source) as Map<String, dynamic>);

  // === CÁC TIỆN ÍCH LƯU & ĐỌC TỪ LOCAL STORAGE (SharedPreferences) ===
  static const String _prefKey = 'smarthealth_medical_profile';

  /// Lưu hồ sơ vào SharedPreferences (hỗ trợ phân tách dữ liệu theo từng userId)
  Future<bool> saveToPrefs([String? userId]) async {
    final prefs = await SharedPreferences.getInstance();
    final effectiveKey = (userId != null && userId.isNotEmpty) ? '${_prefKey}_$userId' : _prefKey;
    final res = await prefs.setString(effectiveKey, toJson());
    // Đồng thời cập nhật key chung để tương thích
    await prefs.setString(_prefKey, toJson());
    return res;
  }

  /// Nạp hồ sơ từ SharedPreferences theo từng userId riêng biệt
  static Future<MedicalProfile> loadFromPrefs([String? userId]) async {
    final prefs = await SharedPreferences.getInstance();
    final hasSpecificUser = userId != null && userId.isNotEmpty && userId != 'guest_user';
    final effectiveKey = hasSpecificUser ? '${_prefKey}_$userId' : _prefKey;
    
    // Nếu có userId cụ thể, chỉ đọc đúng key của user đó, không đọc lẫn sang key chung của tài khoản khác
    final jsonStr = hasSpecificUser 
        ? prefs.getString(effectiveKey) 
        : (prefs.getString(effectiveKey) ?? prefs.getString(_prefKey));

    if (jsonStr == null || jsonStr.isEmpty) {
      final defaultProf = MedicalProfile.defaultProfile();
      await defaultProf.saveToPrefs(userId);
      return defaultProf;
    }
    try {
      return MedicalProfile.fromJson(jsonStr);
    } catch (_) {
      return MedicalProfile.defaultProfile();
    }
  }
}

