import 'package:flutter/material.dart';

/// Dữ liệu chất lượng không khí theo từng giờ (Hourly AQI Forecast)
class HourlyAqi {
  final DateTime time;
  final int aqi;
  final double pm25;
  final double pm10;
  final double temp;

  const HourlyAqi({
    required this.time,
    required this.aqi,
    this.pm25 = 0.0,
    this.pm10 = 0.0,
    this.temp = 0.0,
  });
}

/// Mô hình địa điểm tìm kiếm và lưu yêu thích
class SavedLocation {
  final String name;
  final String? adminName;
  final String country;
  final double latitude;
  final double longitude;

  const SavedLocation({
    required this.name,
    this.adminName,
    this.country = 'Việt Nam',
    required this.latitude,
    required this.longitude,
  });

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'adminName': adminName,
      'country': country,
      'latitude': latitude,
      'longitude': longitude,
    };
  }

  factory SavedLocation.fromMap(Map<String, dynamic> map) {
    return SavedLocation(
      name: map['name'] ?? '',
      adminName: map['adminName'],
      country: map['country'] ?? 'Việt Nam',
      latitude: (map['latitude'] as num).toDouble(),
      longitude: (map['longitude'] as num).toDouble(),
    );
  }

  String get fullDisplayName {
    if (adminName != null && adminName!.isNotEmpty && adminName != name) {
      return '$name, $adminName';
    }
    return name;
  }
}

/// Mô hình dữ liệu Môi trường thông minh toàn diện
class EnvironmentData {
  /// Nhiệt độ (°C)
  final double temperature;

  /// Độ ẩm (%)
  final int humidity;

  /// Chỉ số chất lượng không khí AQI (0 - 500)
  final int aqi;

  /// Tên địa điểm/thành phố
  final String locationName;

  /// Dòng cảnh báo/khuyến nghị thông minh dựa trên chỉ số môi trường
  final String advice;

  /// Màu sắc tương ứng với mức độ cảnh báo (Xanh = Tốt, Vàng = Lưu ý, Cam/Đỏ = Nguy hiểm)
  final Color adviceColor;

  /// Tốc độ gió (km/h)
  final double windSpeed;

  /// Bụi mịn PM2.5 (µg/m³)
  final double pm25;

  /// Bụi PM10 (µg/m³)
  final double pm10;

  /// Khí Carbon Monoxide CO (µg/m³)
  final double co;

  /// Khí Nitrogen Dioxide NO2 (µg/m³)
  final double no2;

  /// Khí Ozone O3 (µg/m³)
  final double o3;

  /// Khí Sulphur Dioxide SO2 (µg/m³)
  final double so2;

  /// Tọa độ vị trí
  final double latitude;
  final double longitude;

  /// Thời điểm cập nhật
  final DateTime updatedAt;

  /// Dự báo AQI theo giờ
  final List<HourlyAqi> hourlyAqi;

  const EnvironmentData({
    required this.temperature,
    required this.humidity,
    required this.aqi,
    required this.locationName,
    required this.advice,
    required this.adviceColor,
    this.windSpeed = 10.0,
    this.pm25 = 15.0,
    this.pm10 = 28.0,
    this.co = 320.0,
    this.no2 = 18.0,
    this.o3 = 25.0,
    this.so2 = 6.0,
    this.latitude = 21.0285,
    this.longitude = 105.8542,
    DateTime? updatedAt,
    this.hourlyAqi = const [],
  }) : updatedAt = updatedAt ?? const _ConstDateTime(2026, 1, 1);

  /// Helper lấy màu theo mức AQI chuẩn
  static Color getAqiColor(int aqi) {
    if (aqi <= 50) return const Color(0xFF34D399); // Xanh lá - Tốt
    if (aqi <= 100) return const Color(0xFFFBBF24); // Vàng - Trung bình
    if (aqi <= 150) return const Color(0xFFFB923C); // Cam - Không tốt cho nhóm nhạy cảm
    if (aqi <= 200) return const Color(0xFFFB7185); // Đỏ - Không tốt
    if (aqi <= 300) return const Color(0xFFA855F7); // Tím - Rất không tốt
    return const Color(0xFF881337); // Đỏ nâu/Maroon - Nguy hại
  }

  /// Helper lấy danh mục AQI dạng text
  static String getAqiCategory(int aqi) {
    if (aqi <= 50) return 'Tốt';
    if (aqi <= 100) return 'Trung bình';
    if (aqi <= 150) return 'Kém (Nhạy cảm)';
    if (aqi <= 200) return 'Không tốt';
    if (aqi <= 300) return 'Rất không tốt';
    return 'Nguy hại';
  }

  /// Mô tả ngắn về mức độ tác động của AQI
  static String getAqiDescription(int aqi) {
    if (aqi <= 50) return 'Chất lượng không khí tốt, an toàn tuyệt đối cho tim mạch.';
    if (aqi <= 100) return 'Chấp nhận được. Nhóm người đặc biệt nhạy cảm nên hạn chế gắng sức kéo dài.';
    if (aqi <= 150) return 'Người có bệnh tim mạch, huyết áp hoặc hô hấp nên hạn chế vận động ngoài trời.';
    if (aqi <= 200) return 'Có hại cho sức khỏe mọi người. Bệnh nhân tim mạch nên ở trong nhà.';
    if (aqi <= 300) return 'Cảnh báo sức khỏe nghiêm trọng! Tránh hoàn toàn hoạt động thể chất ngoài trời.';
    return 'Cảnh báo khẩn cấp: Nguy hại toàn diện đến tính mạng tim mạch và hô hấp!';
  }

  Map<String, dynamic> toMap() {
    return {
      'temperature': temperature,
      'humidity': humidity,
      'aqi': aqi,
      'location_name': locationName,
      'advice': advice,
      'wind_speed': windSpeed,
      'pm25': pm25,
      'pm10': pm10,
      'co': co,
      'no2': no2,
      'o3': o3,
      'so2': so2,
      'latitude': latitude,
      'longitude': longitude,
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  factory EnvironmentData.fromMap(Map<String, dynamic> map) {
    final aqiVal = (map['aqi'] as num?)?.toInt() ?? 50;
    return EnvironmentData(
      temperature: (map['temperature'] as num?)?.toDouble() ?? 28.0,
      humidity: (map['humidity'] as num?)?.toInt() ?? 65,
      aqi: aqiVal,
      locationName: map['location_name'] as String? ?? 'Vị trí hiện tại',
      advice: map['advice'] as String? ?? 'Chất lượng không khí bình thường',
      adviceColor: getAqiColor(aqiVal),
      windSpeed: (map['wind_speed'] as num?)?.toDouble() ?? 10.0,
      pm25: (map['pm25'] as num?)?.toDouble() ?? 15.0,
      pm10: (map['pm10'] as num?)?.toDouble() ?? 28.0,
      co: (map['co'] as num?)?.toDouble() ?? 320.0,
      no2: (map['no2'] as num?)?.toDouble() ?? 18.0,
      o3: (map['o3'] as num?)?.toDouble() ?? 25.0,
      so2: (map['so2'] as num?)?.toDouble() ?? 6.0,
      latitude: (map['latitude'] as num?)?.toDouble() ?? 21.0285,
      longitude: (map['longitude'] as num?)?.toDouble() ?? 105.8542,
      updatedAt: map['updated_at'] != null
          ? DateTime.tryParse(map['updated_at'] as String) ?? DateTime.now()
          : DateTime.now(),
      hourlyAqi: const [],
    );
  }

  /// Dữ liệu mặc định ban đầu
  factory EnvironmentData.initial() {
    return EnvironmentData(
      temperature: 28.0,
      humidity: 65,
      aqi: 42,
      locationName: 'Vị trí hiện tại',
      advice: 'Môi trường lý tưởng để vận động nhẹ',
      adviceColor: const Color(0xFF34D399),
      windSpeed: 8.5,
      pm25: 14.2,
      pm10: 25.0,
      co: 310.0,
      no2: 16.5,
      o3: 24.0,
      so2: 5.2,
      latitude: 21.0285,
      longitude: 105.8542,
      updatedAt: DateTime.now(),
      hourlyAqi: const [],
    );
  }

  /// Khởi tạo và tự động đánh giá logic thông minh từ các thông số thực tế
  factory EnvironmentData.fromValues({
    required double temp,
    required int humidity,
    required int aqi,
    String locationName = 'Vị trí hiện tại',
    double windSpeed = 10.0,
    double pm25 = 15.0,
    double pm10 = 28.0,
    double co = 300.0,
    double no2 = 18.0,
    double o3 = 25.0,
    double so2 = 6.0,
    double latitude = 21.0285,
    double longitude = 105.8542,
    DateTime? updatedAt,
    List<HourlyAqi> hourlyAqi = const [],
  }) {
    String adviceText;
    Color adviceColor;

    // Đánh giá dựa trên AQI chuẩn
    if (aqi > 200) {
      adviceText = 'Ô nhiễm không khí cực kỳ nghiêm trọng! Ở trong nhà và bật máy lọc khí.';
      adviceColor = const Color(0xFFA855F7);
    } else if (aqi > 150) {
      adviceText = 'Không khí có hại cho sức khỏe, bệnh nhân tim mạch không nên ra ngoài!';
      adviceColor = const Color(0xFFFB7185);
    } else if (aqi > 100) {
      adviceText = 'Không khí không tốt cho người có tiền sử tim mạch, hạn chế vận động ngoài trời.';
      adviceColor = const Color(0xFFFB923C);
    } else if (temp > 36.0 || temp < 14.0) {
      adviceText = 'Nhiệt độ môi trường khắc nghiệt (${temp.toStringAsFixed(1)}°C), hãy chú ý huyết áp!';
      adviceColor = const Color(0xFFFBBF24);
    } else if (humidity > 85) {
      adviceText = 'Độ ẩm cao ($humidity%), cơ thể khó thoát mồ hôi, dễ mệt mỏi tim mạch.';
      adviceColor = const Color(0xFFFBBF24);
    } else {
      adviceText = 'Môi trường trong lành lý tưởng để đi bộ và rèn luyện tim mạch.';
      adviceColor = const Color(0xFF34D399);
    }

    return EnvironmentData(
      temperature: temp,
      humidity: humidity,
      aqi: aqi,
      locationName: locationName,
      advice: adviceText,
      adviceColor: adviceColor,
      windSpeed: windSpeed,
      pm25: pm25,
      pm10: pm10,
      co: co,
      no2: no2,
      o3: o3,
      so2: so2,
      latitude: latitude,
      longitude: longitude,
      updatedAt: updatedAt ?? DateTime.now(),
      hourlyAqi: hourlyAqi,
    );
  }
}

class _ConstDateTime implements DateTime {
  final int _year;
  final int _month;
  final int _day;

  const _ConstDateTime(this._year, this._month, this._day);

  @override
  int get year => _year;
  @override
  int get month => _month;
  @override
  int get day => _day;
  @override
  int get hour => 0;
  @override
  int get minute => 0;
  @override
  int get second => 0;
  @override
  int get millisecond => 0;
  @override
  int get microsecond => 0;
  @override
  bool get isUtc => false;
  @override
  String toIso8601String() => '$_year-$_month-$_day';
  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
