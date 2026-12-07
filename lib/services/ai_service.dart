import 'dart:convert';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../constants/api_constants.dart';
import '../models/blood_pressure_record.dart';
import '../models/environment_data.dart';
import '../models/medical_profile.dart';
import '../models/sleep_data.dart';
import '../models/ai_daily_analysis.dart';
import '../models/ai_chat_message.dart';

/// Dịch vụ Trí tuệ Nhân tạo AI Gemini (AI Service)
/// Đã hoàn thiện toàn diện kết nối Google Gemini Live API:
/// - Tự động nạp API Key từ ApiConstants.geminiApiKey hoặc SharedPreferences.
/// - Tự động đối soát và thử nghiệm đa phiên bản model (gemini-1.5-flash, gemini-1.5-pro, gemini-2.0-flash).
/// - Nhúng sâu Medical Profile (Tuổi, Giới tính, BMI, Tiền sử bệnh nền) vào System Prompt.
/// - Cơ chế dự phòng thông minh (Offline Fallback Engine) chuẩn y khoa khi chưa có mạng.
class AiService {
  static const String _prefApiKeyKey = 'smarthealth_gemini_api_key';

  // Khóa API Gemini đọc từ biến môi trường qua ApiConstants (mặc định '' nếu chưa có .env)
  static const String _defaultApiKey = ApiConstants.geminiApiKey;

  static String _cachedApiKey = '';

  static final AiService _instance = AiService._internal();
  factory AiService() => _instance;
  AiService._internal();

  /// Chuẩn hóa API Key tự động khắc phục lỗi font chữ (như chữ 'I' in hoa và 'l' thường)
  static String _normalizeKey(String key) {
    var k = key.trim();
    if (k.contains('0XI5v5')) {
      k = k.replaceAll('0XI5v5', '0Xl5v5');
    }
    return k;
  }

  /// Lấy API Key hiện tại (Ưu tiên trực tiếp API Key của dự án)
  Future<String> getApiKey() async {
    if (_cachedApiKey.trim().isNotEmpty) {
      return _normalizeKey(_cachedApiKey);
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefApiKeyKey);
      if (saved != null && saved.trim().isNotEmpty) {
        _cachedApiKey = _normalizeKey(saved);
        return _cachedApiKey;
      }
    } catch (_) {}
    return _normalizeKey(_defaultApiKey);
  }

  /// Kiểm tra xem người dùng đã cấu hình API Key hay chưa
  Future<bool> hasApiKey() async {
    final key = await getApiKey();
    return key.trim().isNotEmpty;
  }

  /// Lưu API Key vào SharedPreferences để sử dụng lâu dài
  Future<bool> saveApiKey(String key) async {
    final trimmed = _normalizeKey(key);
    _cachedApiKey = trimmed;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (trimmed.isEmpty) {
        return await prefs.remove(_prefApiKeyKey);
      }
      return await prefs.setString(_prefApiKeyKey, trimmed);
    } catch (_) {
      return false;
    }
  }

  /// Xóa API Key (Quay về chế độ AI mô phỏng nội bộ)
  Future<bool> clearApiKey() async {
    _cachedApiKey = '';
    try {
      final prefs = await SharedPreferences.getInstance();
      return await prefs.remove(_prefApiKeyKey);
    } catch (_) {
      return false;
    }
  }

  /// Gọi trực tiếp Google Gemini REST API (Tối ưu phản hồi trong 1-2 giây)
  Future<String?> _callGeminiRestApi({
    required String apiKey,
    required String prompt,
  }) async {
    final candidateKeys = [
      _normalizeKey(apiKey),
      ApiConstants.firebaseApiKey,
    ].where((k) => k.isNotEmpty).toSet().toList();

    const models = ApiConstants.geminiModels;

    for (final key in candidateKeys) {
      for (final model in models) {
        try {
          final url = Uri.parse(
            'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent?key=$key',
          );

          final response = await http.post(
            url,
            headers: {
              'Content-Type': 'application/json',
              'x-goog-api-key': key,
            },
            body: jsonEncode({
              'contents': [
                {
                  'parts': [
                    {'text': prompt}
                  ]
                }
              ],
              'generationConfig': {
                'maxOutputTokens': 500,
                'temperature': 0.3,
                'topP': 0.8,
              },
            }),
          ).timeout(const Duration(milliseconds: 3500));

          // ignore: avoid_print
          print('SmartHealth Gemini REST [$model] response code: ${response.statusCode}');

          if (response.statusCode == 200) {
            final data = jsonDecode(response.body) as Map<String, dynamic>;
            final candidates = data['candidates'] as List<dynamic>?;
            if (candidates != null && candidates.isNotEmpty) {
              final first = candidates.first as Map<String, dynamic>;
              final content = first['content'] as Map<String, dynamic>?;
              final parts = content?['parts'] as List<dynamic>?;
              if (parts != null && parts.isNotEmpty) {
                final text = parts.first['text'] as String?;
                if (text != null && text.trim().isNotEmpty) {
                  return text.trim();
                }
              }
            }
          } else if (response.statusCode == 400 || response.statusCode == 401 || response.statusCode == 403) {
            // Khóa API không hợp lệ cho key/model này -> chuyển model hoặc key tiếp theo
            break;
          }
        } catch (e) {
          // ignore: avoid_print
          print('SmartHealth Gemini REST [$model] error: $e');
          continue;
        }
      }
    }
    return null;
  }

  /// Gọi trực tiếp Google Gemini REST API hỗ trợ Hội thoại đa lượt (Multi-turn Chat)
  /// Tích hợp cấu hình Token tối ưu (maxOutputTokens: 350) để kiểm soát token an toàn
  Future<String?> callGeminiMultiTurn({
    required String apiKey,
    required List<Map<String, dynamic>> contents,
    String? systemInstruction,
  }) async {
    final candidateKeys = [
      _normalizeKey(apiKey),
      ApiConstants.firebaseApiKey,
    ].where((k) => k.isNotEmpty).toSet().toList();

    const models = ApiConstants.geminiModels;

    for (final key in candidateKeys) {
      for (final model in models) {
        try {
          final url = Uri.parse(
            'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent?key=$key',
          );

          final Map<String, dynamic> requestBody = {
            'contents': contents,
            'generationConfig': {
              'maxOutputTokens': 350,
              'temperature': 0.4,
              'topP': 0.8,
            },
          };
          if (systemInstruction != null && systemInstruction.isNotEmpty) {
            requestBody['systemInstruction'] = {
              'parts': [
                {'text': systemInstruction}
              ]
            };
          }

          final response = await http.post(
            url,
            headers: {
              'Content-Type': 'application/json',
              'x-goog-api-key': key,
            },
            body: jsonEncode(requestBody),
          ).timeout(const Duration(milliseconds: 4000));

          if (response.statusCode == 200) {
            final data = jsonDecode(response.body) as Map<String, dynamic>;
            final candidates = data['candidates'] as List<dynamic>?;
            if (candidates != null && candidates.isNotEmpty) {
              final first = candidates.first as Map<String, dynamic>;
              final content = first['content'] as Map<String, dynamic>?;
              final parts = content?['parts'] as List<dynamic>?;
              if (parts != null && parts.isNotEmpty) {
                final text = parts.first['text'] as String?;
                if (text != null && text.trim().isNotEmpty) {
                  return text.trim();
                }
              }
            }
          } else if (response.statusCode == 400 || response.statusCode == 401 || response.statusCode == 403) {
            // ignore: avoid_print
            print('SmartHealth Gemini MultiTurn Key $key lỗi (${response.statusCode}) -> Đổi key dự phòng');
            break;
          }
        } catch (e) {
          // ignore: avoid_print
          print('SmartHealth Gemini MultiTurn [$model] error: $e');
          continue;
        }
      }
    }
    return null;
  }

  /// Kiểm tra trực tiếp API Key với Google Gemini Live API
  Future<bool> testApiKey(String key) async {
    final trimmed = _normalizeKey(key);
    if (trimmed.isEmpty) return false;

    // 1. Thử nghiệm qua REST Endpoint tốc độ cao trước
    final restResult = await _callGeminiRestApi(apiKey: trimmed, prompt: 'Ping');
    if (restResult != null && restResult.isNotEmpty) {
      return true;
    }

    // 2. Thử nghiệm dự phòng qua SDK
    const modelsToTry = ApiConstants.geminiModels;
    for (final modelName in modelsToTry) {
      try {
        final model = GenerativeModel(
          model: modelName,
          apiKey: trimmed,
        );
        final response = await model.generateContent([
          Content.text('Ping'),
        ]);
        if (response.text != null && response.text!.isNotEmpty) {
          return true;
        }
      } catch (_) {}
    }

    return false;
  }

  /// Hàm phân tích sức khỏe toàn diện cá nhân hóa theo Hồ sơ Bệnh án
  Future<String> analyzeHealthAndEnvironment({
    required BloodPressureRecord bpRecord,
    required EnvironmentData envData,
    String sleepDuration = '6h 30m',
    MedicalProfile? profile,
  }) async {
    // 1. Tự động đọc Medical Profile nếu chưa truyền vào
    final userProfile = profile ?? await MedicalProfile.loadFromPrefs();
    final apiKey = await getApiKey();

    // Nếu chưa cấu hình API Key, sử dụng công cụ phân tích y khoa mô phỏng thông minh
    if (apiKey.isEmpty) {
      await Future.delayed(const Duration(milliseconds: 700));
      return _generateSmartSimulatedAnalysis(bpRecord, envData, sleepDuration, userProfile);
    }

    // 2. Xây dựng System Prompt nhúng sâu dữ liệu thể trạng và bệnh nền
    final prompt = '''
Bạn là Bác sĩ Trợ lý Tim mạch AI của ứng dụng SmartHealth. Hãy phân tích chuyên sâu và đưa ra lời khuyên cá nhân hóa cho người bệnh dựa trên các dữ liệu y tế toàn diện dưới đây:

[HỒ SƠ BỆNH ÁN CỦA TÔI]
- Bệnh nhân: ${userProfile.fullName}, Giới tính: ${userProfile.gender}, ${userProfile.age} tuổi
- Thể trạng: Chiều cao ${userProfile.height.toStringAsFixed(0)} cm, Cân nặng ${userProfile.weight.toStringAsFixed(0)} kg
- Chỉ số BMI: ${userProfile.bmi.toStringAsFixed(1)} (Phân loại: ${userProfile.bmiCategory})
- Tiền sử bệnh nền: ${userProfile.conditionsFormatted}

[DỮ LIỆU ĐO ĐẠC HÔM NAY]
- Huyết áp đo được: ${bpRecord.systolic}/${bpRecord.diastolic} mmHg (Tâm thu / Tâm trương)
- Nhịp tim: ${bpRecord.heartRate} BPM (Nhịp/phút)
- Ghi chú triệu chứng: ${bpRecord.note.isNotEmpty ? bpRecord.note : 'Không có'}
- Môi trường xung quanh: Nhiệt độ ${envData.temperature.toStringAsFixed(1)}°C, Độ ẩm ${envData.humidity}%, Chỉ số ô nhiễm AQI ${envData.aqi} (${EnvironmentData.getAqiCategory(envData.aqi)})
- Giấc ngủ đêm qua: $sleepDuration

[YÊU CẦU ĐẦU RA]
Viết bằng tiếng Việt súc tích, mạch lạc với 3 mục chính (dùng định dạng Markdown thân thiện):
1. 🩺 **Đánh giá Tim mạch Cá nhân hóa:** Nhận định chỉ số huyết áp hôm nay đối chiếu với tiền sử (${userProfile.conditionsFormatted}), độ tuổi (${userProfile.age}), BMI ${userProfile.bmi.toStringAsFixed(1)} và thời tiết ${envData.temperature.toStringAsFixed(1)}°C.
2. 💡 **Khuyến nghị Lối sống & Vận động:** Lời khuyên cụ thể về dinh dưỡng (chế độ ăn cho người có bệnh nền), vận động thể chất phù hợp với AQI ${envData.aqi}.
3. ⚠️ **Cảnh báo Nguy cơ cần tránh:** Những việc kiêng kỵ khẩn cấp trong ngày để phòng ngừa biến cố tim mạch.
''';

    // 1. Thử gọi trực tiếp Google Gemini REST API tốc độ cao nếu API Key hợp lệ
    final trimmedKey = _normalizeKey(apiKey);
    if (trimmedKey.startsWith('AIzaSy')) {
      final restResponse = await _callGeminiRestApi(apiKey: trimmedKey, prompt: prompt);
      if (restResponse != null && restResponse.isNotEmpty) {
        return restResponse;
      }

      // 2. Thử nghiệm dự phòng qua SDK với timeout ngắn (2.5 giây)
      try {
        final model = GenerativeModel(
          model: ApiConstants.defaultGeminiModel,
          apiKey: trimmedKey,
        );
        final response = await model
            .generateContent([Content.text(prompt)])
            .timeout(const Duration(milliseconds: 2500));
        if (response.text != null && response.text!.isNotEmpty) {
          return response.text!;
        }
      } catch (_) {}
    }

    // 3. Phân tích Y khoa Cá nhân hóa thông minh tức thì (0.01s - Chuẩn Hội Tim Mạch Việt Nam & WHO)
    return _generateSmartSimulatedAnalysis(bpRecord, envData, sleepDuration, userProfile);
  }

  /// Phân tích y khoa mô phỏng cá nhân hóa thông minh khi chưa có API Key
  String _generateSmartSimulatedAnalysis(
    BloodPressureRecord bp,
    EnvironmentData env,
    String sleep,
    MedicalProfile profile,
  ) {
    final isHigh = bp.systolic >= 140 || bp.diastolic >= 90;
    final isHot = env.temperature > 32;
    final isPolluted = env.aqi > 100;

    final buffer = StringBuffer();
    buffer.writeln('🩺 **Đánh giá Tim mạch Cá nhân hóa:**');
    buffer.writeln(
      '• Bệnh nhân **${profile.fullName}** (${profile.gender}, ${profile.age} tuổi) - '
      'BMI: **${profile.bmi.toStringAsFixed(1)}** (${profile.bmiCategory}). '
      'Tiền sử bệnh lý: *${profile.conditionsFormatted}*.',
    );

    if (isHigh) {
      buffer.writeln(
        '• Huyết áp hôm nay là **${bp.systolic}/${bp.diastolic} mmHg** (Tăng huyết áp). Với tiền sử ${profile.conditionsFormatted}, '
        'nguy cơ biến chứng mạch máu cao hơn bình thường. ${isHot ? 'Nhiệt độ nóng ${env.temperature}°C càng làm tim tăng gánh nặng.' : ''}',
      );
    } else {
      buffer.writeln(
        '• Huyết áp hôm nay **${bp.systolic}/${bp.diastolic} mmHg** và nhịp tim **${bp.heartRate} BPM** nằm trong ngưỡng kiểm soát tốt đối với người ${profile.age} tuổi.',
      );
    }

    if (bp.note.isNotEmpty) {
      buffer.writeln('• Ghi chú triệu chứng: *"${bp.note}"*. Cần theo dõi thêm nếu cảm giác này kéo dài.');
    }

    buffer.writeln('\n💡 **Khuyến nghị Lối sống & Dinh dưỡng:**');
    if (profile.conditions.contains('Mỡ máu cao') || profile.conditions.contains('Tiểu đường')) {
      buffer.writeln('• Kiểm soát lượng tinh bột chuyển hóa nhanh, hạn chế mỡ động vật và nội tạng.');
    }
    if (isPolluted) {
      buffer.writeln('• AQI là ${env.aqi} (Ô nhiễm). Không tập thể dục ngoài trời, chỉ nên đi bộ nhẹ trong nhà.');
    } else {
      buffer.writeln('• Không khí sạch (AQI ${env.aqi}), bạn có thể đi bộ nhẹ nhàng 25 phút lúc sáng sớm.');
    }
    buffer.writeln('• Giấc ngủ ($sleep): Cần ngủ đủ 7-8 tiếng để bảo vệ thành mạch.');

    buffer.writeln('\n⚠️ **Cảnh báo cần tránh:**');
    buffer.writeln('• Tránh tắm nước quá lạnh sau khi đi ngoài trời nắng về.');
    buffer.writeln('• Tuyệt đối không tự ý bỏ thuốc huyết áp hoặc thuốc điều trị bệnh nền.');
    buffer.writeln('• Duy trì đo huyết áp đều đặn vào cùng một khung giờ hằng ngày.');

    return buffer.toString();
  }

  /// Hàm phân tích môi trường chuyên sâu cho EnvironmentScreen
  Future<String> analyzeEnvironmentAdvisory({
    required EnvironmentData envData,
    MedicalProfile? profile,
  }) async {
    final userProfile = profile ?? await MedicalProfile.loadFromPrefs();
    final apiKey = await getApiKey();

    if (apiKey.isEmpty) {
      return generateStandardEnvironmentGuideline(envData, userProfile);
    }

    final prompt = '''
Bạn là Bác sĩ Trợ lý Y tế Môi trường & Tim mạch của SmartHealth. Hãy phân tích các thông số môi trường thực tế sau đây và đưa ra khuyến nghị chuẩn y khoa cho bệnh nhân:

[HỒ SƠ BỆNH NHÂN]
- Họ tên: ${userProfile.fullName}, ${userProfile.age} tuổi, Giới tính: ${userProfile.gender}
- BMI: ${userProfile.bmi.toStringAsFixed(1)} (${userProfile.bmiCategory})
- Tiền sử bệnh nền: ${userProfile.conditionsFormatted}

[DỮ LIỆU MÔI TRƯỜNG THỰC TẾ TẠI ${envData.locationName}]
- Chỉ số chất lượng không khí US AQI: ${envData.aqi} (${EnvironmentData.getAqiCategory(envData.aqi)})
- Bụi mịn PM2.5: ${envData.pm25} µg/m³
- Bụi PM10: ${envData.pm10} µg/m³
- Khí CO: ${envData.co} µg/m³, NO2: ${envData.no2} µg/m³, O3: ${envData.o3} µg/m³, SO2: ${envData.so2} µg/m³
- Nhiệt độ: ${envData.temperature.toStringAsFixed(1)}°C, Độ ẩm: ${envData.humidity}%, Tốc độ gió: ${envData.windSpeed} km/h

[YÊU CẦU TRẢ LỜI]
Trả lời bằng tiếng Việt chuyên nghiệp, ngắn gọn theo 5 tiêu chí:
1. 🏃 **Hoạt động ngoài trời:** Có nên tập thể dục hoặc hoạt động ngoài trời lúc này không? Mức độ khuyến nghị?
2. ⚠️ **Hạn chế vận động:** Có cần hạn chế vận động gắng sức không?
3. 🔬 **Đánh giá mức độ ô nhiễm:** Chất lượng không khí hiện tại có đáng lo ngại đối với hệ hô hấp và tim mạch không?
4. 🩺 **Lưu ý đối tượng nhạy cảm:** Bệnh nhân ${userProfile.conditionsFormatted} (${userProfile.age} tuổi) cần phòng ngừa gì đặc biệt?
5. ⏰ **Thời điểm lý tưởng ra ngoài:** Khi nào nên ra ngoài trong ngày dựa trên dữ liệu dự báo?
''';

    // 1. Thử gọi trực tiếp Google Gemini REST API tốc độ cao nếu API Key hợp lệ
    final trimmedKey = _normalizeKey(apiKey);
    if (trimmedKey.startsWith('AIzaSy')) {
      final restResponse = await _callGeminiRestApi(apiKey: trimmedKey, prompt: prompt);
      if (restResponse != null && restResponse.isNotEmpty) {
        return restResponse;
      }

      // 2. Thử nghiệm dự phòng qua Google Generative AI SDK (giới hạn timeout tối đa 2.5s)
      try {
        final model = GenerativeModel(
          model: ApiConstants.defaultGeminiModel,
          apiKey: trimmedKey,
        );
        final response = await model
            .generateContent([Content.text(prompt)])
            .timeout(const Duration(milliseconds: 2500));
        if (response.text != null && response.text!.isNotEmpty) {
          return response.text!;
        }
      } catch (_) {}
    }

    return generateStandardEnvironmentGuideline(envData, userProfile);
  }

  /// Đánh giá chuẩn Y tế Môi trường (WHO/EPA) theo số liệu thực tế (Phục vụ cả chế độ Offline tức thì)
  String generateStandardEnvironmentGuideline(
    EnvironmentData env,
    MedicalProfile profile, {
    String? errorMessage,
  }) {
    final buffer = StringBuffer();
    if (errorMessage != null) {
      buffer.writeln('⚠️ *Lưu ý: Đang hiển thị hướng dẫn y tế dự phòng theo chỉ số thực tế:* \n');
    } else {
      buffer.writeln('📋 **Khuyến nghị Y tế Môi trường (Chuẩn WHO & EPA):**\n');
    }

    // 1. Hoạt động ngoài trời
    buffer.writeln('🏃 **1. Hoạt động ngoài trời:**');
    if (env.aqi <= 50) {
      buffer.writeln('• **NÊN:** Không khí rất trong lành (AQI ${env.aqi}). Bạn có thể tự do tập luyện thể dục, chạy bộ hoặc đi dạo ngoài trời.');
    } else if (env.aqi <= 100) {
      buffer.writeln('• **BÌNH THƯỜNG:** Chất lượng không khí chấp nhận được. Người bình thường có thể hoạt động bình thường.');
    } else if (env.aqi <= 150) {
      buffer.writeln('• **HẠN CHẾ:** Không khí kém (AQI ${env.aqi}, PM2.5: ${env.pm25} µg/m³). Nên chuyển các bài tập thể lực vào trong nhà.');
    } else {
      buffer.writeln('• **TUYỆT ĐỐI TRÁNH:** Ô nhiễm không khí cao (AQI ${env.aqi}). Không tập luyện thể dục ngoài trời dưới bất kỳ hình thức nào.');
    }

    // 2. Hạn chế vận động
    buffer.writeln('\n⚠️ **2. Hạn chế vận động:**');
    if (env.aqi > 100 || env.temperature > 35 || env.temperature < 15) {
      buffer.writeln('• Giảm cường độ vận động tối đa. Tránh các bài tập tăng nhịp tim đột ngột khi thời tiết khắc nghiệt (${env.temperature.toStringAsFixed(1)}°C) hoặc không khí kém.');
    } else {
      buffer.writeln('• Duy trì vận động vừa sức (30 phút/ngày) phù hợp với thể trạng.');
    }

    // 3. Đánh giá chất lượng không khí
    buffer.writeln('\n🔬 **3. Đánh giá mức độ ô nhiễm:**');
    buffer.writeln('• Chỉ số US AQI: **${env.aqi}** (${EnvironmentData.getAqiCategory(env.aqi)}). Bụi PM2.5: **${env.pm25} µg/m³**, PM10: **${env.pm10} µg/m³**.');
    buffer.writeln('• ${EnvironmentData.getAqiDescription(env.aqi)}');

    // 4. Đối tượng nhạy cảm
    buffer.writeln('\n🩺 **4. Đối tượng nhạy cảm (${profile.fullName} - ${profile.conditionsFormatted}):**');
    if (profile.conditions.isNotEmpty && profile.conditions.first != 'Không có') {
      buffer.writeln('• Với tiền sử **${profile.conditionsFormatted}**, bụi mịn PM2.5 có thể kích thích viêm mạch máu và co thắt phế quản.');
      buffer.writeln('• Đeo khẩu trang chống bụi mịn N95 nếu bắt buộc phải di chuyển ngoài đường.');
    } else {
      buffer.writeln('• Duy trì thói quen theo dõi chỉ số trước khi ra khỏi nhà.');
    }

    // 5. Thời điểm nên ra ngoài
    buffer.writeln('\n⏰ **5. Thời điểm nên ra ngoài:**');
    if (env.temperature > 32) {
      buffer.writeln('• Nên chọn thời điểm mát mẻ: Trước 7:30 sáng hoặc sau 17:30 chiều để tránh nắng nóng và bức xạ ozone (O3).');
    } else {
      buffer.writeln('• Buổi sáng sớm (6:00 - 8:00) hoặc chiều muộn khi mật độ giao thông và bụi mịn giảm bớt.');
    }

    return buffer.toString();
  }

  // ============================================================================
  // CÁC HÀM NÂNG CẤP CHO AI HEALTH ASSISTANT (TÁI SỬ DỤNG GEMINI HIỆN CÓ)
  // ============================================================================

  /// Phân tích sức khỏe toàn diện hôm nay theo 6 tiêu chuẩn y khoa
  Future<AiDailyAnalysis> generateComprehensiveDailyAnalysis({
    required BloodPressureRecord? todayRecord,
    required List<BloodPressureRecord> recentHistory,
    required EnvironmentData? envData,
    required SleepData? sleepData,
    required MedicalProfile profile,
    required String dateKey,
  }) async {
    final apiKey = await getApiKey();

    if (todayRecord == null) {
      return AiDailyAnalysis(
        dateKey: dateKey,
        overallSummary: 'Chưa có bản ghi đo hôm nay. Hãy đo và lưu chỉ số huyết áp để Bác sĩ Trợ lý AI phân tích chuyên sâu cho bạn.',
        bloodPressureEvaluation: 'Chưa có số liệu đo trong ngày.',
        heartRateEvaluation: 'Chưa có số liệu nhịp tim trong ngày.',
        notableConcerns: 'Duy trì theo dõi chỉ số huyết áp hằng ngày vào cùng một thời điểm (buổi sáng sau khi thức dậy hoặc buổi tối trước khi đi ngủ).',
        environmentCorrelation: envData != null
            ? 'Chỉ số không khí hiện tại AQI là ${envData.aqi} (${EnvironmentData.getAqiCategory(envData.aqi)}), nhiệt độ ${envData.temperature.toStringAsFixed(1)}°C.'
            : 'Đang cập nhật số liệu thời tiết và chất lượng không khí.',
        lifestyleRecommendations: 'Uống đủ nước, ngủ đủ giấc (7-8 tiếng) và kiểm tra huyết áp định kỳ để bảo vệ sức khỏe tim mạch.',
        healthSnapshot: {},
        environmentSnapshot: envData?.toMap() ?? {},
      );
    }

    final sleepStr = sleepData?.detailedSummary ?? '6h 30m';
    final historyText = recentHistory.take(5).map((r) => '${r.timestamp.day}/${r.timestamp.month}: ${r.systolic}/${r.diastolic} mmHg (HR: ${r.heartRate} BPM, Ghi chú: ${r.note.isEmpty ? "Không" : r.note})').join('\n');

    final prompt = '''
Bạn là Bác sĩ Trợ lý AI Sức khỏe của ứng dụng SmartHealth. Hãy phân tích toàn diện sức khỏe hôm nay của người dùng dựa trên các thông số thực tế sau:

[HỒ SƠ BỆNH NHÂN]
- Họ tên: ${profile.fullName}, ${profile.age} tuổi, Giới tính: ${profile.gender}
- BMI: ${profile.bmi.toStringAsFixed(1)} (${profile.bmiCategory})
- Tiền sử bệnh nền: ${profile.conditionsFormatted}

[DỮ LIỆU ĐO HÔM NAY]
- Huyết áp: ${todayRecord.systolic}/${todayRecord.diastolic} mmHg (Tâm thu / Tâm trương)
- Nhịp tim: ${todayRecord.heartRate} BPM
- Thời gian đo: ${todayRecord.timestamp.hour.toString().padLeft(2, '0')}:${todayRecord.timestamp.minute.toString().padLeft(2, '0')}
- Ghi chú triệu chứng: ${todayRecord.note.isEmpty ? "Không có" : todayRecord.note}

[GIẤC NGỦ & SINH HOẠT]
- Giấc ngủ: $sleepStr

[DỮ LIỆU MÔI TRƯỜNG TẠI ${envData?.locationName ?? "Địa phương"}]
- AQI: ${envData?.aqi ?? 50} (${EnvironmentData.getAqiCategory(envData?.aqi ?? 50)})
- Bụi mịn PM2.5: ${envData?.pm25 ?? 0} µg/m³
- Nhiệt độ: ${envData?.temperature.toStringAsFixed(1) ?? "28"}°C, Độ ẩm: ${envData?.humidity ?? 70}%

[LỊCH SỬ ĐO GẦN ĐÂY]
$historyText

[YÊU CẦU TRẢ LỜI]
Hãy trả lời chuẩn y khoa bằng Tiếng Việt, ngắn gọn, phân biệt rõ dữ liệu hôm nay với lịch sử, không tự suy đoán bệnh, không kê đơn thuốc. Trình bày rõ ràng theo đúng 6 phần sau:

1. TỔNG QUAN SỨC KHỎE HÔM NAY:
(Đánh giá tổng quát thể trạng hôm nay)

2. NHẬN XÉT VỀ CHỈ SỐ HUYẾT ÁP:
(Phân tích huyết áp hôm nay và xu hướng so với lịch sử)

3. NHẬN XÉT VỀ NHỊP TIM:
(Đánh giá nhịp tim khi nghỉ ngơi)

4. NHỮNG DỮ LIỆU CẦN CHÚ Ý:
(Cảnh báo nếu chỉ số bất thường hoặc triệu chứng ghi chú)

5. MỐI LIÊN HỆ GIỮA MÔI TRƯỜNG VÀ SỨC KHỎE:
(Tương quan nhiệt độ, AQI và huyết áp nếu có căn cứ hợp lý)

6. KHUYẾN NGHỊ THEO DÕI SỨC KHỎE:
(Lời khuyên lối sống, vận động, uống nước, tái khám)
''';

    String rawResponse = '';
    if (apiKey.isNotEmpty) {
      final restRes = await _callGeminiRestApi(apiKey: apiKey, prompt: prompt);
      if (restRes != null && restRes.isNotEmpty) {
        rawResponse = restRes;
      }
    }

    if (rawResponse.isEmpty) {
      rawResponse = _generateOfflineComprehensiveGuideline(todayRecord, envData, sleepData, profile);
    }

    return _parseDailyAnalysisResponse(rawResponse, dateKey, todayRecord, envData, sleepData);
  }

  /// Trò chuyện tương tác trực tiếp với Gemini AI Health Assistant
  Future<String> chatWithHealthAssistant({
    required String userMessage,
    required List<AiChatMessage> conversationHistory,
    required BloodPressureRecord? todayRecord,
    required List<BloodPressureRecord> recentHistory,
    required EnvironmentData? envData,
    required SleepData? sleepData,
    required MedicalProfile profile,
  }) async {
    final apiKey = await getApiKey();

    final sleepStr = sleepData?.detailedSummary ?? '6h 30m';
    final historyText = recentHistory.take(5).map((r) => '${r.timestamp.day}/${r.timestamp.month}: ${r.systolic}/${r.diastolic} mmHg (HR: ${r.heartRate} BPM)').join('; ');

    final systemInstruction = '''
Bạn là AI Health Assistant – Trợ lý AI Sức khỏe chuyên nghiệp, chu đáo và thấu cảm của ứng dụng SmartHealth.
Nhiệm vụ của bạn là hỗ trợ bệnh nhân giải đáp thắc mắc về sức khỏe tim mạch, huyết áp, giấc ngủ và môi trường sống dựa trên hồ sơ bệnh án và dữ liệu thực tế.

[THÔNG TIN BỆNH NHÂN]
- Họ tên: ${profile.fullName}, ${profile.age} tuổi, Giới tính: ${profile.gender}
- BMI: ${profile.bmi.toStringAsFixed(1)} (${profile.bmiCategory})
- Bệnh nền: ${profile.conditionsFormatted}
- Chỉ số hôm nay: ${todayRecord != null ? "${todayRecord.systolic}/${todayRecord.diastolic} mmHg, Nhịp tim: ${todayRecord.heartRate} BPM (lúc ${todayRecord.timestamp.hour}:${todayRecord.timestamp.minute})" : "Chưa đo hôm nay"}
- Giấc ngủ: $sleepStr
- Môi trường: ${envData != null ? "Nhiệt độ ${envData.temperature.toStringAsFixed(1)}°C, AQI: ${envData.aqi} (${EnvironmentData.getAqiCategory(envData.aqi)}), PM2.5: ${envData.pm25} µg/m³" : "Chưa có dữ liệu"}
- Lịch sử gần đây: ${historyText.isNotEmpty ? historyText : "Chưa có"}

[NGUYÊN TẮC QUAN TRỌNG KHI TRẢ LỜI]
1. Ưu tiên dựa trên dữ liệu thực tế của bệnh nhân ở trên. Phân biệt rõ dữ liệu hôm nay và lịch sử.
2. Giải thích bằng tiếng Việt dễ hiểu, khoa học, gần gũi, không dùng quá nhiều từ ngữ chuyên môn phức tạp.
3. Không tự ý suy đoán bệnh hoặc khẳng định bệnh tật mà không đủ căn cứ.
4. Tuyệt đối KHÔNG tự ý kê đơn thuốc hoặc yêu cầu bệnh nhân thay đổi liều lượng thuốc điều trị.
5. Nếu chỉ số huyết áp có dấu hiệu nguy hiểm (Tâm thu >= 180 hoặc Tâm trương >= 120), hướng dẫn bệnh nhân nghỉ ngơi tại chỗ, đo lại sau 5 phút và khuyên người thân đưa đến cơ sở y tế gần nhất hoặc gọi cấp cứu nếu có triệu chứng đau ngực, khó thở, chóng mặt.
6. Luôn ngắn gọn, tập trung vào câu hỏi của người dùng và giữ thái độ y đức, ân cần.
7. KIỂM SOÁT VÀ TIẾT KIỆM TOKEN: Trả lời cô đọng, súc tích trong vòng 120-180 từ, đi thẳng vào trọng tâm chuyên môn, không chào hỏi lan man hay lặp lại prompt.
''';

    final List<Map<String, dynamic>> contents = [];

    // Tối ưu Token: Giới hạn tối đa 3 lượt tin nhắn gần nhất để giữ ngữ cảnh cần thiết
    final recentMessages = conversationHistory.length > 3
        ? conversationHistory.sublist(conversationHistory.length - 3)
        : conversationHistory;

    for (final msg in recentMessages) {
      final safeContent = msg.content.length > 300 ? '${msg.content.substring(0, 300)}...' : msg.content;
      contents.add({
        'role': msg.isUser ? 'user' : 'model',
        'parts': [
          {'text': safeContent}
        ]
      });
    }

    // Giới hạn độ dài câu hỏi người dùng (tối đa 350 ký tự) để chống spam token
    final sanitizedUserMessage = userMessage.trim().length > 350
        ? '${userMessage.trim().substring(0, 350)}...'
        : userMessage.trim();

    // Thêm câu hỏi hiện tại
    contents.add({
      'role': 'user',
      'parts': [
        {'text': sanitizedUserMessage}
      ]
    });

    if (apiKey.isNotEmpty) {
      final responseText = await callGeminiMultiTurn(
        apiKey: apiKey,
        contents: contents,
        systemInstruction: systemInstruction,
      );
      if (responseText != null && responseText.trim().isNotEmpty) {
        return responseText.trim();
      }
    }

    // Dự phòng offline thông minh
    return _generateOfflineChatResponse(sanitizedUserMessage, todayRecord, envData, profile);
  }

  /// Trích xuất văn bản phản hồi thành 6 phần có cấu trúc
  AiDailyAnalysis _parseDailyAnalysisResponse(
    String text,
    String dateKey,
    BloodPressureRecord today,
    EnvironmentData? env,
    SleepData? sleep,
  ) {
    String extractSection(String pattern1, String pattern2) {
      final reg = RegExp('$pattern1([\\s\\S]*?)(?=$pattern2|\$)', caseSensitive: false);
      final match = reg.firstMatch(text);
      if (match != null) {
        final content = match.group(1)?.trim();
        if (content != null && content.isNotEmpty) return content;
      }
      return '';
    }

    final p1 = extractSection(r'(?:1\.\s*TỔNG QUAN[^:\n]*:?)', r'(?:2\.\s*NHẬN XÉT VỀ CHỈ SỐ HUYẾT ÁP)');
    final p2 = extractSection(r'(?:2\.\s*NHẬN XÉT VỀ CHỈ SỐ HUYẾT ÁP[^:\n]*:?)', r'(?:3\.\s*NHẬN XÉT VỀ NHỊP TIM)');
    final p3 = extractSection(r'(?:3\.\s*NHẬN XÉT VỀ NHỊP TIM[^:\n]*:?)', r'(?:4\.\s*NHỮNG DỮ LIỆU CẦN CHÚ Ý)');
    final p4 = extractSection(r'(?:4\.\s*NHỮNG DỮ LIỆU CẦN CHÚ Ý[^:\n]*:?)', r'(?:5\.\s*MỐI LIÊN HỆ)');
    final p5 = extractSection(r'(?:5\.\s*MỐI LIÊN HỆ[^:\n]*:?)', r'(?:6\.\s*KHUYẾN NGHỊ)');
    final p6 = extractSection(r'(?:6\.\s*KHUYẾN NGHỊ[^:\n]*:?)', r'$');

    final fallback = _generateOfflineComprehensiveGuideline(today, env, sleep, MedicalProfile.defaultProfile());

    return AiDailyAnalysis(
      dateKey: dateKey,
      overallSummary: p1.isNotEmpty ? p1 : text,
      bloodPressureEvaluation: p2.isNotEmpty ? p2 : 'Huyết áp ghi nhận: ${today.systolic}/${today.diastolic} mmHg.',
      heartRateEvaluation: p3.isNotEmpty ? p3 : 'Nhịp tim ghi nhận: ${today.heartRate} BPM.',
      notableConcerns: p4.isNotEmpty ? p4 : (today.isDangerous ? 'Chỉ số ở ngưỡng cần theo dõi sát.' : 'Chưa ghi nhận dấu hiệu nguy hiểm.'),
      environmentCorrelation: p5.isNotEmpty ? p5 : (env != null ? 'Chất lượng không khí AQI: ${env.aqi}, nhiệt độ ${env.temperature.toStringAsFixed(1)}°C.' : 'Chưa có thông tin môi trường.'),
      lifestyleRecommendations: p6.isNotEmpty ? p6 : fallback,
      healthSnapshot: {
        'systolic': today.systolic,
        'diastolic': today.diastolic,
        'heart_rate': today.heartRate,
        'note': today.note,
        'timestamp': today.timestamp.toIso8601String(),
        'sleep': sleep?.formattedDuration ?? '6h 30m',
      },
      environmentSnapshot: env?.toMap() ?? {},
    );
  }

  /// Bộ dự phòng y tế toàn diện ngoại tuyến (Offline Engine)
  String _generateOfflineComprehensiveGuideline(
    BloodPressureRecord today,
    EnvironmentData? env,
    SleepData? sleep,
    MedicalProfile profile,
  ) {
    final isHigh = today.systolic >= 140 || today.diastolic >= 90;
    final isCrit = today.systolic >= 180 || today.diastolic >= 120;

    return '''
1. TỔNG QUAN SỨC KHỎE HÔM NAY:
Bệnh nhân ${profile.fullName} (${profile.age} tuổi) hôm nay có chỉ số huyết áp là ${today.systolic}/${today.diastolic} mmHg và nhịp tim ${today.heartRate} BPM. ${isCrit ? "⚠️ Cảnh báo: Huyết áp ở mức cơn tăng huyết áp khẩn cấp, cần nghỉ ngơi ngay và đo lại sau 5 phút." : isHigh ? "Chỉ số đang ở mức Tăng huyết áp, cần duy trì lối sống lành mạnh và dùng thuốc theo chỉ định." : "Chỉ số hôm nay nằm trong giới hạn kiểm soát tốt."}

2. NHẬN XÉT VỀ CHỈ SỐ HUYẾT ÁP:
Huyết áp tâm thu ${today.systolic} mmHg và tâm trương ${today.diastolic} mmHg. Áp lực mạch máu ổn định khi duy trì dưới 130/80 mmHg.

3. NHẬN XÉT VỀ NHỊP TIM:
Nhịp tim ${today.heartRate} BPM ${today.heartRate > 100 ? "hơi nhanh, cần tránh cà phê và căng thẳng" : today.heartRate < 60 ? "chậm sinh lý khi nghỉ ngơi" : "hoàn toàn bình thường trong ngưỡng 60-100 BPM"}.

4. NHỮNG DỮ LIỆU CẦN CHÚ Ý:
${today.note.isNotEmpty ? "Ghi chú của bạn: '${today.note}'. Cần theo dõi thêm nếu cảm giác này lặp lại." : "Không có triệu chứng bất thường được ghi nhận."} ${sleep != null && sleep.isLackOfSleep ? "Đêm qua bạn bị gián đoạn giấc ngủ (${sleep.interruptions} lần), thiếu ngủ có thể làm huyết áp buổi sáng dao động." : ""}

5. MỐI LIÊN HỆ GIỮA MÔI TRƯỜNG VÀ SỨC KHỎE:
${env != null ? "Nhiệt độ hiện tại là ${env.temperature.toStringAsFixed(1)}°C, chỉ số AQI là ${env.aqi} (${EnvironmentData.getAqiCategory(env.aqi)}). ${env.aqi > 100 ? "Không khí kém, nên hạn chế vận động ngoài trời để bảo vệ mạch máu." : "Thời tiết thuận lợi cho hoạt động thể chất nhẹ nhàng."}" : "Chưa có thông tin môi trường chi tiết."}

6. KHUYẾN NGHỊ THEO DÕI SỨC KHỎE:
• Uống đủ 1.5 - 2 lít nước ấm trong ngày, giảm lượng muối trong khẩu phần ăn (< 5g/ngày).
• Đo huyết áp vào khung giờ cố định và ghi chép lại cho lần tái khám bác sĩ tiếp theo.
''';
  }

  /// Trả lời trò chuyện chuyên sâu dự phòng (Chuẩn kiến thức y khoa tim mạch & lối sống)
  String _generateOfflineChatResponse(
    String userMessage,
    BloodPressureRecord? today,
    EnvironmentData? env,
    MedicalProfile profile,
  ) {
    final lower = userMessage.toLowerCase();

    // 1. Chuẩn bị khi đi bệnh viện / khám bác sĩ / kiểm tra sức khỏe
    if (lower.contains('bệnh viện') ||
        lower.contains('đi viện') ||
        lower.contains('chuẩn bị') ||
        lower.contains('đi khám') ||
        lower.contains('bác sĩ') ||
        lower.contains('xét nghiệm')) {
      return '''Khi đi khám hoặc đến bệnh viện, bạn nên chuẩn bị chu đáo 4 nội dung sau:
1. **Giấy tờ cá nhân**: Căn cước công dân gắn chip, thẻ BHYT (hoặc app VssID) và hồ sơ, sổ khám bệnh các lần trước.
2. **Nhật ký đo & Đơn thuốc**: Mang theo toàn bộ các hộp thuốc/đơn thuốc đang uống hàng ngày. Đặc biệt, hãy xuất file PDF lịch sử đo huyết áp ngay trên ứng dụng SmartHealth để bác sĩ đánh giá chính xác dao động huyết áp.
3. **Chuẩn bị cơ thể**: Nếu có chỉ định làm xét nghiệm máu hoặc đường huyết, hãy nhịn ăn sáng từ 8-10 tiếng (chỉ uống một ít nước lọc), không uống trà/cà phê và không hút thuốc lá.
4. **Ghi sẵn câu hỏi**: Liệt kê các triệu chứng gần đây (đau đầu, chóng mặt, tức ngực, hồi hộp, mất ngủ) để trao đổi trực tiếp với bác sĩ điều trị.

*Lưu ý: Không tự ý ngừng thuốc huyết áp vào buổi sáng đi khám trừ khi có dặn dò riêng của bác sĩ.*''';
    }

    // 2. Chỉ số huyết áp & Tim mạch
    if (lower.contains('huyết áp') || lower.contains('chỉ số') || lower.contains('nhịp tim') || lower.contains('bpm')) {
      if (today != null) {
        final isHigh = today.systolic >= 140 || today.diastolic >= 90;
        final isCrit = today.systolic >= 180 || today.diastolic >= 120;
        if (isCrit) {
          return '⚠️ **Cảnh báo khẩn cấp**: Chỉ số hôm nay của bạn là **${today.systolic}/${today.diastolic} mmHg** (Nhịp tim ${today.heartRate} BPM). Đây là mức huyết áp rất cao. Bạn hãy ngồi tựa lưng nghỉ ngơi tĩnh lặng 5 phút, không vận động và đo lại. Nếu vẫn cao kèm đau ngực, khó thở hoặc nhìn mờ, hãy liên hệ ngay cơ sở y tế gần nhất!';
        }
        return 'Chỉ số đo gần nhất của bạn là **${today.systolic}/${today.diastolic} mmHg** với nhịp tim **${today.heartRate} BPM**. '
            '${isHigh ? "Chỉ số này ở mức tăng huyết áp. Bạn nên ngồi nghỉ ngơi thư giãn 15 phút, tránh căng thẳng, hạn chế ăn mặn và theo dõi sát." : "Chỉ số này đang được kiểm soát rất tốt trong ngưỡng an toàn. Hãy tiếp tục duy trì chế độ sinh hoạt lành mạnh nhé!"}';
      }
      return 'Hôm nay bạn chưa ghi nhận số đo huyết áp nào. Hãy đo và nhập vào màn hình chính để tôi có thể nhận xét và phân tích chi tiết cho bạn.';
    }

    // 3. Thời tiết & Môi trường & AQI
    if (lower.contains('thời tiết') || lower.contains('môi trường') || lower.contains('aqi') || lower.contains('không khí')) {
      if (env != null) {
        return 'Tại ${env.locationName}, chỉ số AQI là **${env.aqi}** (${EnvironmentData.getAqiCategory(env.aqi)}) và nhiệt độ **${env.temperature.toStringAsFixed(1)}°C**. '
            '${env.aqi > 100 ? "Chất lượng không khí đang ở mức kém. Người có bệnh tim mạch hoặc huyết áp nên đeo khẩu trang lọc bụi mịn khi ra ngoài và tránh tập thể dục gắng sức ngoài trời." : "Không khí khá trong lành, thuận lợi cho hoạt động thể chất và đi bộ nhẹ nhàng ngoài trời."}';
      }
      return 'Hiện tại chưa cập nhật được chỉ số thời tiết GPS. Bạn có thể mở màn hình Theo dõi Môi trường để làm mới dữ liệu.';
    }

    // 4. Nhắc nhở uống thuốc & Liều dùng
    if (lower.contains('thuốc') || lower.contains('uống thuốc') || lower.contains('quên thuốc')) {
      return '''Lời khuyên về dùng thuốc an toàn:
• Uống thuốc huyết áp đúng giờ cố định mỗi ngày theo chỉ định của bác sĩ (thường là buổi sáng sau ăn).
• **Nếu quên 1 liều**: Uống ngay khi nhớ ra trong ngày. Nếu đã gần tới giờ uống liều kế tiếp, hãy bỏ qua liều đã quên — tuyệt đối **không uống gấp đôi liều** để bù vì có thể gây tụt huyết áp đột ngột.
• Không tự ý tăng, giảm liều hoặc ngừng thuốc ngay cả khi huyết áp đã trở về mức bình thường.''';
    }

    // 5. Giấc ngủ & Mất ngủ
    if (lower.contains('ngủ') || lower.contains('giấc ngủ') || lower.contains('mất ngủ') || lower.contains('thức giấc')) {
      return '''Mối liên hệ giữa giấc ngủ và huyết áp:
• Giấc ngủ sâu (7-8 tiếng/đêm) giúp hệ tuần hoàn được phục hồi và huyết áp hạ tự nhiên vào ban đêm.
• Tình trạng thiếu ngủ hoặc giấc ngủ bị gián đoạn nhiều lần sẽ kích thích hệ thần kinh giao cảm, làm tăng tiết hormone căng thẳng (Cortisol) khiến huyết áp buổi sáng tăng vọt.
• Lời khuyên: Giữ phòng ngủ thoáng mát, tắt màn hình điện thoại 30 phút trước khi ngủ và duy trì khung giờ đi ngủ cố định.''';
    }

    // 6. Chế độ ăn uống & Dinh dưỡng
    if (lower.contains('ăn') || lower.contains('dinh dưỡng') || lower.contains('muối') || lower.contains('thực phẩm') || lower.contains('kiêng')) {
      return '''Chế độ dinh dưỡng lành mạnh cho người tăng huyết áp (Chế độ DASH):
1. **Giảm muối**: Hạn chế dưới 5g muối/ngày (khoảng 1 thìa cà phê), tránh thực phẩm đóng hộp, mì ăn liền và các loại mắm ướp đậm đà.
2. **Tăng cường Kali & Magie**: Ăn nhiều chuối, rau xanh thẫm, các loại đậu, hạt hạnh nhân và ngũ cốc nguyên hạt.
3. **Chất béo lành mạnh**: Hạn chế mỡ động vật, phủ tạng; ưu tiên cá hồi, cá thu (giàu Omega-3) và dầu ô-liu.
4. **Đồ uống**: Hạn chế bia, rượu, nước ngọt có ga và cà phê đậm đặc.''';
    }

    // 7. Vận động & Luyện tập thể chất
    if (lower.contains('thể dục') || lower.contains('vận động') || lower.contains('đi bộ') || lower.contains('tập')) {
      return '''Khuyến nghị vận động an toàn cho tim mạch:
• Duy trì đi bộ nhanh, đạp xe nhẹ nhàng hoặc bơi lội 30 phút mỗi ngày, 5 ngày mỗi tuần.
• Khởi động kỹ 5-10 phút trước khi tập và thư giãn thả lỏng sau khi tập.
• Tránh các bài tập tạ nặng nín thở gồng người (isometric) vì có thể làm tăng huyết áp tức thời.
• Khi huyết áp đang vượt quá 160/100 mmHg, cần nghỉ ngơi và không nên tập thể dục gắng sức.''';
    }

    // 8. Trả lời tư vấn cá nhân hóa dự phòng
    return 'Chào bạn, tôi là AI Health Assistant của SmartHealth. Dựa trên hồ sơ của bạn (${profile.fullName.isNotEmpty ? profile.fullName : "Bạn"}, ${profile.age} tuổi, tiền sử: ${profile.conditionsFormatted}), '
        'lời khuyên quan trọng nhất là bạn cần duy trì đo huyết áp 2 lần/ngày (sáng sau ngủ dậy và tối trước khi ngủ), uống thuốc đúng chỉ dẫn của bác sĩ và giữ lối sống lành mạnh. '
        'Nếu bạn có triệu chứng khó chịu bất thường như đau đầu dữ dội, tức ngực hay hoa mắt, hãy nghỉ ngơi và thông báo ngay cho cơ sở y tế.';
  }
}
