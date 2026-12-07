/// ============================================================================
/// SMARTHEALTH - TẬP TRUNG CẤU HÌNH API TOÀN DỰ ÁN (API CONSTANTS & CONFIG)
/// ============================================================================
/// File này quản lý tập trung toàn bộ API Keys, Endpoints và cấu hình dịch vụ
/// bên thứ ba được sử dụng trong ứng dụng SmartHealth:
/// 1. Google Gemini AI API (Phân tích sức khỏe cá nhân hóa chuẩn y khoa)
/// 2. Google Cloud / Firebase Services (Đồng bộ đám mây đa nền tảng)
/// 3. Google Maps API (Bản đồ trực quan hóa dữ liệu môi trường)
/// 4. Open-Meteo API (Thời tiết & Chất lượng không khí thời gian thực)
/// ============================================================================

class ApiConstants {
  // Private constructor ngăn việc vô tình tạo instance của lớp hằng số
  ApiConstants._();

  // ==========================================================================
  // 1. GOOGLE GEMINI AI API (TRÍ TUỆ NHÂN TẠO PHÂN TÍCH SỨC KHỎE)
  // ==========================================================================
  /// API Key xác thực với Google AI Studio (Gemini Live API)
  /// Đọc từ biến môi trường `--dart-define-from-file=.env` (mặc định chuỗi rỗng nếu chưa cấu hình).
  static const String geminiApiKey = String.fromEnvironment(
    'GEMINI_API_KEY',
    defaultValue: '',
  );

  /// Danh sách các mô hình Gemini được hệ thống tự động thử nghiệm (Failover Engine):
  /// - gemini-1.5-flash: Mô hình siêu tốc độ (1-2s), tối ưu realtime cho ứng dụng y tế.
  /// - gemini-2.0-flash: Mô hình Flash thế hệ mới nhất của Google.
  /// - gemini-1.5-flash-8b: Mô hình siêu nhẹ, độ trễ cực thấp.
  /// - gemini-1.5-pro: Mô hình suy luận sâu.
  static const List<String> geminiModels = [
    'gemini-1.5-flash',
    'gemini-2.0-flash',
    'gemini-1.5-flash-8b',
    'gemini-1.5-pro',
  ];

  /// Mô hình Gemini được ưu tiên sử dụng mặc định
  static const String defaultGeminiModel = 'gemini-1.5-flash';

  // ==========================================================================
  // 2. FIREBASE & GOOGLE CLOUD SERVICES (ĐỒNG BỘ DỮ LIỆU ĐÁM MÂY)
  // ==========================================================================
  /// API Key định danh ứng dụng với Google Cloud / Firebase Web Client
  /// Đọc từ biến môi trường `--dart-define-from-file=.env` (mặc định chuỗi rỗng nếu chưa cấu hình).
  static const String firebaseApiKey = String.fromEnvironment(
    'FIREBASE_API_KEY',
    defaultValue: '',
  );

  /// Project ID duy nhất trên Google Firebase Console
  static const String firebaseProjectId = 'smarthealth-3c5d9';

  /// Cloud Project Number (Sender ID) dùng cho thông báo và xác thực
  static const String firebaseMessagingSenderId = '101207973057';

  /// App ID định danh ứng dụng Android trong Firebase
  static const String firebaseAndroidAppId = '1:101207973057:android:5e73cebea2dda1c3514840';

  /// Cloud Storage Bucket lưu trữ tệp tin và báo cáo xuất dữ liệu y tế
  static const String firebaseStorageBucket = 'smarthealth-3c5d9.firebasestorage.app';

  /// Tên miền xác thực danh tính bệnh nhân (Firebase Authentication Domain)
  static const String firebaseAuthDomain = 'smarthealth-3c5d9.firebaseapp.com';

  // ==========================================================================
  // 3. GOOGLE MAPS API (BẢN ĐỒ VỊ TRÍ & QUAN TRẮC MÔI TRƯỜNG)
  // ==========================================================================
  /// API Key kích hoạt Google Maps SDK trên Android và Web
  /// Đọc từ biến môi trường `--dart-define-from-file=.env` (mặc định chuỗi rỗng nếu chưa cấu hình).
  static const String googleMapsApiKey = String.fromEnvironment(
    'GOOGLE_MAPS_API_KEY',
    defaultValue: '',
  );

  // ==========================================================================
  // 4. OPEN-METEO API (THỜI TIẾT & CHẤT LƯỢNG KHÔNG KHÍ TOÀN CẦU)
  // ==========================================================================
  /// Endpoint lấy dữ liệu dự báo thời tiết (Nhiệt độ, độ ẩm, tốc độ gió)
  static const String openMeteoWeatherBaseUrl = 'https://api.open-meteo.com/v1/forecast';

  /// Endpoint lấy dữ liệu chất lượng không khí (US AQI, PM2.5, PM10, CO, NO2, O3, SO2)
  static const String openMeteoAirQualityBaseUrl = 'https://air-quality-api.open-meteo.com/v1/air-quality';

  /// Endpoint tìm kiếm và định vị tọa độ địa danh toàn cầu (Geocoding)
  static const String openMeteoGeocodingBaseUrl = 'https://geocoding-api.open-meteo.com/v1/search';
}

