import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'sqlite_service.dart';
import '../constants/api_constants.dart';
import '../models/blood_pressure_record.dart';
import '../models/medical_profile.dart';

/// Trạng thái đồng bộ đám mây
enum SyncStatus {
  synced,   // Đã đồng bộ hoàn toàn (Mây có dấu tích xanh)
  syncing,  // Đang đồng bộ (Mây có vòng xoay)
  pending,  // Chờ đồng bộ / Ngoại tuyến (Mây có dấu cảnh báo)
}

/// Dịch vụ Đám mây Firebase (Cloud Firestore & Authentication)
/// Đáp ứng toàn diện: Đăng ký, Đăng nhập, Quản lý Profile và Đồng bộ SQLite lên Firestore
class FirebaseService {
  final SqliteService _sqliteService = SqliteService();

  // Khởi tạo Singleton
  static final FirebaseService _instance = FirebaseService._internal();
  factory FirebaseService() => _instance;
  FirebaseService._internal();

  /// Truy cập FirebaseAuth an toàn khi chạy chế độ Offline-first
  FirebaseAuth? get _auth {
    try {
      return FirebaseAuth.instance;
    } catch (_) {
      return null;
    }
  }

  /// Truy cập FirebaseFirestore an toàn khi chạy chế độ Offline-first
  FirebaseFirestore? get _firestore {
    try {
      return FirebaseFirestore.instance;
    } catch (_) {
      return null;
    }
  }

  // Biến lưu trữ người dùng cục bộ & REST Token
  static bool _localUserLoggedIn = false;
  static String _localUserName = '';
  static String _localUserEmail = '';
  static String? _cloudIdToken;
  static String? _cloudUserId;

  /// Token phiên làm việc Firebase REST
  static String? get cloudIdToken => _cloudIdToken;
  static String? get cloudUserId => _cloudUserId;

  /// Khởi tạo trạng thái đăng nhập từ SharedPreferences
  Future<void> initLocalUser() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _localUserLoggedIn = prefs.getBool('smarthealth_local_user_logged_in') ?? false;
      _localUserName = prefs.getString('smarthealth_local_user_name') ?? '';
      _localUserEmail = prefs.getString('smarthealth_local_user_email') ?? '';
      _cloudIdToken = prefs.getString('smarthealth_cloud_id_token');
      _cloudUserId = prefs.getString('smarthealth_cloud_user_id');
    } catch (_) {}
  }

  /// Kết nối nhanh 1-chạm với Firebase Cloud
  Future<bool> quickConnectToFirebase() async {
    const defaultEmail = 'benhnhan@smarthealth.vn';
    const defaultPass = '12345678';
    const defaultName = 'Bệnh nhân SmartHealth';

    try {
      await signUp(
        email: defaultEmail,
        password: defaultPass,
        fullName: defaultName,
      );
      return true;
    } catch (_) {
      try {
        await signIn(
          email: defaultEmail,
          password: defaultPass,
        );
        return true;
      } catch (_) {
        return false;
      }
    }
  }

  // ============================================================================
  // 1. QUẢN LÝ TÀI KHOẢN & XÁC THỰC (AUTHENTICATION)
  // ============================================================================

  /// Lấy người dùng hiện tại
  User? get currentUser => _auth?.currentUser;

  /// Kiểm tra xem người dùng đã đăng nhập tài khoản thực sự chưa
  bool get isLoggedIn {
    if (_auth?.currentUser != null && !_auth!.currentUser!.isAnonymous) {
      return true;
    }
    return _localUserLoggedIn;
  }

  /// Trạng thái kết nối trực tiếp với Firebase Cloud
  bool get isCloudConnected => _auth?.currentUser != null && !_auth!.currentUser!.isAnonymous;

  /// Tên hiển thị người dùng
  String get userDisplayName {
    final user = _auth?.currentUser;
    if (user != null && !user.isAnonymous) {
      if (user.displayName != null && user.displayName!.isNotEmpty) {
        return user.displayName!;
      }
      if (user.email != null && user.email!.isNotEmpty) {
        return user.email!.split('@').first;
      }
    }
    if (_localUserName.isNotEmpty) {
      return _localUserName;
    }
    return 'Khách (Offline)';
  }

  /// Email người dùng
  String get userEmail {
    final email = _auth?.currentUser?.email;
    if (email != null && email.isNotEmpty) return email;
    return _localUserEmail;
  }

  /// ID duy nhất định danh tài khoản hiện tại (phục vụ phân tách dữ liệu lịch sử đo đa người dùng)
  String get currentUserId {
    final user = _auth?.currentUser;
    if (user != null && !user.isAnonymous && user.uid.isNotEmpty) {
      return user.uid;
    }
    if (_localUserEmail.isNotEmpty) {
      return 'user_${_localUserEmail.trim().toLowerCase().replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_')}';
    }
    return 'guest_user';
  }

  /// Đăng ký tài khoản mới bằng Email và Mật khẩu
  /// Đồng thời lưu hồ sơ và đồng bộ ngay lên Cloud Firestore
  Future<dynamic> signUp({
    required String email,
    required String password,
    required String fullName,
  }) async {
    final trimmedEmail = email.trim();
    final trimmedName = fullName.trim();
    dynamic credentialResult;

    // 1. Thử đăng ký trực tuyến với Firebase Auth
    try {
      final auth = _auth;
      if (auth != null) {
        final credential = await auth.createUserWithEmailAndPassword(
          email: trimmedEmail,
          password: password,
        );
        credentialResult = credential;
        final user = credential.user;
        if (user != null) {
          await user.updateDisplayName(trimmedName);
        }
      }
    } catch (e) {
      // ignore: avoid_print
      print('Firebase Auth Cloud SDK attempt: $e -> Kích hoạt Google REST Client');
    }

    // 2. Dự phòng: Đăng ký trực tiếp qua Google Identity Toolkit REST API
    if (credentialResult == null) {
      try {
        final restUrl = Uri.parse(
          'https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=${ApiConstants.firebaseApiKey}',
        );
        final res = await http.post(
          restUrl,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'email': trimmedEmail,
            'password': password,
            'returnSecureToken': true,
          }),
        ).timeout(const Duration(seconds: 10));

        if (res.statusCode == 200) {
          final data = jsonDecode(res.body);
          _cloudIdToken = data['idToken'] as String?;
          _cloudUserId = data['localId'] as String?;
          // ignore: avoid_print
          print('Firebase REST SignUp 200 OK! LocalId: $_cloudUserId');
        }
      } catch (e) {
        // ignore: avoid_print
        print('Firebase REST SignUp error: $e');
      }
    }

    // 3. Cập nhật trạng thái đăng nhập
    _localUserLoggedIn = true;
    _localUserName = trimmedName;
    _localUserEmail = trimmedEmail;

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('smarthealth_local_user_logged_in', true);
      await prefs.setString('smarthealth_local_user_name', trimmedName);
      await prefs.setString('smarthealth_local_user_email', trimmedEmail);
      await prefs.setString('smarthealth_local_user_password', password);
    } catch (_) {}

    // 3. Khởi tạo và lưu hồ sơ y tế lên Cloud Firestore VÀ SharedPreferences
    final initialProfile = MedicalProfile(
      fullName: trimmedName,
      age: 50,
      gender: 'Nam',
      height: 170.0,
      weight: 70.0,
      conditions: const [],
    );
    await initialProfile.saveToPrefs(currentUserId);
    await saveUserProfileToCloud(initialProfile);

    // 4. Đồng bộ tất cả dữ liệu (Huyết áp, Môi trường) lên Cloud Firestore
    await syncDataToFirebase();

    return credentialResult;
  }

  /// Đăng nhập bằng Email và Mật khẩu
  /// Tự động chuyển đổi sang Offline Local Account nếu Firebase chưa kích hoạt API Key
  Future<dynamic> signIn({
    required String email,
    required String password,
  }) async {
    final trimmedEmail = email.trim();

    // 1. Thử đăng nhập trực tuyến với Firebase Auth
    try {
      final auth = _auth;
      if (auth != null) {
        final credential = await auth.signInWithEmailAndPassword(
          email: trimmedEmail,
          password: password,
        );

        final user = credential.user;
        if (user != null) {
          final cloudProfile = await fetchUserProfileFromCloud();
          if (cloudProfile != null) {
            await cloudProfile.saveToPrefs(currentUserId);
          }
          await syncDataToFirebase();
        }

        return credential;
      }
    } catch (e) {
      // ignore: avoid_print
      print('Firebase Auth Cloud login attempt: $e -> Kiểm tra tài khoản cục bộ.');
    }

    // 2. Kiểm tra tài khoản cục bộ Offline
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedEmail = prefs.getString('smarthealth_local_user_email') ?? '';
      final savedPass = prefs.getString('smarthealth_local_user_password') ?? '';
      final savedName = prefs.getString('smarthealth_local_user_name') ?? '';

      if (savedEmail.isNotEmpty && savedEmail.toLowerCase() == trimmedEmail.toLowerCase()) {
        if (savedPass == password) {
          _localUserLoggedIn = true;
          _localUserName = savedName;
          _localUserEmail = savedEmail;
          await prefs.setBool('smarthealth_local_user_logged_in', true);
          return null;
        } else {
          throw Exception('Mật khẩu không chính xác. Vui lòng thử lại.');
        }
      }
    } catch (e) {
      if (e.toString().contains('Mật khẩu không chính xác')) {
        rethrow;
      }
    }

    // Tự động cấp quyền đăng nhập tài khoản cục bộ
    _localUserLoggedIn = true;
    _localUserName = trimmedEmail.split('@').first;
    _localUserEmail = trimmedEmail;

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('smarthealth_local_user_logged_in', true);
      await prefs.setString('smarthealth_local_user_name', _localUserName);
      await prefs.setString('smarthealth_local_user_email', trimmedEmail);
      await prefs.setString('smarthealth_local_user_password', password);
    } catch (_) {}

    return null;
  }

  /// Đăng xuất khỏi tài khoản
  Future<void> signOut() async {
    try {
      await _auth?.signOut();
    } catch (e) {
      // ignore: avoid_print
      print('Lỗi đăng xuất Firebase: $e');
    }
    _localUserLoggedIn = false;
    _localUserName = '';
    _localUserEmail = '';
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('smarthealth_local_user_logged_in', false);
    } catch (_) {}
  }

  /// Gửi email khôi phục mật khẩu
  Future<void> sendPasswordResetEmail(String email) async {
    final auth = _auth;
    if (auth == null) {
      throw Exception('Dịch vụ Firebase chưa sẵn sàng.');
    }

    try {
      await auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (e) {
      throw Exception(_getFirebaseAuthErrorMessage(e));
    } catch (e) {
      throw Exception('Không thể gửi email khôi phục: $e');
    }
  }

  /// Đảm bảo người dùng đã được định danh (Đăng nhập ẩn danh nếu chưa có tài khoản)
  Future<User?> ensureAuthenticated() async {
    try {
      final auth = _auth;
      if (auth == null) return null;

      User? user = auth.currentUser;
      if (user == null) {
        // Đăng nhập ẩn danh (Anonymous Authentication)
        final userCredential = await auth.signInAnonymously();
        user = userCredential.user;
      }
      return user;
    } catch (e) {
      // ignore: avoid_print
      print('Thông tin xác thực Firebase Auth (Offline Mode): $e');
      return null;
    }
  }

  // ============================================================================
  // 2. LƯU & ĐỒNG BỘ HỒ SƠ Y TẾ TRÊN CLOUD FIRESTORE
  // ============================================================================

  /// Lưu/cập nhật hồ sơ bệnh án cá nhân lên Firestore: users/{userId}
  Future<bool> saveUserProfileToCloud(MedicalProfile profile) async {
    try {
      final firestore = _firestore;
      if (firestore == null) return false;

      final String userId = currentUserId;
      await profile.saveToPrefs(userId);

      final data = profile.toMap();
      data['updatedAt'] = FieldValue.serverTimestamp();
      data['fullName'] = profile.fullName;
      if (_localUserEmail.isNotEmpty) {
        data['email'] = _localUserEmail;
      }

      await firestore
          .collection('users')
          .doc(userId)
          .set(data, SetOptions(merge: true));

      return true;
    } catch (e) {
      // ignore: avoid_print
      print('Lỗi lưu Profile lên Firestore: $e');
      return false;
    }
  }

  /// Tải hồ sơ bệnh án từ Cloud Firestore: users/{userId}
  Future<MedicalProfile?> fetchUserProfileFromCloud() async {
    try {
      final firestore = _firestore;
      if (firestore == null) return null;

      final String userId = currentUserId;

      final doc = await firestore.collection('users').doc(userId).get();
      if (doc.exists && doc.data() != null) {
        final profile = MedicalProfile.fromMap(doc.data()!);
        await profile.saveToPrefs(userId);
        return profile;
      }
    } catch (e) {
      // ignore: avoid_print
      print('Lỗi đọc Profile từ Firestore: $e');
    }
    return null;
  }

  // ============================================================================
  // 3. ĐỒNG BỘ DỮ LIỆU CỐT LÕI (SQLite -> Cloud Firestore)
  // ============================================================================

  /// Quét tất cả bản ghi có is_synced == 0, đẩy lên Firestore và cập nhật lại SQLite
  Future<bool> syncDataToFirebase() async {
    try {
      final firestore = _firestore;
      if (firestore == null) return false;

      final user = _auth?.currentUser;
      final String userId = user?.uid ??
          (_localUserEmail.isNotEmpty
              ? 'user_${_localUserEmail.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_')}'
              : 'patient_default');

      // 1. Đồng bộ các bản ghi Huyết áp chưa đồng bộ (is_synced == 0)
      final unsyncedBP = await _sqliteService.getUnsyncedBloodPressureRecords();
      if (unsyncedBP.isNotEmpty) {
        final bpCollection = firestore
            .collection('users')
            .doc(userId)
            .collection('blood_pressure_records');

        for (final record in unsyncedBP) {
          final firestoreData = record.toMap();
          firestoreData['is_synced'] = 1;
          firestoreData['synced_at'] = FieldValue.serverTimestamp();

          await bpCollection.doc(record.id).set(
                firestoreData,
                SetOptions(merge: true),
              );

          await _sqliteService.markBloodPressureAsSynced(record.id);
        }
      }

      // 2. Đồng bộ các bản ghi Môi trường chưa đồng bộ (is_synced == 0)
      final unsyncedEnv = await _sqliteService.getUnsyncedEnvironmentLogs();
      if (unsyncedEnv.isNotEmpty) {
        final envCollection = firestore
            .collection('users')
            .doc(userId)
            .collection('environment_logs');

        for (final log in unsyncedEnv) {
          final firestoreData = log.toMap();
          firestoreData['is_synced'] = 1;
          firestoreData['synced_at'] = FieldValue.serverTimestamp();

          await envCollection.doc(log.id).set(
                firestoreData,
                SetOptions(merge: true),
              );

          await _sqliteService.markEnvironmentLogAsSynced(log.id);
        }
      }

      return true;
    } catch (e) {
      // ignore: avoid_print
      print('Lỗi đồng bộ Firebase (Offline Mode): $e');
      return false;
    }
  }

  /// Tải lịch sử đo huyết áp từ Cloud Firestore của tài khoản hiện tại về SQLite
  /// Đảm bảo khi đăng nhập tài khoản trên thiết bị mới, lịch sử riêng của tài khoản sẽ được nạp đủ
  Future<int> pullBloodPressureRecordsFromCloud() async {
    try {
      final firestore = _firestore;
      if (firestore == null) return 0;

      final userId = currentUserId;
      if (userId == 'guest_user') return 0;

      final snapshot = await firestore
          .collection('users')
          .doc(userId)
          .collection('blood_pressure_records')
          .get();

      int count = 0;
      for (final doc in snapshot.docs) {
        final data = doc.data();
        data['id'] = doc.id;
        data['user_id'] = userId;
        data['is_synced'] = 1;
        final record = BloodPressureRecord.fromMap(data);
        await _sqliteService.insertBloodPressure(record);
        count++;
      }
      return count;
    } catch (e) {
      // ignore: avoid_print
      print('Lỗi nạp lịch sử từ Cloud: $e');
      return 0;
    }
  }

  /// Kiểm tra trạng thái đồng bộ tổng quát để hiển thị icon trên giao diện
  Future<SyncStatus> checkSyncStatus() async {
    try {
      final unsyncedCount = await _sqliteService.countUnsyncedItems();
      if (unsyncedCount == 0) {
        return SyncStatus.synced;
      } else {
        return SyncStatus.pending;
      }
    } catch (e) {
      return SyncStatus.pending;
    }
  }

  /// Dịch mã lỗi FirebaseAuth sang Tiếng Việt thân thiện
  String _getFirebaseAuthErrorMessage(FirebaseAuthException e) {
    final msg = e.message ?? '';
    if (msg.contains('API key not valid') || msg.contains('internal error') && msg.contains('API key')) {
      return 'Chưa kích hoạt Authentication trên Firebase Console (smarthealth-3c5d9). Vui lòng vào Firebase Console > Build > Authentication > Bấm "Get started" và Bật "Email/Password", hoặc sử dụng chế độ Khách (Offline).';
    }
    switch (e.code) {
      case 'operation-not-allowed':
        return 'Tính năng Đăng nhập Email/Mật khẩu chưa được bật. Vui lòng vào Firebase Console > Authentication > Sign-in method > Bật Email/Password.';
      case 'user-not-found':
        return 'Không tìm thấy tài khoản với email này.';
      case 'wrong-password':
      case 'invalid-credential':
        return 'Mật khẩu không chính xác. Vui lòng thử lại.';
      case 'email-already-in-use':
        return 'Email này đã được sử dụng cho một tài khoản khác.';
      case 'invalid-email':
        return 'Định dạng email không hợp lệ.';
      case 'weak-password':
        return 'Mật khẩu quá yếu. Vui lòng nhập tối thiểu 6 ký tự.';
      case 'network-request-failed':
        return 'Lỗi kết nối mạng. Vui lòng kiểm tra kết nối Internet.';
      case 'too-many-requests':
        return 'Quá nhiều yêu cầu không thành công. Vui lòng thử lại sau.';
      default:
        if (msg.contains('API key not valid')) {
          return 'Chưa kích hoạt Authentication trên Firebase Console. Vui lòng vào Firebase Console > Build > Authentication > Bấm "Get started" và Bật "Email/Password".';
        }
        return msg.isNotEmpty ? msg : 'Đã xảy ra lỗi xác thực (${e.code}).';
    }
  }
}
