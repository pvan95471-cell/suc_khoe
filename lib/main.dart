import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'screens/dashboard_screen.dart';
import 'services/firebase_service.dart';
import 'services/notification_service.dart';

void main() async {
  // 1. Đảm bảo Flutter Binding được khởi tạo trước khi gọi các plugin hệ thống
  WidgetsFlutterBinding.ensureInitialized();

  // Khởi tạo trạng thái người dùng (Offline-First)
  await FirebaseService().initLocalUser();

  // 2. Khởi tạo Firebase an toàn cho kiến trúc Đa nền tảng (Web, Android, iOS) & Offline-First
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (e) {
    // Nếu thiết bị chưa điền Firebase API Key hoặc đang ngoại tuyến,
    // ứng dụng vẫn hoạt động bình thường với SQLite cục bộ
    // ignore: avoid_print
    print('Chế độ Offline-first kích hoạt (Chưa kết nối Firebase Project): $e');
  }

  // 3. Khởi tạo Dịch vụ Thông báo nhắc uống thuốc cục bộ (Chỉ trên thiết bị di động)
  if (!kIsWeb) {
    try {
      await NotificationService().initialize();
    } catch (e) {
      // ignore: avoid_print
      print('Khởi tạo Notification Service không thành công trên nền tảng hiện tại: $e');
    }

    // 4. Khóa hướng màn hình dọc (Portrait) để tối ưu theo dõi chỉ số tim mạch
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);

    // 5. Cấu hình thanh trạng thái (Status Bar) & Điều hướng chuẩn Dark Mode
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarColor: Color(0xFF0B1220),
        systemNavigationBarIconBrightness: Brightness.light,
      ),
    );
  }

  // 6. Khởi chạy ứng dụng
  runApp(const SmartHealthApp());
}

/// Root Widget khởi chạy ứng dụng SmartHealth
class SmartHealthApp extends StatelessWidget {
  const SmartHealthApp({super.key});

  @override
  Widget build(BuildContext context) {
    // === HỆ THỐNG MÀU CHỦ ĐẠO (DESIGN SYSTEM: MODERN HEALTHCARE + AI DASHBOARD) ===
    const Color scaffoldBg = Color(0xFF0B1220); // Nền chính #0B1220
    const Color cardBg = Color(0xFF151F2E); // Nền Card #151F2E
    const Color cardElevated = Color(0xFF1E293B); // Nền Card nổi #1E293B
    const Color cardBorder = Color(0xFF334155); // Viền #334155
    const Color primaryTeal = Color(0xFF2DD4BF); // Xanh ngọc #2DD4BF
    const Color secondaryCyan = Color(0xFF38BDF8); // Cyan #38BDF8
    const Color aiLavender = Color(0xFFA78BFA); // Tím lavender #A78BFA
    const Color textPrimary = Color(0xFFFFFFFF); // Text chính sáng #FFFFFF
    const Color textSecondary = Color(0xFFCBD5E1); // Text phụ rõ nét #CBD5E1

    return MaterialApp(
      title: 'SmartHealth',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark,
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: scaffoldBg,
        primaryColor: primaryTeal,

        // Cấu hình ColorScheme hiện đại
        colorScheme: const ColorScheme.dark(
          primary: primaryTeal,
          secondary: secondaryCyan,
          tertiary: aiLavender,
          surface: cardBg,
          onPrimary: Color(0xFF0B1220),
          onSecondary: Color(0xFF0B1220),
          onSurface: textPrimary,
        ),

        // Cấu hình AppBar phẳng, tối giản
        appBarTheme: const AppBarTheme(
          backgroundColor: scaffoldBg,
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: false,
        ),

        // Cấu hình Card: Bo góc 20px, không dùng hiệu ứng lơ lửng (elevation = 0)
        cardTheme: CardThemeData(
          color: cardBg,
          elevation: 0,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: cardBorder, width: 1),
          ),
        ),
        // Cấu hình TextField: Nền tối, viền cố định tinh tế, kích thước rộng rãi dễ đọc
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: cardElevated,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: cardBorder, width: 1.2),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: cardBorder, width: 1.2),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: primaryTeal, width: 1.8),
          ),
          errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFFB7185), width: 1.2),
          ),
          hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 14.5),
          labelStyle: const TextStyle(color: textSecondary, fontSize: 14.5, fontWeight: FontWeight.w600),
        ),

        // Cấu hình Typography kích thước rõ nét, dễ đọc trên mọi màn hình
        textTheme: const TextTheme(
          headlineMedium: TextStyle(
            color: textPrimary,
            fontWeight: FontWeight.w800,
            fontSize: 22,
            letterSpacing: -0.5,
          ),
          titleLarge: TextStyle(
            color: textPrimary,
            fontWeight: FontWeight.w800,
            fontSize: 19,
            letterSpacing: -0.2,
          ),
          titleMedium: TextStyle(
            color: textPrimary,
            fontWeight: FontWeight.w700,
            fontSize: 16.5,
          ),
          bodyLarge: TextStyle(
            color: textPrimary,
            fontSize: 16,
            fontWeight: FontWeight.w500,
          ),
          bodyMedium: TextStyle(
            color: textSecondary,
            fontSize: 14.5,
          ),
          bodySmall: TextStyle(
            color: textSecondary,
            fontSize: 13,
          ),
        ),
      ),
      // Màn hình chính Dashboard
      home: const DashboardScreen(),
    );
  }
}
