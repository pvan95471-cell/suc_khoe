import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../models/blood_pressure_record.dart';
import '../models/environment_log.dart';
import 'firebase_service.dart';

/// Dịch vụ Cơ sở dữ liệu SQLite cục bộ (Local SQL Database) cho SmartHealth
/// Đóng vai trò là Single Source of Truth cho kiến trúc Offline-First
class SqliteService {
  static const String _dbName = 'smart_health.db';
  static const int _dbVersion = 3;

  // Tên các bảng
  static const String tableBloodPressure = 'BloodPressureRecords';
  static const String tableEnvironment = 'EnvironmentLogs';

  // Khởi tạo Singleton
  static final SqliteService _instance = SqliteService._internal();
  factory SqliteService() => _instance;
  SqliteService._internal();

  Database? _database;

  /// Lấy instance Database, khởi tạo nếu chưa có
  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  /// Khởi tạo và tạo cấu trúc 2 bảng dữ liệu
  Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, _dbName);

    return await openDatabase(
      path,
      version: _dbVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  /// Lệnh nâng cấp cơ sở dữ liệu khi có cập nhật cấu trúc bảng
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      try {
        await db.execute("ALTER TABLE $tableBloodPressure ADD COLUMN note TEXT DEFAULT ''");
      } catch (_) {
        // Cột note có thể đã tồn tại từ lần tạo trước
      }
    }
    if (oldVersion < 3) {
      try {
        await db.execute("ALTER TABLE $tableBloodPressure ADD COLUMN user_id TEXT DEFAULT 'guest_user'");
        await db.execute("CREATE INDEX IF NOT EXISTS idx_bp_user_id ON $tableBloodPressure (user_id)");
      } catch (_) {
        // Cột user_id có thể đã tồn tại
      }
    }
  }

  /// Lệnh tạo 2 bảng: BloodPressureRecords và EnvironmentLogs
  Future<void> _onCreate(Database db, int version) async {
    // 1. Bảng BloodPressureRecords: Phân tách dữ liệu theo từng tài khoản (user_id)
    await db.execute('''
      CREATE TABLE $tableBloodPressure (
        id TEXT PRIMARY KEY,
        systolic INTEGER NOT NULL,
        diastolic INTEGER NOT NULL,
        heart_rate INTEGER NOT NULL,
        timestamp TEXT NOT NULL,
        is_synced INTEGER NOT NULL DEFAULT 0,
        note TEXT DEFAULT '',
        user_id TEXT NOT NULL DEFAULT 'guest_user'
      )
    ''');

    // Tạo chỉ mục Index cho cột user_id để truy vấn theo từng tài khoản siêu tốc
    await db.execute("CREATE INDEX IF NOT EXISTS idx_bp_user_id ON $tableBloodPressure (user_id)");

    // 2. Bảng EnvironmentLogs
    await db.execute('''
      CREATE TABLE $tableEnvironment (
        id TEXT PRIMARY KEY,
        temperature REAL NOT NULL,
        aqi INTEGER NOT NULL,
        timestamp TEXT NOT NULL,
        is_synced INTEGER NOT NULL DEFAULT 0
      )
    ''');

    // Nạp sẵn dữ liệu mẫu cho tài khoản Khách ban đầu
    await _seedInitialData(db);
  }

  /// Khởi tạo dữ liệu mẫu 7 ngày để biểu đồ fl_chart hiển thị trực quan
  Future<void> _seedInitialData(Database db) async {
    final now = DateTime.now();
    final batch = db.batch();

    final sampleData = [
      BloodPressureRecord(
        id: 'seed_1',
        systolic: 118,
        diastolic: 78,
        heartRate: 70,
        timestamp: now.subtract(const Duration(days: 6)),
        isSynced: false,
      ),
      BloodPressureRecord(
        id: 'seed_2',
        systolic: 122,
        diastolic: 82,
        heartRate: 74,
        timestamp: now.subtract(const Duration(days: 5)),
        isSynced: false,
      ),
      BloodPressureRecord(
        id: 'seed_3',
        systolic: 120,
        diastolic: 79,
        heartRate: 72,
        timestamp: now.subtract(const Duration(days: 4)),
        isSynced: false,
      ),
      BloodPressureRecord(
        id: 'seed_4',
        systolic: 126,
        diastolic: 84,
        heartRate: 75,
        timestamp: now.subtract(const Duration(days: 3)),
        isSynced: false,
      ),
      BloodPressureRecord(
        id: 'seed_5',
        systolic: 121,
        diastolic: 80,
        heartRate: 71,
        timestamp: now.subtract(const Duration(days: 2)),
        isSynced: false,
      ),
      BloodPressureRecord(
        id: 'seed_6',
        systolic: 124,
        diastolic: 83,
        heartRate: 73,
        timestamp: now.subtract(const Duration(days: 1)),
        isSynced: false,
      ),
      BloodPressureRecord(
        id: 'seed_7',
        systolic: 120,
        diastolic: 80,
        heartRate: 72,
        timestamp: now,
        isSynced: false,
      ),
    ];

    for (var record in sampleData) {
      batch.insert(tableBloodPressure, record.toMap());
    }

    await batch.commit(noResult: true);
  }

  // ==========================================================================
  // CÁC HÀM CRUD CHO BẢNG HUYẾT ÁP (BloodPressureRecords - CÁ NHÂN HÓA THEO USER)
  // ==========================================================================

  /// Thêm một bản ghi huyết áp mới vào SQLite (tự động gắn đúng userId của tài khoản đang đăng nhập)
  Future<int> insertBloodPressure(BloodPressureRecord record) async {
    final db = await database;
    final activeUserId = FirebaseService().currentUserId;
    final recordWithUser = (record.userId.isEmpty || record.userId == 'guest_user')
        ? record.copyWith(userId: activeUserId)
        : record;

    return await db.insert(
      tableBloodPressure,
      recordWithUser.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Lấy toàn bộ danh sách huyết áp CỦA TỪNG TÀI KHOẢN ĐĂNG NHẬP RIÊNG BIỆT
  /// Nếu không truyền [userId], tự động truy vấn theo tài khoản hiện tại (FirebaseService().currentUserId)
  Future<List<BloodPressureRecord>> getAllBloodPressureRecords([String? userId]) async {
    final targetUserId = (userId != null && userId.isNotEmpty)
        ? userId
        : FirebaseService().currentUserId;
    final db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      tableBloodPressure,
      where: 'user_id = ?',
      whereArgs: [targetUserId],
      orderBy: 'timestamp ASC',
    );

    return List.generate(maps.length, (i) => BloodPressureRecord.fromMap(maps[i]));
  }

  /// Lấy danh sách các bản ghi huyết áp chưa được đồng bộ (is_synced == 0) của tài khoản hiện tại
  Future<List<BloodPressureRecord>> getUnsyncedBloodPressureRecords([String? userId]) async {
    final targetUserId = (userId != null && userId.isNotEmpty)
        ? userId
        : FirebaseService().currentUserId;
    final db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      tableBloodPressure,
      where: 'is_synced = ? AND user_id = ?',
      whereArgs: [0, targetUserId],
    );

    return List.generate(maps.length, (i) => BloodPressureRecord.fromMap(maps[i]));
  }

  /// Cập nhật trạng thái đã đồng bộ thành công lên Firebase (is_synced = 1)
  Future<int> markBloodPressureAsSynced(String id) async {
    final db = await database;
    return await db.update(
      tableBloodPressure,
      {'is_synced': 1},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Tiện ích: Lưu bản ghi mới và trả về danh sách lịch sử riêng biệt của tài khoản hiện tại
  Future<List<BloodPressureRecord>> insertAndGetAll(BloodPressureRecord record, [String? userId]) async {
    await insertBloodPressure(record);
    return await getAllBloodPressureRecords(userId);
  }

  /// Xóa một bản ghi đo huyết áp theo id
  Future<int> deleteBloodPressureRecord(String id) async {
    final db = await database;
    return await db.delete(
      tableBloodPressure,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Xóa toàn bộ lịch sử đo của một tài khoản (khi người dùng xóa dữ liệu cá nhân)
  Future<int> clearBloodPressureRecordsForUser(String userId) async {
    final db = await database;
    return await db.delete(
      tableBloodPressure,
      where: 'user_id = ?',
      whereArgs: [userId],
    );
  }

  // ==========================================================================
  // CÁC HÀM CRUD CHO BẢNG MÔI TRƯỜNG (EnvironmentLogs)
  // ==========================================================================

  /// Thêm một log môi trường mới vào SQLite
  Future<int> insertEnvironmentLog(EnvironmentLog log) async {
    final db = await database;
    return await db.insert(
      tableEnvironment,
      log.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Lấy danh sách các log môi trường chưa đồng bộ (is_synced == 0)
  Future<List<EnvironmentLog>> getUnsyncedEnvironmentLogs() async {
    final db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      tableEnvironment,
      where: 'is_synced = ?',
      whereArgs: [0],
    );

    return List.generate(maps.length, (i) => EnvironmentLog.fromMap(maps[i]));
  }

  /// Cập nhật trạng thái đã đồng bộ cho log môi trường (is_synced = 1)
  Future<int> markEnvironmentLogAsSynced(String id) async {
    final db = await database;
    return await db.update(
      tableEnvironment,
      {'is_synced': 1},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Đếm tổng số bản ghi chưa được đồng bộ trong toàn bộ database
  Future<int> countUnsyncedItems() async {
    final db = await database;
    final bpCount = Sqflite.firstIntValue(await db.rawQuery(
      'SELECT COUNT(*) FROM $tableBloodPressure WHERE is_synced = 0',
    )) ?? 0;
    final envCount = Sqflite.firstIntValue(await db.rawQuery(
      'SELECT COUNT(*) FROM $tableEnvironment WHERE is_synced = 0',
    )) ?? 0;

    return bpCount + envCount;
  }
}

