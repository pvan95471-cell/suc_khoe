import 'package:shared_preferences/shared_preferences.dart';
import '../models/blood_pressure_record.dart';

/// Dịch vụ quản trị Lưu trữ dữ liệu cục bộ (Local Storage) cho SmartHealth
/// Sử dụng SharedPreferences để lưu chuỗi JSON danh sách bản ghi huyết áp.
class StorageService {
  // Key lưu trữ trong SharedPreferences
  static const String _bpRecordsKey = 'smarthealth_blood_pressure_records';

  // Khởi tạo Singleton pattern để dùng chung 1 instance trong toàn bộ ứng dụng
  static final StorageService _instance = StorageService._internal();
  factory StorageService() => _instance;
  StorageService._internal();

  /// Lưu một bản ghi huyết áp mới vào Local Storage
  Future<bool> saveRecord(BloodPressureRecord record) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      
      // Lấy danh sách hiện tại
      final List<BloodPressureRecord> currentRecords = await getAllRecords();
      
      // Thêm bản ghi mới
      currentRecords.add(record);

      // Chuyển đổi danh sách đối tượng sang danh sách chuỗi JSON
      final List<String> jsonStringList =
          currentRecords.map((r) => r.toJson()).toList();

      // Lưu lại vào SharedPreferences
      return await prefs.setStringList(_bpRecordsKey, jsonStringList);
    } catch (e) {
      // ignore: avoid_print
      print('Lỗi khi lưu bản ghi huyết áp: $e');
      return false;
    }
  }

  /// Tiện ích lưu bản ghi mới và tự động trả về toàn bộ danh sách đã sắp xếp
  /// Giúp giao diện UI cập nhật setState tức thì mà không cần nạp lại thủ công
  Future<List<BloodPressureRecord>> saveAndGetUpdatedRecords(BloodPressureRecord record) async {
    final success = await saveRecord(record);
    if (!success) {
      throw Exception('Không thể lưu trữ bản ghi vào bộ nhớ cục bộ.');
    }
    return await getAllRecords();
  }

  /// Lấy danh sách toàn bộ lịch sử đo huyết áp (sắp xếp tăng dần theo thời gian)
  Future<List<BloodPressureRecord>> getAllRecords() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final List<String>? jsonStringList = prefs.getStringList(_bpRecordsKey);

      // Nếu lần đầu mở ứng dụng chưa có dữ liệu, tự động tạo 7 bản ghi mẫu
      // để biểu đồ hiển thị trực quan thay vì màn hình trống
      if (jsonStringList == null || jsonStringList.isEmpty) {
        final initialMockData = _generateInitialMockRecords();
        await _saveBatchRecords(initialMockData);
        return initialMockData;
      }

      // Parse danh sách JSON sang List<BloodPressureRecord>
      final List<BloodPressureRecord> records = jsonStringList
          .map((jsonStr) => BloodPressureRecord.fromJson(jsonStr))
          .toList();

      // Sắp xếp theo thứ tự thời gian tăng dần (cũ nhất -> mới nhất)
      records.sort((a, b) => a.timestamp.compareTo(b.timestamp));

      return records;
    } catch (e) {
      // ignore: avoid_print
      print('Lỗi khi đọc lịch sử huyết áp: $e');
      return [];
    }
  }

  /// Lưu một danh sách bản ghi cùng lúc (dùng cho khởi tạo ban đầu)
  Future<bool> _saveBatchRecords(List<BloodPressureRecord> records) async {
    final prefs = await SharedPreferences.getInstance();
    final List<String> jsonList = records.map((r) => r.toJson()).toList();
    return await prefs.setStringList(_bpRecordsKey, jsonList);
  }

  /// Xóa toàn bộ dữ liệu (hỗ trợ reset hoặc kiểm thử)
  Future<bool> clearAllRecords() async {
    final prefs = await SharedPreferences.getInstance();
    return await prefs.remove(_bpRecordsKey);
  }

  /// Khởi tạo dữ liệu mẫu 7 ngày gần nhất cho lần đầu người dùng trải nghiệm app
  List<BloodPressureRecord> _generateInitialMockRecords() {
    final now = DateTime.now();
    return [
      BloodPressureRecord(
        id: 'sample_1',
        systolic: 118,
        diastolic: 78,
        heartRate: 70,
        timestamp: now.subtract(const Duration(days: 6)),
      ),
      BloodPressureRecord(
        id: 'sample_2',
        systolic: 122,
        diastolic: 82,
        heartRate: 74,
        timestamp: now.subtract(const Duration(days: 5)),
      ),
      BloodPressureRecord(
        id: 'sample_3',
        systolic: 120,
        diastolic: 79,
        heartRate: 72,
        timestamp: now.subtract(const Duration(days: 4)),
      ),
      BloodPressureRecord(
        id: 'sample_4',
        systolic: 126,
        diastolic: 84,
        heartRate: 75,
        timestamp: now.subtract(const Duration(days: 3)),
      ),
      BloodPressureRecord(
        id: 'sample_5',
        systolic: 121,
        diastolic: 80,
        heartRate: 71,
        timestamp: now.subtract(const Duration(days: 2)),
      ),
      BloodPressureRecord(
        id: 'sample_6',
        systolic: 124,
        diastolic: 83,
        heartRate: 73,
        timestamp: now.subtract(const Duration(days: 1)),
      ),
      BloodPressureRecord(
        id: 'sample_7',
        systolic: 120,
        diastolic: 80,
        heartRate: 72,
        timestamp: now,
      ),
    ];
  }
}

