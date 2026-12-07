import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

/// Mô hình dữ liệu Nhắc nhở Uống thuốc (Medication Reminder)
class MedicationReminder {
  final int id; // ID số nguyên dùng cho Notification ID
  final String medicineName;
  final String dosage; // Ví dụ: "1 viên sau ăn sáng"
  final int hour; // 0 - 23
  final int minute; // 0 - 59
  final bool isActive;

  const MedicationReminder({
    required this.id,
    required this.medicineName,
    required this.dosage,
    required this.hour,
    required this.minute,
    this.isActive = true,
  });

  /// Hiển thị giờ dạng 2 chữ số (VD: 08:30)
  String get formattedTime {
    final h = hour.toString().padLeft(2, '0');
    final m = minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'medicineName': medicineName,
      'dosage': dosage,
      'hour': hour,
      'minute': minute,
      'isActive': isActive,
    };
  }

  factory MedicationReminder.fromMap(Map<String, dynamic> map) {
    return MedicationReminder(
      id: (map['id'] as num).toInt(),
      medicineName: map['medicineName'] as String,
      dosage: map['dosage'] as String,
      hour: (map['hour'] as num).toInt(),
      minute: (map['minute'] as num).toInt(),
      isActive: (map['isActive'] as bool?) ?? true,
    );
  }

  String toJson() => json.encode(toMap());

  factory MedicationReminder.fromJson(String source) =>
      MedicationReminder.fromMap(json.decode(source) as Map<String, dynamic>);

  MedicationReminder copyWith({
    int? id,
    String? medicineName,
    String? dosage,
    int? hour,
    int? minute,
    bool? isActive,
  }) {
    return MedicationReminder(
      id: id ?? this.id,
      medicineName: medicineName ?? this.medicineName,
      dosage: dosage ?? this.dosage,
      hour: hour ?? this.hour,
      minute: minute ?? this.minute,
      isActive: isActive ?? this.isActive,
    );
  }

  // === LOCAL STORAGE LƯU DANH SÁCH THUỐC ===
  static const String _key = 'smarthealth_medications_list';

  static Future<List<MedicationReminder>> loadAll() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonList = prefs.getStringList(_key);
    if (jsonList == null || jsonList.isEmpty) {
      // Dữ liệu mẫu ban đầu
      return [
        const MedicationReminder(
          id: 101,
          medicineName: 'Amlodipine 5mg',
          dosage: '1 viên sau bữa sáng',
          hour: 8,
          minute: 0,
          isActive: true,
        ),
        const MedicationReminder(
          id: 102,
          medicineName: 'Losartan 50mg',
          dosage: '1 viên sau bữa tối',
          hour: 20,
          minute: 0,
          isActive: true,
        ),
      ];
    }
    return jsonList.map((e) => MedicationReminder.fromJson(e)).toList();
  }

  static Future<bool> saveAll(List<MedicationReminder> list) async {
    final prefs = await SharedPreferences.getInstance();
    final jsonList = list.map((e) => e.toJson()).toList();
    return await prefs.setStringList(_key, jsonList);
  }
}

