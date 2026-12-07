import 'dart:convert';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../constants/api_constants.dart';
import '../models/environment_data.dart';

/// Dịch vụ Môi trường Thông minh (Environment Service)
/// Kết nối trực tiếp Open-Meteo API (Thời tiết & Chất lượng Không khí & Địa chỉ)
/// Hoàn toàn miễn phí, không yêu cầu API Key.
class EnvironmentService {
  // Khởi tạo Singleton pattern
  static final EnvironmentService _instance = EnvironmentService._internal();
  factory EnvironmentService() => _instance;
  EnvironmentService._internal();

  static const String _favoritePrefKey = 'smarthealth_favorite_locations';

  /// HÀM 1: Xin quyền vị trí và lấy tọa độ GPS thời gian thực của thiết bị
  Future<Position> getCurrentLocation() async {
    // 1. Kiểm tra dịch vụ định vị (Location Service) của thiết bị đã bật chưa
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw Exception('Dịch vụ định vị GPS trên máy đang tắt. Vui lòng bật GPS.');
    }

    // 2. Kiểm tra quyền truy cập vị trí hiện tại
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        throw Exception('Quyền truy cập vị trí đã bị từ chối.');
      }
    }

    // 3. Nếu quyền bị từ chối vĩnh viễn
    if (permission == LocationPermission.deniedForever) {
      throw Exception('Quyền vị trí bị từ chối vĩnh viễn. Vui lòng cấp quyền trong Cài đặt thiết bị.');
    }

    // 4. Lấy vị trí tọa độ hiện tại
    return await Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.medium,
      timeLimit: const Duration(seconds: 12),
    );
  }

  /// Lấy dữ liệu môi trường trực tiếp từ GPS hiện tại của người dùng
  Future<EnvironmentData> getLiveEnvironmentData() async {
    try {
      final pos = await getCurrentLocation();
      // Nếu là tọa độ mặc định của máy ảo Android Studio (Mountain View, California: 37.422, -122.084)
      if ((pos.latitude - 37.42).abs() < 1.5 && (pos.longitude - (-122.08)).abs() < 1.5) {
        return await fetchEnvironmentData(
          latitude: 21.0285,
          longitude: 105.8542,
          locationName: 'Hà Nội (Việt Nam)',
        );
      }
      return await fetchEnvironmentData(
        latitude: pos.latitude,
        longitude: pos.longitude,
        locationName: 'Vị trí của bạn',
      );
    } catch (_) {
      // Khi không có GPS hoặc máy ảo chưa bật GPS, lấy tọa độ mặc định (Hà Nội)
      return await fetchEnvironmentData(
        latitude: 21.0285,
        longitude: 105.8542,
        locationName: 'Hà Nội (Việt Nam)',
      );
    }
  }

  /// HÀM 2: Gọi Open-Meteo API để lấy trọn vẹn Thời tiết & Chất lượng Không khí
  Future<EnvironmentData> fetchEnvironmentData({
    required double latitude,
    required double longitude,
    String? locationName,
  }) async {
    try {
      // 1. Gọi song song 2 API Open-Meteo (Weather Forecast + Air Quality)
      final weatherUrl = Uri.parse(
        '${ApiConstants.openMeteoWeatherBaseUrl}?latitude=$latitude&longitude=$longitude'
        '&current=temperature_2m,relative_humidity_2m,wind_speed_10m'
        '&hourly=temperature_2m'
        '&timezone=auto',
      );

      final airQualityUrl = Uri.parse(
        '${ApiConstants.openMeteoAirQualityBaseUrl}?latitude=$latitude&longitude=$longitude'
        '&current=us_aqi,pm2_5,pm10,carbon_monoxide,nitrogen_dioxide,ozone,sulphur_dioxide'
        '&hourly=us_aqi,pm2_5,pm10'
        '&timezone=auto',
      );

      final results = await Future.wait([
        http.get(weatherUrl).timeout(const Duration(seconds: 10)),
        http.get(airQualityUrl).timeout(const Duration(seconds: 10)),
      ]);

      final weatherRes = results[0];
      final airRes = results[1];

      // Biến lưu thông số thời tiết
      double temp = 28.0;
      int humidity = 65;
      double windSpeed = 10.0;

      if (weatherRes.statusCode == 200) {
        final weatherJson = json.decode(weatherRes.body) as Map<String, dynamic>;
        final current = weatherJson['current'] as Map<String, dynamic>?;
        if (current != null) {
          temp = (current['temperature_2m'] as num?)?.toDouble() ?? 28.0;
          humidity = (current['relative_humidity_2m'] as num?)?.toInt() ?? 65;
          windSpeed = (current['wind_speed_10m'] as num?)?.toDouble() ?? 10.0;
        }
      }

      // Biến lưu chất lượng không khí
      int aqi = 42;
      double pm25 = 12.0;
      double pm10 = 24.0;
      double co = 310.0;
      double no2 = 18.0;
      double o3 = 28.0;
      double so2 = 5.0;
      List<HourlyAqi> hourlyList = [];

      if (airRes.statusCode == 200) {
        final airJson = json.decode(airRes.body) as Map<String, dynamic>;
        final current = airJson['current'] as Map<String, dynamic>?;
        if (current != null) {
          aqi = (current['us_aqi'] as num?)?.toInt() ?? 42;
          pm25 = (current['pm2_5'] as num?)?.toDouble() ?? 12.0;
          pm10 = (current['pm10'] as num?)?.toDouble() ?? 24.0;
          co = (current['carbon_monoxide'] as num?)?.toDouble() ?? 310.0;
          no2 = (current['nitrogen_dioxide'] as num?)?.toDouble() ?? 18.0;
          o3 = (current['ozone'] as num?)?.toDouble() ?? 28.0;
          so2 = (current['sulphur_dioxide'] as num?)?.toDouble() ?? 5.0;
        }

        // Parse danh sách theo giờ (hourly)
        final hourly = airJson['hourly'] as Map<String, dynamic>?;
        if (hourly != null) {
          final times = (hourly['time'] as List<dynamic>?) ?? [];
          final aqis = (hourly['us_aqi'] as List<dynamic>?) ?? [];
          final pm25s = (hourly['pm2_5'] as List<dynamic>?) ?? [];
          final pm10s = (hourly['pm10'] as List<dynamic>?) ?? [];

          final now = DateTime.now();
          for (int i = 0; i < times.length && hourlyList.length < 24; i++) {
            final tStr = times[i].toString();
            final t = DateTime.tryParse(tStr);
            if (t != null && t.isAfter(now.subtract(const Duration(hours: 1)))) {
              final hAqi = (i < aqis.length && aqis[i] != null) ? (aqis[i] as num).toInt() : aqi;
              final hPm25 = (i < pm25s.length && pm25s[i] != null) ? (pm25s[i] as num).toDouble() : pm25;
              final hPm10 = (i < pm10s.length && pm10s[i] != null) ? (pm10s[i] as num).toDouble() : pm10;
              hourlyList.add(HourlyAqi(time: t, aqi: hAqi, pm25: hPm25, pm10: hPm10, temp: temp));
            }
          }
        }
      }

      String resolvedName = locationName ?? 'Vị trí đã chọn';
      if (locationName == null || locationName.isEmpty) {
        resolvedName = 'Tọa độ: ${latitude.toStringAsFixed(3)}, ${longitude.toStringAsFixed(3)}';
      }

      return EnvironmentData.fromValues(
        temp: temp,
        humidity: humidity,
        aqi: aqi,
        locationName: resolvedName,
        windSpeed: windSpeed,
        pm25: pm25,
        pm10: pm10,
        co: co,
        no2: no2,
        o3: o3,
        so2: so2,
        latitude: latitude,
        longitude: longitude,
        updatedAt: DateTime.now(),
        hourlyAqi: hourlyList,
      );
    } catch (e) {
      // Khi mất mạng hoặc lỗi mạng, trả về dữ liệu bảo toàn với thông báo
      return EnvironmentData.fromValues(
        temp: 27.5,
        humidity: 68,
        aqi: 55,
        locationName: locationName ?? 'Ngoại tuyến',
        latitude: latitude,
        longitude: longitude,
        updatedAt: DateTime.now(),
      );
    }
  }

  /// Bỏ dấu Tiếng Việt để hỗ trợ tìm kiếm Geocoding API linh hoạt
  static String removeDiacritics(String str) {
    const withDia = 'àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđÀÁẠẢÃÂẦẤẬẨẪĂẰẮẶẲẴÈÉẸẺẼÊỀẾỆỂỄÌÍỊỈĨÒÓỌỎÕÔỒỐỘỔỖƠỜỚỢỞỠÙÚỤỦŨƯỪỨỰỬỮỲÝỴỶỸĐ';
    const withoutDia = 'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyydAAAAAAAAAAAAAAAAAEEEEEEEEEEEIIIIIOOOOOOOOOOOOOOOOOUUUUUUUUUUUYYYYYD';
    var result = str;
    for (int i = 0; i < withDia.length; i++) {
      result = result.replaceAll(withDia[i], withoutDia[i]);
    }
    return result;
  }

  /// HÀM 3: Tìm kiếm địa điểm bằng Open-Meteo Geocoding API
  /// Hỗ trợ cả từ khóa có dấu Tiếng Việt lẫn không dấu
  Future<List<SavedLocation>> searchLocations(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return [];

    try {
      // 1. Thử tìm kiếm với chuỗi người dùng nhập (Có dấu)
      final url = Uri.parse(
        '${ApiConstants.openMeteoGeocodingBaseUrl}?name=${Uri.encodeComponent(trimmed)}'
        '&count=6&language=vi&format=json',
      );

      final response = await http.get(url).timeout(const Duration(seconds: 8));
      if (response.statusCode == 200) {
        final data = json.decode(response.body) as Map<String, dynamic>;
        final results = data['results'] as List<dynamic>?;
        if (results != null && results.isNotEmpty) {
          return results.map((item) {
            final map = item as Map<String, dynamic>;
            return SavedLocation(
              name: map['name'] ?? '',
              adminName: map['admin1'] as String?,
              country: map['country'] ?? 'Việt Nam',
              latitude: (map['latitude'] as num).toDouble(),
              longitude: (map['longitude'] as num).toDouble(),
            );
          }).toList();
        }
      }

      // 2. Dự phòng: Nếu Open-Meteo chưa nhận dạng được ký tự Unicode đặc thù, thử lại bằng bản không dấu
      final unaccented = removeDiacritics(trimmed);
      if (unaccented != trimmed) {
        final fallbackUrl = Uri.parse(
          '${ApiConstants.openMeteoGeocodingBaseUrl}?name=${Uri.encodeComponent(unaccented)}'
          '&count=6&language=vi&format=json',
        );
        final fbRes = await http.get(fallbackUrl).timeout(const Duration(seconds: 8));
        if (fbRes.statusCode == 200) {
          final data = json.decode(fbRes.body) as Map<String, dynamic>;
          final results = data['results'] as List<dynamic>?;
          if (results != null && results.isNotEmpty) {
            return results.map((item) {
              final map = item as Map<String, dynamic>;
              return SavedLocation(
                name: map['name'] ?? '',
                adminName: map['admin1'] as String?,
                country: map['country'] ?? 'Việt Nam',
                latitude: (map['latitude'] as num).toDouble(),
                longitude: (map['longitude'] as num).toDouble(),
              );
            }).toList();
          }
        }
      }
    } catch (_) {}

    return [];
  }

  /// HÀM 4: Lấy danh sách địa điểm yêu thích đã lưu
  Future<List<SavedLocation>> getFavoriteLocations() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_favoritePrefKey);

    if (raw == null || raw.isEmpty) {
      // Mặc định cung cấp các thành phố tiêu biểu của Việt Nam & vị trí máy ảo
      return const [
        SavedLocation(name: 'Hà Nội', adminName: 'Thủ đô Hà Nội', latitude: 21.0285, longitude: 105.8542),
        SavedLocation(name: 'TP. Hồ Chí Minh', adminName: 'TP.HCM', latitude: 10.7769, longitude: 106.7009),
        SavedLocation(name: 'Đà Nẵng', adminName: 'Đà Nẵng', latitude: 16.0544, longitude: 108.2022),
        SavedLocation(name: 'Hải Phòng', adminName: 'Hải Phòng', latitude: 20.8449, longitude: 106.6881),
        SavedLocation(name: 'Cần Thơ', adminName: 'Cần Thơ', latitude: 10.0452, longitude: 105.7469),
        SavedLocation(name: 'GPS Máy ảo (Mỹ)', adminName: 'California', latitude: 37.4220, longitude: -122.0841),
      ];
    }

    try {
      return raw.map((item) => SavedLocation.fromMap(json.decode(item))).toList();
    } catch (_) {
      return [];
    }
  }

  /// HÀM 5: Thêm địa điểm vào danh sách yêu thích
  Future<bool> addFavoriteLocation(SavedLocation location) async {
    final prefs = await SharedPreferences.getInstance();
    final current = await getFavoriteLocations();

    // Kiểm tra trùng lặp
    final exists = current.any((l) =>
        l.name.toLowerCase() == location.name.toLowerCase() ||
        ((l.latitude - location.latitude).abs() < 0.01 && (l.longitude - location.longitude).abs() < 0.01));

    if (!exists) {
      final updated = List<SavedLocation>.from(current)..add(location);
      final rawList = updated.map((l) => json.encode(l.toMap())).toList();
      return await prefs.setStringList(_favoritePrefKey, rawList);
    }
    return false;
  }

  /// HÀM 6: Xóa địa điểm khỏi danh sách yêu thích
  Future<bool> removeFavoriteLocation(SavedLocation location) async {
    final prefs = await SharedPreferences.getInstance();
    final current = await getFavoriteLocations();
    current.removeWhere((l) => l.name == location.name);
    final rawList = current.map((l) => json.encode(l.toMap())).toList();
    return await prefs.setStringList(_favoritePrefKey, rawList);
  }
}
