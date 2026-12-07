import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' as ll;
import 'package:intl/intl.dart';
import '../models/environment_data.dart';
import '../models/medical_profile.dart';
import '../services/environment_service.dart';
import '../services/ai_service.dart';
import '../widgets/app_design_system.dart';
import '../utils/vietnamese_telex_formatter.dart';

/// Màn hình Theo Dõi Môi Trường Thông Minh (EnvironmentScreen)
/// Tích hợp Bản Đồ Vệ Tinh Trực Tuyến Đa Nguồn (Google Maps Satellite Hybrid & ESRI World Imagery)
/// Kết nối dữ liệu thực tế từ Open-Meteo API & Trợ lý Y tế Môi trường AI
class EnvironmentScreen extends StatefulWidget {
  const EnvironmentScreen({super.key});

  @override
  State<EnvironmentScreen> createState() => _EnvironmentScreenState();
}

class _EnvironmentScreenState extends State<EnvironmentScreen> {
  // Services
  final EnvironmentService _envService = EnvironmentService();
  final AiService _aiService = AiService();

  // Controllers
  final TextEditingController _searchController = TextEditingController();
  final MapController _mapController = MapController();

  // States
  bool _isLoading = true;
  bool _isSearching = false;
  bool _isAiAnalyzing = false;

  // Chế độ bản đồ vệ tinh / đường bộ:
  // 0: Vệ tinh Google Hybrid (Ảnh chụp vệ tinh thật + tên đường, địa danh tiếng Việt chuẩn như Hình 1)
  // 1: Vệ tinh ESRI World Imagery (Ảnh vệ tinh quang học mặt đất toàn cầu)
  // 2: Bản đồ đường bộ Google Vector
  int _mapModeIndex = 0; // Mặc định là Vệ tinh Google Hybrid (chuẩn Hình 1)
  double _currentZoom = 14.5; // Zoom chuẩn thấy rõ phố xá, bờ sông và các tòa nhà như Hình 1

  // Coordinates & Data (Mặc định TP. Hồ Chí Minh - Trung tâm Quận 1: Sông Sài Gòn, Bitexco, Bến Thành chuẩn Hình 1)
  double _currentLat = 10.7769;
  double _currentLon = 106.7009;
  String _currentLocationName = 'TP. Hồ Chí Minh, TP.HCM';

  EnvironmentData _environmentData = EnvironmentData.initial();
  MedicalProfile _medicalProfile = MedicalProfile.defaultProfile();

  // Search suggestions & Favorites
  List<SavedLocation> _searchResults = [];
  List<SavedLocation> _favoriteLocations = [];
  bool _isCurrentLocationFavorite = false;

  // AI Advisory text
  String? _aiAdvisoryText;

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _mapController.dispose();
    super.dispose();
  }

  /// Khởi tạo dữ liệu: GPS hiện tại, Địa điểm yêu thích, Hồ sơ y tế, Dữ liệu Open-Meteo
  Future<void> _loadInitialData() async {
    setState(() => _isLoading = true);

    // 1. Tải hồ sơ bệnh án
    _medicalProfile = await MedicalProfile.loadFromPrefs();

    // 2. Tải danh sách địa điểm yêu thích
    _favoriteLocations = await _envService.getFavoriteLocations();

    // 3. Thử lấy vị trí GPS thực tế của người dùng
    try {
      final position = await _envService.getCurrentLocation();
      // Kiểm tra nếu là tọa độ mặc định của máy ảo Android Studio (Mountain View, California: 37.422, -122.084)
      if ((position.latitude - 37.42).abs() < 1.5 && (position.longitude - (-122.08)).abs() < 1.5) {
        // Tự động chuyển về Thủ đô Hà Nội để dữ liệu nhiệt độ & AQI sát với thực tế Việt Nam
        _currentLat = 21.0285;
        _currentLon = 105.8542;
        _currentLocationName = 'Hà Nội (Việt Nam)';
      } else {
        _currentLat = position.latitude;
        _currentLon = position.longitude;
        _currentLocationName = 'Vị trí của bạn';
      }
    } catch (_) {
      // Nếu GPS bị tắt hoặc từ chối, dùng tọa độ mặc định (Hà Nội)
      _currentLat = 21.0285;
      _currentLon = 105.8542;
      _currentLocationName = 'Hà Nội (Việt Nam)';
    }

    // 4. Lấy dữ liệu môi trường thực tế từ Open-Meteo
    await _fetchEnvironmentForCoordinates(_currentLat, _currentLon, _currentLocationName);

    _updateMarker();
    _checkFavoriteStatus();
  }

  /// Lấy dữ liệu Open-Meteo theo tọa độ thực tế
  Future<void> _fetchEnvironmentForCoordinates(double lat, double lon, String name) async {
    setState(() => _isLoading = true);

    try {
      final data = await _envService.fetchEnvironmentData(
        latitude: lat,
        longitude: lon,
        locationName: name,
      );

      setState(() {
        _currentLat = lat;
        _currentLon = lon;
        _currentLocationName = name;
        _environmentData = data;
        _isLoading = false;
        _aiAdvisoryText = null; // Reset AI text để người dùng bấm phân tích mới
      });

      _updateMarker();
      _checkFavoriteStatus();
    } catch (e) {
      setState(() => _isLoading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppColors.cardElevated,
            content: Text('Lỗi nạp dữ liệu: $e', style: const TextStyle(color: AppColors.danger)),
          ),
        );
      }
    }
  }

  /// Cập nhật Marker bản đồ
  void _updateMarker() {
    // Marker được tự động đồng bộ theo _currentLat và _currentLon
    if (mounted) setState(() {});
  }

  /// URL ảnh vệ tinh / bản đồ theo chế độ đã chọn
  String _getTileUrl() {
    switch (_mapModeIndex) {
      case 0:
        // Google Maps Satellite Hybrid: Ảnh vệ tinh siêu nét + Tên đường phố, địa danh tiếng Việt (Chuẩn Hình 1)
        return 'https://mt{s}.google.com/vt/lyrs=y&x={x}&y={y}&z={z}';
      case 1:
        // ESRI World Imagery: Ảnh quang học chụp từ vệ tinh toàn cầu
        return 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}';
      case 2:
      default:
        // Google Maps Road: Bản đồ đường bộ chuẩn
        return 'https://mt{s}.google.com/vt/lyrs=m&x={x}&y={y}&z={z}';
    }
  }

  String _getMapModeLabel() {
    switch (_mapModeIndex) {
      case 0:
        return 'Vệ tinh GG';
      case 1:
        return 'Vệ tinh ESRI';
      case 2:
      default:
        return 'Đường bộ';
    }
  }

  IconData _getMapModeIcon() {
    switch (_mapModeIndex) {
      case 0:
        return Icons.satellite_alt_rounded;
      case 1:
        return Icons.public_rounded;
      case 2:
      default:
        return Icons.map_rounded;
    }
  }

  /// Di chuyển Camera bản đồ đến tọa độ mục tiêu
  Future<void> _animateCameraTo(double lat, double lon, {double zoom = 14.5}) async {
    _currentZoom = zoom;
    try {
      _mapController.move(ll.LatLng(lat, lon), zoom);
    } catch (_) {}
  }

  void _zoomIn() {
    final nextZoom = (_mapController.camera.zoom + 1.0).clamp(3.0, 19.0);
    _currentZoom = nextZoom;
    _mapController.move(_mapController.camera.center, nextZoom);
  }

  void _zoomOut() {
    final nextZoom = (_mapController.camera.zoom - 1.0).clamp(3.0, 19.0);
    _currentZoom = nextZoom;
    _mapController.move(_mapController.camera.center, nextZoom);
  }

  /// Khi người dùng chạm trực tiếp vào bất kỳ vị trí nào trên bản đồ vệ tinh
  Future<void> _selectCoordinates(double lat, double lon) async {
    _searchController.clear();
    setState(() => _searchResults = []);
    FocusScope.of(context).unfocus();

    final label = 'Tọa độ: ${lat.toStringAsFixed(3)}, ${lon.toStringAsFixed(3)}';
    await _animateCameraTo(lat, lon, zoom: _currentZoom);
    await _fetchEnvironmentForCoordinates(lat, lon, label);
  }

  /// Kiểm tra xem địa điểm hiện tại đã nằm trong yêu thích chưa
  void _checkFavoriteStatus() {
    final isFav = _favoriteLocations.any((l) =>
        (l.latitude - _currentLat).abs() < 0.01 && (l.longitude - _currentLon).abs() < 0.01);
    setState(() => _isCurrentLocationFavorite = isFav);
  }

  /// Định vị lại vị trí GPS người dùng
  Future<void> _recenterToUserGps() async {
    try {
      final pos = await _envService.getCurrentLocation();
      final isEmulator = (pos.latitude - 37.42).abs() < 1.5 && (pos.longitude - (-122.08)).abs() < 1.5;
      final targetLat = isEmulator ? 10.7769 : pos.latitude;
      final targetLon = isEmulator ? 106.7009 : pos.longitude;
      final targetName = isEmulator ? 'TP. Hồ Chí Minh' : 'Vị trí của bạn';

      await _animateCameraTo(targetLat, targetLon, zoom: 14.5);
      await _fetchEnvironmentForCoordinates(targetLat, targetLon, targetName);

      if (isEmulator && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: AppColors.cardElevated,
            content: Text('Đang chạy trên máy ảo Android -> Đã căn giữa TP. Hồ Chí Minh (Hình 1)'),
            duration: Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppColors.cardElevated,
            content: Text('$e', style: const TextStyle(color: AppColors.warning)),
          ),
        );
      }
    }
  }

  /// Tìm kiếm địa điểm bằng Open-Meteo Geocoding
  Future<void> _onSearchChanged(String query) async {
    if (query.trim().length < 2) {
      setState(() => _searchResults = []);
      return;
    }

    setState(() => _isSearching = true);
    final results = await _envService.searchLocations(query);
    setState(() {
      _searchResults = results;
      _isSearching = false;
    });
  }

  /// Chọn một địa điểm từ kết quả tìm kiếm hoặc danh sách yêu thích
  Future<void> _selectLocation(SavedLocation loc) async {
    _searchController.clear();
    setState(() => _searchResults = []);
    FocusScope.of(context).unfocus();

    await _animateCameraTo(loc.latitude, loc.longitude, zoom: 14.5);
    await _fetchEnvironmentForCoordinates(loc.latitude, loc.longitude, loc.fullDisplayName);
  }

  /// Thêm hoặc gỡ địa điểm yêu thích
  Future<void> _toggleFavorite() async {
    final loc = SavedLocation(
      name: _currentLocationName,
      latitude: _currentLat,
      longitude: _currentLon,
    );

    if (_isCurrentLocationFavorite) {
      await _envService.removeFavoriteLocation(loc);
    } else {
      await _envService.addFavoriteLocation(loc);
    }

    final updated = await _envService.getFavoriteLocations();
    setState(() {
      _favoriteLocations = updated;
      _checkFavoriteStatus();
    });

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.cardElevated,
          duration: const Duration(seconds: 2),
          content: Text(
            _isCurrentLocationFavorite ? 'Đã lưu vào địa điểm yêu thích' : 'Đã xóa khỏi danh sách yêu thích',
            style: const TextStyle(color: AppColors.primary),
          ),
        ),
      );
    }
  }

  /// Phân tích AI Y tế Môi trường thời gian thực (Tối ưu phản hồi trong 1-3 giây)
  Future<void> _triggerAiAdvisory() async {
    setState(() => _isAiAnalyzing = true);

    try {
      final advisory = await _aiService.analyzeEnvironmentAdvisory(
        envData: _environmentData,
        profile: _medicalProfile,
      ).timeout(const Duration(seconds: 3));

      if (mounted) {
        setState(() {
          _aiAdvisoryText = advisory;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _aiAdvisoryText = _aiService.generateStandardEnvironmentGuideline(
            _environmentData,
            _medicalProfile,
          );
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isAiAnalyzing = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final aqiColor = EnvironmentData.getAqiColor(_environmentData.aqi);
    final aqiCategory = EnvironmentData.getAqiCategory(_environmentData.aqi);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: CustomAppBar(
        title: 'Theo Dõi Môi Trường',
        subtitle: 'Chất lượng không khí & Bản đồ thời gian thực',
        actions: [
          // Nút bookmark lưu yêu thích
          IconButton(
            tooltip: 'Lưu địa điểm',
            icon: Icon(
              _isCurrentLocationFavorite ? Icons.bookmark_rounded : Icons.bookmark_outline_rounded,
              color: _isCurrentLocationFavorite ? AppColors.primary : AppColors.textSecondary,
            ),
            onPressed: _toggleFavorite,
          ),
          // Nút Refresh làm mới dữ liệu
          IconButton(
            tooltip: 'Làm mới dữ liệu',
            icon: const Icon(Icons.refresh_rounded, color: AppColors.secondary),
            onPressed: () => _fetchEnvironmentForCoordinates(_currentLat, _currentLon, _currentLocationName),
          ),
        ],
      ),
      body: Stack(
        children: [
          RefreshIndicator(
            color: AppColors.primary,
            backgroundColor: AppColors.cardElevated,
            onRefresh: () => _fetchEnvironmentForCoordinates(_currentLat, _currentLon, _currentLocationName),
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. THANH TÌM KIẾM ĐỊA ĐIỂM
                  _buildSearchBar(),
                  const SizedBox(height: 12),

                  // 2. DANH SÁCH ĐỊA ĐIỂM YÊU THÍCH (CHIPS)
                  _buildFavoritesList(),
                  const SizedBox(height: 14),

                  // 3. GOOGLE MAPS TÍCH HỢP TRỰC TIẾP TRONG MÀN HÌNH
                  _buildGoogleMapsCard(),
                  const SizedBox(height: 16),

                  // 4. THẺ TỔNG QUAN CHẤT LƯỢNG KHÔNG KHÍ (HERO AQI CARD)
                  _buildAqiHeroCard(aqiColor, aqiCategory),
                  const SizedBox(height: 16),

                  // 5. THỜI TIẾT & VI KHÍ HẬU (Nhiệt độ, Độ ẩm, Tốc độ gió)
                  _buildWeatherRow(),
                  const SizedBox(height: 16),

                  // 6. LƯỚI CHI TIẾT 6 CHỈ SỐ Ô NHIỄM (PM2.5, PM10, CO, NO2, O3, SO2)
                  _buildPollutantsGrid(),
                  const SizedBox(height: 16),

                  // 7. BIỂU ĐỒ XU HƯỚNG AQI THEO GIỜ (HOURLY AQI TREND)
                  if (_environmentData.hourlyAqi.isNotEmpty) ...[
                    _buildHourlyAqiSection(),
                    const SizedBox(height: 16),
                  ],

                  // 8. TRỢ LÝ Y TẾ MÔI TRƯỜNG AI (AI ADVISOR)
                  _buildAiAdvisorCard(),
                  const SizedBox(height: 32),
                ],
              ),
            ),
          ),

          // OVERLAY GỢI Ý TÌM KIẾM KHI ĐANG NHẬP
          if (_searchResults.isNotEmpty) _buildSearchResultsOverlay(),

          // LOADING OVERLAY
          if (_isLoading)
            Container(
              color: Colors.black.withValues(alpha: 0.35),
              child: const Center(
                child: CircularProgressIndicator(color: AppColors.secondary),
              ),
            ),
        ],
      ),
    );
  }

  // ============================================================================
  // WIDGETS BỔ TRỢ
  // ============================================================================

  /// 1. Thanh tìm kiếm địa điểm
  Widget _buildSearchBar() {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border, width: 1),
      ),
      child: TextField(
        controller: _searchController,
        style: const TextStyle(color: AppColors.textPrimary, fontSize: 15.5, fontWeight: FontWeight.w600),
        onChanged: _onSearchChanged,
        inputFormatters: const [VietnameseTelexFormatter()],
        keyboardType: TextInputType.text,
        textInputAction: TextInputAction.search,
        enableSuggestions: true,
        autocorrect: false,
        decoration: InputDecoration(
          hintText: 'Tìm thành phố, quận huyện (Hà Nội, TP.HCM, Đà Nẵng...)...',
          hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 14.5),
          prefixIcon: const Icon(Icons.search_rounded, color: AppColors.secondary, size: 22),
          suffixIcon: _searchController.text.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.close_rounded, color: AppColors.textSecondary, size: 18),
                  onPressed: () {
                    _searchController.clear();
                    setState(() => _searchResults = []);
                  },
                )
              : (_isSearching
                  ? const Padding(
                      padding: EdgeInsets.all(12.0),
                      child: SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.secondary),
                      ),
                    )
                  : null),
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          border: InputBorder.none,
        ),
      ),
    );
  }

  /// Overlay hiển thị danh sách gợi ý tìm kiếm
  Widget _buildSearchResultsOverlay() {
    return Positioned(
      top: 60,
      left: 16,
      right: 16,
      child: Material(
        elevation: 8,
        borderRadius: BorderRadius.circular(14),
        color: AppColors.cardElevated,
        child: Container(
          constraints: const BoxConstraints(maxHeight: 240),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.secondary.withValues(alpha: 0.5), width: 1.2),
          ),
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(vertical: 4),
            shrinkWrap: true,
            itemCount: _searchResults.length,
            separatorBuilder: (_, __) => const Divider(color: AppColors.border, height: 1),
            itemBuilder: (context, index) {
              final item = _searchResults[index];
              return ListTile(
                dense: true,
                leading: const Icon(Icons.location_on_rounded, color: AppColors.secondary, size: 20),
                title: Text(
                  item.name,
                  style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600, fontSize: 13),
                ),
                subtitle: Text(
                  item.adminName != null ? '${item.adminName}, ${item.country}' : item.country,
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 11),
                ),
                onTap: () => _selectLocation(item),
              );
            },
          ),
        ),
      ),
    );
  }

  /// 2. Danh sách địa điểm yêu thích (Horizontal Chips)
  Widget _buildFavoritesList() {
    return SizedBox(
      height: 34,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _favoriteLocations.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final fav = _favoriteLocations[index];
          final isSelected = (fav.latitude - _currentLat).abs() < 0.01 &&
              (fav.longitude - _currentLon).abs() < 0.01;

          return InkWell(
            onTap: () => _selectLocation(fav),
            borderRadius: BorderRadius.circular(20),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: isSelected ? AppColors.secondary.withValues(alpha: 0.2) : AppColors.card,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isSelected ? AppColors.secondary : AppColors.border,
                  width: 1,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.place_rounded,
                    color: isSelected ? AppColors.secondary : AppColors.textSecondary,
                    size: 13,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    fav.name,
                    style: TextStyle(
                      color: isSelected ? AppColors.secondary : AppColors.textPrimary,
                      fontSize: 11.5,
                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// 3. Bản đồ Vệ tinh Trực quan Hóa Môi trường (Google Satellite Hybrid & ESRI World)
  Widget _buildGoogleMapsCard() {
    final aqi = _environmentData.aqi;
    final aqiColor = EnvironmentData.getAqiColor(aqi);

    return Container(
      height: 270, // Tăng nhẹ chiều cao để tầm nhìn vệ tinh bao quát và rộng rãi
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.4),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          // 1. FLUTTER MAP VỚI ẢNH VỆ TINH GOOGLE MAPS HYBRID (GIỐNG HÌNH 1)
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: ll.LatLng(_currentLat, _currentLon),
              initialZoom: _currentZoom,
              minZoom: 3.0,
              maxZoom: 19.0,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all,
              ),
              onTap: (tapPosition, point) {
                _selectCoordinates(point.latitude, point.longitude);
              },
            ),
            children: [
              TileLayer(
                urlTemplate: _getTileUrl(),
                subdomains: _mapModeIndex == 1 ? const [] : const ['0', '1', '2', '3'],
                userAgentPackageName: 'com.example.smarthealth',
                maxZoom: 20,
                maxNativeZoom: 19,
              ),
              // Marker định vị vị trí hiện tại với hiệu ứng phát sáng theo AQI
              MarkerLayer(
                markers: [
                  Marker(
                    point: ll.LatLng(_currentLat, _currentLon),
                    width: 60,
                    height: 60,
                    child: _buildSatellitePin(aqiColor, aqi),
                  ),
                ],
              ),
            ],
          ),

          // 2. NHÃN TỌA ĐỘ VÀ TÊN VỊ TRÍ GÓC TRÊN TRÁI
          Positioned(
            top: 12,
            left: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFF0B1220).withValues(alpha: 0.88),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.secondary.withValues(alpha: 0.6), width: 1),
                boxShadow: [
                  BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 6),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.location_on_rounded, color: AppColors.secondary, size: 15),
                  const SizedBox(width: 5),
                  Text(
                    _currentLocationName,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // 3. NÚT CHUYỂN ĐỔI CHẾ ĐỘ BẢN ĐỒ VỆ TINH / ĐƯỜNG BỘ
          Positioned(
            top: 12,
            right: 12,
            child: Material(
              color: const Color(0xFF0B1220).withValues(alpha: 0.88),
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () {
                  setState(() {
                    _mapModeIndex = (_mapModeIndex + 1) % 3;
                  });
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _getMapModeIcon(),
                        color: _mapModeIndex == 0 ? AppColors.primary : AppColors.textPrimary,
                        size: 15,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        _getMapModeLabel(),
                        style: TextStyle(
                          color: _mapModeIndex == 0 ? AppColors.primary : AppColors.textPrimary,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // 4. BỘ ĐIỀU KHIỂN PHÓNG TO / THU NHỎ & ĐỊNH VỊ GPS GÓC DƯỚI PHẢI
          Positioned(
            bottom: 12,
            right: 12,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Nút Phóng to (+)
                _buildMapIconButton(
                  icon: Icons.add_rounded,
                  tooltip: 'Phóng to bản đồ',
                  onTap: _zoomIn,
                ),
                const SizedBox(height: 6),
                // Nút Thu nhỏ (-)
                _buildMapIconButton(
                  icon: Icons.remove_rounded,
                  tooltip: 'Thu nhỏ bản đồ',
                  onTap: _zoomOut,
                ),
                const SizedBox(height: 6),
                // Nút Định vị GPS (🎯)
                _buildMapIconButton(
                  icon: Icons.my_location_rounded,
                  tooltip: 'Vị trí hiện tại của tôi',
                  iconColor: AppColors.secondary,
                  onTap: _recenterToUserGps,
                ),
              ],
            ),
          ),

          // 5. CHÚ THÍCH HƯỚNG DẪN CHẠM BẢN ĐỒ GÓC DƯỚI TRÁI
          Positioned(
            bottom: 12,
            left: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xFF0B1220).withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.border.withValues(alpha: 0.6)),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.touch_app_rounded, color: AppColors.secondary, size: 13),
                  SizedBox(width: 4),
                  Text(
                    'Chạm bản đồ để xem vùng khác',
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 10.5, fontWeight: FontWeight.w500),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Marker định vị trung tâm trên ảnh vệ tinh kèm huy hiệu AQI
  Widget _buildSatellitePin(Color aqiColor, int aqi) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: aqiColor,
            borderRadius: BorderRadius.circular(10),
            boxShadow: [
              BoxShadow(color: aqiColor.withValues(alpha: 0.6), blurRadius: 6),
            ],
          ),
          child: Text(
            'AQI $aqi',
            style: const TextStyle(
              color: Color(0xFF0B1220),
              fontSize: 9.5,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: const Color(0xFF0B1220),
            shape: BoxShape.circle,
            border: Border.all(color: aqiColor, width: 3),
            boxShadow: [
              BoxShadow(
                color: aqiColor.withValues(alpha: 0.6),
                blurRadius: 10,
                spreadRadius: 2,
              ),
            ],
          ),
          child: Center(
            child: Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: aqiColor,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Nút bấm tiện ích trên bản đồ vệ tinh (Phóng to, Thu nhỏ, GPS)
  Widget _buildMapIconButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    Color iconColor = AppColors.textPrimary,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: const Color(0xFF0B1220).withValues(alpha: 0.88),
        borderRadius: BorderRadius.circular(8),
        elevation: 3,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.border),
            ),
            child: Icon(icon, color: iconColor, size: 17),
          ),
        ),
      ),
    );
  }

  /// 4. Thẻ tổng quan chất lượng không khí (Hero AQI Card)
  Widget _buildAqiHeroCard(Color aqiColor, String aqiCategory) {
    final dateFormat = DateFormat('HH:mm - dd/MM/yyyy');
    final updatedTimeStr = dateFormat.format(_environmentData.updatedAt);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Tên vị trí + Thời gian cập nhật gần nhất
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: AppColors.secondary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.place_rounded, color: AppColors.secondary, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _environmentData.locationName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Cập nhật: $updatedTimeStr (Open-Meteo)',
                      style: const TextStyle(color: AppColors.textMuted, fontSize: 10.5),
                    ),
                  ],
                ),
              ),
              // Badge trạng thái AQI
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: aqiColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: aqiColor.withValues(alpha: 0.6)),
                ),
                child: Text(
                  aqiCategory,
                  style: TextStyle(color: aqiColor, fontWeight: FontWeight.w800, fontSize: 11.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Số liệu AQI lớn chính giữa
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Đồng hồ/Khối AQI số
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: aqiColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: aqiColor.withValues(alpha: 0.4), width: 1.5),
                ),
                child: Column(
                  children: [
                    const Text(
                      'US AQI',
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 10.5, fontWeight: FontWeight.w600),
                    ),
                    Text(
                      '${_environmentData.aqi}',
                      style: TextStyle(
                        color: aqiColor,
                        fontSize: 34,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -1,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),

              // Nhận định sức khỏe môi trường
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _environmentData.advice,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      EnvironmentData.getAqiDescription(_environmentData.aqi),
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 11,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 5. Thời tiết & Vi khí hậu (Nhiệt độ, Độ ẩm, Gió) - Gọn gàng, cân đối
  Widget _buildWeatherRow() {
    return Row(
      children: [
        Expanded(
          child: _buildWeatherMetricCard(
            icon: Icons.thermostat_rounded,
            color: AppColors.warning,
            label: 'Nhiệt độ',
            valueNum: _environmentData.temperature.toStringAsFixed(1),
            unit: '°C',
            status: _environmentData.temperature > 35 ? 'Nóng bức' : (_environmentData.temperature < 18 ? 'Se lạnh' : 'Mát mẻ'),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _buildWeatherMetricCard(
            icon: Icons.water_drop_rounded,
            color: AppColors.secondary,
            label: 'Độ ẩm',
            valueNum: '${_environmentData.humidity}',
            unit: '%',
            status: _environmentData.humidity > 80 ? 'Ẩm ướt' : 'Dễ chịu',
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _buildWeatherMetricCard(
            icon: Icons.air_rounded,
            color: AppColors.primary,
            label: 'Tốc độ gió',
            valueNum: _environmentData.windSpeed.toStringAsFixed(1),
            unit: 'km/h',
            status: _environmentData.windSpeed > 20 ? 'Gió mạnh' : 'Gió nhẹ',
          ),
        ),
      ],
    );
  }

  Widget _buildWeatherMetricCard({
    required IconData icon,
    required Color color,
    required String label,
    required String valueNum,
    required String unit,
    required String status,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 15),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          RichText(
            text: TextSpan(
              text: valueNum,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 16.5,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.2,
              ),
              children: [
                TextSpan(
                  text: unit,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 5),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(5),
            ),
            child: Text(
              status,
              style: TextStyle(
                color: color,
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 6. Lưới chi tiết 6 chỉ số ô nhiễm (PM2.5, PM10, CO, NO2, O3, SO2) - Tinh gọn, Cân bằng chuẩn Y tế
  Widget _buildPollutantsGrid() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.blur_on_rounded, color: AppColors.secondary, size: 18),
            SizedBox(width: 6),
            Text(
              'Chi Tiết Chất Gây Ô Nhiễm Không Khí',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 2.15,
          children: [
            _buildPollutantItem(
              name: 'Bụi mịn PM2.5',
              valueNum: _environmentData.pm25.toStringAsFixed(1),
              unit: 'µg/m³',
              standard: 'Chuẩn WHO: < 15 µg/m³',
              isWarning: _environmentData.pm25 > 25,
            ),
            _buildPollutantItem(
              name: 'Bụi PM10',
              valueNum: _environmentData.pm10.toStringAsFixed(1),
              unit: 'µg/m³',
              standard: 'Chuẩn WHO: < 45 µg/m³',
              isWarning: _environmentData.pm10 > 50,
            ),
            _buildPollutantItem(
              name: 'Khí CO (Carbon)',
              valueNum: _environmentData.co.toStringAsFixed(0),
              unit: 'µg/m³',
              standard: 'Chuẩn WHO: < 4.000 µg/m³',
              isWarning: _environmentData.co > 4000,
            ),
            _buildPollutantItem(
              name: 'Khí NO₂ (Nitrogen)',
              valueNum: _environmentData.no2.toStringAsFixed(1),
              unit: 'µg/m³',
              standard: 'Chuẩn WHO: < 25 µg/m³',
              isWarning: _environmentData.no2 > 40,
            ),
            _buildPollutantItem(
              name: 'Khí O₃ (Ozone)',
              valueNum: _environmentData.o3.toStringAsFixed(1),
              unit: 'µg/m³',
              standard: 'Chuẩn WHO: < 100 µg/m³',
              isWarning: _environmentData.o3 > 100,
            ),
            _buildPollutantItem(
              name: 'Khí SO₂ (Sulphur)',
              valueNum: _environmentData.so2.toStringAsFixed(1),
              unit: 'µg/m³',
              standard: 'Chuẩn WHO: < 40 µg/m³',
              isWarning: _environmentData.so2 > 40,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPollutantItem({
    required String name,
    required String valueNum,
    required String unit,
    required String standard,
    required bool isWarning,
  }) {
    final statusColor = isWarning ? AppColors.warning : AppColors.success;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: isWarning ? AppColors.warning.withValues(alpha: 0.5) : AppColors.border,
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // 1. Tên chỉ số & Chấm trạng thái phát sáng
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: statusColor,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: statusColor.withValues(alpha: 0.6),
                      blurRadius: 4,
                    ),
                  ],
                ),
              ),
            ],
          ),

          // 2. Con số nổi bật + Đơn vị đo gọn gàng
          RichText(
            text: TextSpan(
              text: valueNum,
              style: TextStyle(
                color: isWarning ? AppColors.warning : AppColors.textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.2,
              ),
              children: [
                TextSpan(
                  text: ' $unit',
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),

          // 3. Chuẩn WHO cân bằng đồng đều giữa các thẻ
          Text(
            standard,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 9.5,
              fontWeight: FontWeight.w400,
            ),
          ),
        ],
      ),
    );
  }

  /// 7. Biểu đồ xu hướng AQI theo giờ (Hourly AQI Forecast)
  Widget _buildHourlyAqiSection() {
    final hourly = _environmentData.hourlyAqi;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(Icons.timeline_rounded, color: AppColors.secondary, size: 18),
                  SizedBox(width: 6),
                  Text(
                    'Dự Báo AQI Theo Giờ',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              Text(
                '24 giờ tới',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 11),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Danh sách thẻ AQI cuộn ngang theo giờ
          SizedBox(
            height: 98,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: hourly.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final item = hourly[index];
                final hourStr = DateFormat('HH:mm').format(item.time);
                final itemColor = EnvironmentData.getAqiColor(item.aqi);

                return Container(
                  width: 68,
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 5),
                  decoration: BoxDecoration(
                    color: AppColors.cardElevated,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: itemColor.withValues(alpha: 0.35)),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        hourStr,
                        style: const TextStyle(color: AppColors.textSecondary, fontSize: 10.5, fontWeight: FontWeight.w500),
                      ),
                      Text(
                        '${item.aqi}',
                        style: TextStyle(
                          color: itemColor,
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                        decoration: BoxDecoration(
                          color: itemColor.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          EnvironmentData.getAqiCategory(item.aqi),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: itemColor, fontSize: 9, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  /// 8. Trợ lý Y tế Môi trường AI (AI Environment Advisor)
  Widget _buildAiAdvisorCard() {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.aiAccent.withValues(alpha: 0.4), width: 1.2),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.card,
            AppColors.aiAccent.withValues(alpha: 0.08),
          ],
        ),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Card
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.aiAccent.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.auto_awesome_rounded, color: AppColors.aiAccent, size: 20),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'AI Environment Advisor',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                      ),
                    ),
                    Text(
                      'Trợ lý Y tế Môi trường & Tim mạch cá nhân',
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 10.5),
                    ),
                  ],
                ),
              ),
              // Nút bấm kích hoạt AI
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.aiAccent,
                  foregroundColor: const Color(0xFF0B1220),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  elevation: 0,
                ),
                onPressed: _isAiAnalyzing ? null : _triggerAiAdvisory,
                icon: _isAiAnalyzing
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF0B1220)),
                      )
                    : const Icon(Icons.psychology_rounded, size: 16),
                label: Text(
                  _isAiAnalyzing ? 'Đang phân tích...' : 'Phân tích AI',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 11.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Nội dung kết quả phân tích AI
          if (_aiAdvisoryText != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.cardElevated,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: Text(
                _aiAdvisoryText!,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 12.5,
                  height: 1.5,
                ),
              ),
            )
          else
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.cardElevated.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border.withValues(alpha: 0.5)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.info_outline_rounded, color: AppColors.aiAccent, size: 18),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Nhấn "Phân tích AI" để nhận lời khuyên y tế cá nhân hóa về hoạt động ngoài trời, rủi ro tim mạch và thời điểm an toàn dựa trên tiền sử bệnh án của bạn.',
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 11.5, height: 1.35),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
