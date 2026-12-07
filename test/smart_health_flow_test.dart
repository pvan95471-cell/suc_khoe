import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_health/models/blood_pressure_record.dart';
import 'package:smart_health/models/blood_pressure_evaluation.dart';
import 'package:smart_health/models/environment_data.dart';
import 'package:smart_health/services/ai_service.dart';

void main() {
  group('=== PHẦN 1: KIỂM THỬ DỮ LIỆU SQLITE (LOCAL DATABASE) ===', () {
    test('Tạo bản ghi 120/80 mmHg -> Lưu cấu trúc SQL -> Đọc lại khớp và is_synced = 0', () {
      final now = DateTime.now();

      // 1. Tạo bản ghi Huyết áp đo được từ người dùng
      final record = BloodPressureRecord(
        id: 'test_record_001',
        systolic: 120,
        diastolic: 80,
        heartRate: 72,
        timestamp: now,
        isSynced: false, // Mới đo tại máy, chưa đồng bộ lên Firebase
      );

      // 2. Chuyển đổi sang Map đại diện cho hàng (Row) trong bảng SQLite
      final sqlMap = record.toMap();

      // Kiểm tra cấu trúc các cột trong SQLite
      expect(sqlMap['id'], 'test_record_001');
      expect(sqlMap['systolic'], 120);
      expect(sqlMap['diastolic'], 80);
      expect(sqlMap['heart_rate'], 72);
      expect(sqlMap['is_synced'], 0, reason: 'Bản ghi mới lưu vào SQLite phải có is_synced = 0');

      // 3. Giả lập việc đọc (Query) lại hàng từ SQLite lên Model
      final retrievedRecord = BloodPressureRecord.fromMap(sqlMap);

      expect(retrievedRecord.id, record.id);
      expect(retrievedRecord.systolic, 120);
      expect(retrievedRecord.diastolic, 80);
      expect(retrievedRecord.heartRate, 72);
      expect(retrievedRecord.isSynced, isFalse, reason: 'isSynced phải là false khi is_synced = 0');
    });

    test('Kiểm tra thuật toán Smart Logic cảnh báo 5 cấp độ huyết áp', () {
      // 1. Bình thường: < 120 VÀ < 80
      final evalNormal = evaluateBloodPressure(115, 75);
      expect(evalNormal.status, 'Bình thường');
      expect(evalNormal.color, const Color(0xFF4ADE80)); // Xanh lá
      expect(evalNormal.isCritical, isFalse);

      // 2. Hơi cao: 120-129 VÀ < 80
      final evalElevated = evaluateBloodPressure(125, 78);
      expect(evalElevated.status, 'Hơi cao');
      expect(evalElevated.color, const Color(0xFFFBBF24)); // Vàng
      expect(evalElevated.isCritical, isFalse);

      // 3. Cao độ 1: 130-139 HOẶC 80-89
      final evalStage1 = evaluateBloodPressure(135, 84);
      expect(evalStage1.status, 'Cao độ 1');
      expect(evalStage1.color, const Color(0xFFF97316)); // Cam

      // 4. Cao độ 2: >= 140 HOẶC >= 90
      final evalStage2 = evaluateBloodPressure(145, 92);
      expect(evalStage2.status, 'Cao độ 2');
      expect(evalStage2.color, const Color(0xFFDC2626)); // Đỏ thẫm

      // 5. Nguy hiểm (Khẩn cấp): > 180 HOẶC > 120 -> Nhấp nháy Đỏ cờ
      final evalEmergency = evaluateBloodPressure(185, 125);
      expect(evalEmergency.status, 'Nguy hiểm');
      expect(evalEmergency.color, const Color(0xFFFF003F)); // Đỏ cờ
      expect(evalEmergency.isCritical, isTrue, reason: 'Mức nguy hiểm phải bật cờ isCritical để kích hoạt rung & nhấp nháy');
    });
  });

  group('=== PHẦN 2: KIỂM THỬ LOGIC ĐỒNG BỘ CLOUD (FIREBASE SYNC) ===', () {
    test('Giả lập quét SQLite (is_synced == 0) -> Đẩy Firebase thành công -> Cập nhật is_synced = 1', () async {
      // 1. Giả lập bảng SQLite với 2 bản ghi cục bộ chưa đồng bộ
      final mockSqliteTable = <String, Map<String, dynamic>>{
        'bp_01': {
          'id': 'bp_01',
          'systolic': 130,
          'diastolic': 85,
          'heart_rate': 78,
          'timestamp': DateTime.now().toIso8601String(),
          'is_synced': 0,
        },
        'bp_02': {
          'id': 'bp_02',
          'systolic': 120,
          'diastolic': 80,
          'heart_rate': 70,
          'timestamp': DateTime.now().toIso8601String(),
          'is_synced': 0,
        },
      };

      // Giả lập Cloud Firestore database
      final mockFirestoreCloud = <String, Map<String, dynamic>>{};

      // 2. Hàm giả lập logic đồng bộ syncDataToFirebase()
      Future<bool> simulateSyncFlow() async {
        // Lấy các bản ghi có is_synced = 0
        final unsynced = mockSqliteTable.values.where((r) => r['is_synced'] == 0).toList();
        if (unsynced.isEmpty) return true;

        for (final item in unsynced) {
          final id = item['id'] as String;
          // Đẩy lên Firestore
          mockFirestoreCloud[id] = Map<String, dynamic>.from(item)..['is_synced'] = 1;
          // Cập nhật lại SQLite cục bộ: is_synced = 1
          mockSqliteTable[id]!['is_synced'] = 1;
        }
        return true;
      }

      // Kiểm tra trước khi đồng bộ
      expect(mockFirestoreCloud.isEmpty, isTrue);
      expect(mockSqliteTable['bp_01']!['is_synced'], 0);
      expect(mockSqliteTable['bp_02']!['is_synced'], 0);

      // 3. Thực thi đồng bộ
      final syncResult = await simulateSyncFlow();

      // 4. Xác nhận kết quả
      expect(syncResult, isTrue);
      expect(mockFirestoreCloud.length, 2, reason: 'Toàn bộ 2 bản ghi phải được đẩy lên Cloud Firestore');
      expect(mockSqliteTable['bp_01']!['is_synced'], 1, reason: 'Trạng thái bản ghi bp_01 trong SQLite phải chuyển thành 1');
      expect(mockSqliteTable['bp_02']!['is_synced'], 1, reason: 'Trạng thái bản ghi bp_02 trong SQLite phải chuyển thành 1');
    });
  });

  group('=== PHẦN 3: KIỂM THỬ MOCK API MÔI TRƯỜNG & AI GEMINI ===', () {
    test('Mock JSON OpenWeather & Air Pollution API -> Phân tích cảnh báo thông minh không bị crash', () {
      // 1. Giả lập chuỗi JSON trả về từ OpenWeatherMap Weather API
      const mockWeatherJsonString = '''
      {
        "coord": {"lon": 105.85, "lat": 21.02},
        "weather": [{"id": 800, "main": "Clear", "description": "clear sky"}],
        "main": {
          "temp": 36.5,
          "feels_like": 40.2,
          "humidity": 88
        },
        "name": "Hà Nội"
      }
      ''';

      // 2. Giả lập chuỗi JSON trả về từ OpenWeatherMap Air Pollution API (AQI = 4 -> mức xấu ~ 170)
      const mockAirPollutionJsonString = '''
      {
        "list": [
          {
            "main": {"aqi": 4},
            "components": {"pm2_5": 85.2, "pm10": 120.0}
          }
        ]
      }
      ''';

      // Parse JSON an toàn
      final weatherMap = json.decode(mockWeatherJsonString) as Map<String, dynamic>;
      final airMap = json.decode(mockAirPollutionJsonString) as Map<String, dynamic>;

      final temp = (weatherMap['main']['temp'] as num).toDouble();
      final humidity = (weatherMap['main']['humidity'] as num).toInt();
      final cityName = weatherMap['name'] as String;

      final rawAqiLevel = (airMap['list'][0]['main']['aqi'] as num).toInt();
      // Ánh xạ mức 4 -> AQI 170
      final int standardAqi = rawAqiLevel == 4 ? 170 : 42;

      // 3. Khởi tạo EnvironmentData qua factory logic thông minh
      final envData = EnvironmentData.fromValues(
        temp: temp,
        humidity: humidity,
        aqi: standardAqi,
        locationName: cityName,
      );

      // Kiểm tra dữ liệu
      expect(envData.temperature, 36.5);
      expect(envData.humidity, 88);
      expect(envData.aqi, 170);
      expect(envData.locationName, 'Hà Nội');

      // Kiểm tra độ ưu tiên của Logic Thông minh: AQI > 100 phải báo ô nhiễm
      expect(envData.advice, 'Không khí đang ô nhiễm, không nên tập thể dục ngoài trời lúc này!');
      expect(envData.adviceColor, const Color(0xFFEF4444), reason: 'Ô nhiễm không khí AQI > 100 phải hiển thị màu Đỏ');
    });

    test('Mock Gemini AI Service -> Phân tích đa chiều Huyết áp, Thời tiết & Giấc ngủ không bị crash', () async {
      final aiService = AiService();

      final bpRecord = BloodPressureRecord(
        id: 'test_ai',
        systolic: 145,
        diastolic: 95,
        heartRate: 88,
        timestamp: DateTime.now(),
      );

      final envData = EnvironmentData.fromValues(
        temp: 34.0,
        humidity: 70,
        aqi: 120,
        locationName: 'TP. Hồ Chí Minh',
      );

      // Gọi hàm phân tích (tự động chạy chế độ thông minh khi chưa có API Key)
      final analysisResult = await aiService.analyzeHealthAndEnvironment(
        bpRecord: bpRecord,
        envData: envData,
        sleepDuration: '5h 45m',
      );

      expect(analysisResult, isNotEmpty);
      expect(analysisResult.contains('Đánh giá Tim mạch'), isTrue);
      expect(analysisResult.contains('Khuyến nghị'), isTrue);
      expect(analysisResult.contains('Cảnh báo'), isTrue);
    });
  });
}

