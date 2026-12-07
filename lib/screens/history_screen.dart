import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:diacritic/diacritic.dart';
import '../models/blood_pressure_record.dart';
import '../models/blood_pressure_evaluation.dart';
import '../services/sqlite_service.dart';
import '../services/firebase_service.dart';
import '../widgets/app_design_system.dart';

/// Extension hỗ trợ tìm kiếm Tiếng Việt không dấu thông minh
extension VietnameseSearchStringExtension on String {
  /// Chuyển chuỗi về dạng chữ thường không dấu (Ví dụ: "Chóng mặt" -> "chong mat")
  String toSearchableText() {
    return removeDiacritics(trim().toLowerCase());
  }

  /// Kiểm tra xem chuỗi có chứa từ khóa tìm kiếm (bất kể có dấu hay không dấu)
  bool matchesSearchQuery(String query) {
    if (query.trim().isEmpty) return true;
    final normalizedSource = toSearchableText();
    final normalizedQuery = query.toSearchableText();
    return normalizedSource.contains(normalizedQuery);
  }
}

/// Helper ánh xạ màu trạng thái sức khỏe theo chuẩn thiết kế
Color _getEvaluationColor(BloodPressureEvaluation eval) {
  if (eval.isCritical || eval.status.contains('Nguy hiểm') || eval.status.contains('Cao độ 2')) {
    return AppColors.danger;
  }
  if (eval.status.contains('Cao độ 1') || eval.status.contains('Hơi cao')) {
    return AppColors.warning;
  }
  if (eval.status.contains('Bình thường')) {
    return AppColors.success;
  }
  return AppColors.secondary;
}

/// Màn hình Quản lý Lịch sử Đo & Tìm kiếm Thông minh (HistoryScreen)
/// Chuẩn Modern Healthcare + AI Dashboard + Premium Dark Mode
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final SqliteService _sqliteService = SqliteService();
  final TextEditingController _searchController = TextEditingController();

  List<BloodPressureRecord> _allRecords = [];
  List<BloodPressureRecord> _filteredRecords = [];
  bool _isLoading = true;

  // Bộ lọc khoảng ngày (Date Range)
  DateTimeRange? _selectedDateRange;

  @override
  void initState() {
    super.initState();
    _loadHistory();
    _searchController.addListener(_applyFilter);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    setState(() => _isLoading = true);
    final list = await _sqliteService.getAllBloodPressureRecords();
    // Đảo ngược để hiển thị lần đo mới nhất lên đầu danh sách
    final reversed = list.reversed.toList();
    if (mounted) {
      setState(() {
        _allRecords = reversed;
        _filteredRecords = reversed;
        _isLoading = false;
      });
    }
  }

  /// Áp dụng đồng thời bộ lọc từ khóa (Tiếng Việt không dấu) và bộ lọc ngày tháng
  void _applyFilter() {
    final query = _searchController.text.trim();

    setState(() {
      _filteredRecords = _allRecords.where((record) {
        // 1. Kiểm tra bộ lọc khoảng ngày
        if (_selectedDateRange != null) {
          final start = DateTime(
            _selectedDateRange!.start.year,
            _selectedDateRange!.start.month,
            _selectedDateRange!.start.day,
          );
          final end = DateTime(
            _selectedDateRange!.end.year,
            _selectedDateRange!.end.month,
            _selectedDateRange!.end.day,
            23,
            59,
            59,
          );
          if (record.timestamp.isBefore(start) || record.timestamp.isAfter(end)) {
            return false;
          }
        }

        // 2. Kiểm tra tìm kiếm Tiếng Việt không dấu (trong Ghi chú hoặc ngày tháng)
        if (query.isEmpty) return true;

        final bool matchesNote = record.note.matchesSearchQuery(query);
        final bool matchesDate = DateFormat('dd/MM/yyyy').format(record.timestamp).contains(query);
        final bool matchesBp = '${record.systolic}/${record.diastolic}'.contains(query);
        final bool matchesStatus = record.classification.matchesSearchQuery(query);

        return matchesNote || matchesDate || matchesBp || matchesStatus;
      }).toList();
    });
  }

  /// Mở hộp thoại chọn khoảng ngày (Date Range Picker)
  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: now.add(const Duration(days: 1)),
      initialDateRange: _selectedDateRange ??
          DateTimeRange(
            start: now.subtract(const Duration(days: 7)),
            end: now,
          ),
      builder: (context, child) {
        return Theme(
          data: ThemeData.dark().copyWith(
            scaffoldBackgroundColor: AppColors.background,
            colorScheme: const ColorScheme.dark(
              primary: AppColors.primary,
              onPrimary: Color(0xFF0B1220),
              surface: AppColors.card,
              onSurface: AppColors.textPrimary,
            ),
            dialogBackgroundColor: AppColors.card,
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() {
        _selectedDateRange = picked;
      });
      _applyFilter();
    }
  }

  void _clearDateRange() {
    setState(() {
      _selectedDateRange = null;
    });
    _applyFilter();
  }

  Future<void> _deleteRecord(BloodPressureRecord record) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cardElevated,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Xóa Bản Ghi Này?', style: TextStyle(color: AppColors.textPrimary, fontSize: 16, fontWeight: FontWeight.bold)),
        content: Text(
          'Bạn có chắc chắn muốn xóa bản ghi đo ${record.systolic}/${record.diastolic} mmHg (ngày ${DateFormat('dd/MM/yyyy HH:mm').format(record.timestamp)}) khỏi lịch sử của tài khoản này không?',
          style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy', style: TextStyle(color: AppColors.textSecondary)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Xóa', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await _sqliteService.deleteBloodPressureRecord(record.id);
      await _loadHistory();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: AppColors.cardElevated,
            content: Text('Đã xóa bản ghi thành công.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final dateFormat = DateFormat('dd/MM/yyyy • HH:mm');
    final activeUserName = FirebaseService().userDisplayName;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: CustomAppBar(
        title: 'Lịch Sử Đo Huyết Áp',
        subtitle: 'Tài khoản: $activeUserName • ${_allRecords.length} lần đo',
      ),
      body: Column(
        children: [
          // === THANH TÌM KIẾM TIẾNG VIỆT KHÔNG DẤU & NÚT LỌC NGÀY ===
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    height: 48,
                    decoration: BoxDecoration(
                      color: AppColors.card,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: TextField(
                      controller: _searchController,
                      style: const TextStyle(color: AppColors.textPrimary, fontSize: 13.5),
                      decoration: InputDecoration(
                        hintText: 'Tìm theo triệu chứng, chỉ số, ngày...',
                        hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 12.5),
                        prefixIcon: const Icon(Icons.search_rounded, color: AppColors.primary, size: 20),
                        suffixIcon: _searchController.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear_rounded, color: AppColors.textSecondary, size: 18),
                                onPressed: () {
                                  _searchController.clear();
                                  _applyFilter();
                                },
                              )
                            : null,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        contentPadding: const EdgeInsets.symmetric(vertical: 13),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),

                // Nút chọn ngày lọc (Date Range)
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: _pickDateRange,
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      height: 48,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: _selectedDateRange != null
                            ? AppColors.primary.withOpacity(0.15)
                            : AppColors.card,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: _selectedDateRange != null ? AppColors.primary : AppColors.border,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.date_range_rounded,
                            color: _selectedDateRange != null ? AppColors.primary : AppColors.textSecondary,
                            size: 20,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _selectedDateRange != null ? 'Đang lọc' : 'Ngày',
                            style: TextStyle(
                              color: _selectedDateRange != null ? AppColors.primary : AppColors.textSecondary,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Banner hiển thị khoảng ngày đang lọc (nếu có)
          if (_selectedDateRange != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.cardElevated,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.primary.withOpacity(0.4)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.filter_alt_rounded, color: AppColors.primary, size: 16),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Từ ${DateFormat('dd/MM/yyyy').format(_selectedDateRange!.start)} đến ${DateFormat('dd/MM/yyyy').format(_selectedDateRange!.end)}',
                        style: const TextStyle(color: AppColors.textPrimary, fontSize: 11.5, fontWeight: FontWeight.w600),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: _clearDateRange,
                      child: const Icon(Icons.close_rounded, color: AppColors.textSecondary, size: 16),
                    ),
                  ],
                ),
              ),
            ),

          // === DANH SÁCH LỊCH SỬ BẢN GHI (LISTVIEW) ===
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
                : _filteredRecords.isEmpty
                    ? AppEmptyState(
                        icon: Icons.search_off_rounded,
                        title: 'Không tìm thấy kết quả phù hợp',
                        subtitle: 'Hãy thử thay đổi từ khóa tìm kiếm hoặc đặt lại bộ lọc khoảng ngày.',
                        actionLabel: (_selectedDateRange != null || _searchController.text.isNotEmpty)
                            ? 'Xóa tất cả bộ lọc'
                            : null,
                        onAction: () {
                          _searchController.clear();
                          _clearDateRange();
                        },
                      )
                    : RefreshIndicator(
                        color: AppColors.primary,
                        backgroundColor: AppColors.cardElevated,
                        onRefresh: _loadHistory,
                        child: ListView.builder(
                          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                          itemCount: _filteredRecords.length,
                          itemBuilder: (context, index) {
                          final record = _filteredRecords[index];
                          final eval = evaluateBloodPressure(record.systolic, record.diastolic);
                          final statusColor = _getEvaluationColor(eval);

                          return Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppColors.card,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Hàng 1: Thời gian & Trạng thái phân loại
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Row(
                                      children: [
                                        const Icon(Icons.access_time_rounded, color: AppColors.textSecondary, size: 14),
                                        const SizedBox(width: 6),
                                        Text(
                                          dateFormat.format(record.timestamp),
                                          style: const TextStyle(
                                            color: AppColors.textSecondary,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ),
                                    Row(
                                      children: [
                                        AppStatusBadge(
                                          text: eval.status,
                                          color: statusColor,
                                        ),
                                        const SizedBox(width: 8),
                                        GestureDetector(
                                          onTap: () => _deleteRecord(record),
                                          child: const Icon(Icons.delete_outline_rounded, color: AppColors.textSecondary, size: 18),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),

                                // Hàng 2: Chỉ số Huyết áp & Nhịp tim
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.baseline,
                                  textBaseline: TextBaseline.alphabetic,
                                  children: [
                                    // Tâm thu (Cyan #38BDF8)
                                    Text(
                                      '${record.systolic}',
                                      style: const TextStyle(
                                        color: AppColors.secondary,
                                        fontSize: 26,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: -0.5,
                                      ),
                                    ),
                                    const Text(
                                      ' / ',
                                      style: TextStyle(color: AppColors.textSecondary, fontSize: 20, fontWeight: FontWeight.bold),
                                    ),
                                    // Tâm trương (Lavender #A78BFA)
                                    Text(
                                      '${record.diastolic}',
                                      style: const TextStyle(
                                        color: AppColors.aiAccent,
                                        fontSize: 26,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: -0.5,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    const Text(
                                      'mmHg',
                                      style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                                    ),
                                    const Spacer(),
                                    // Nhịp tim (Teal #2DD4BF)
                                    Row(
                                      children: [
                                        const Icon(Icons.favorite_rounded, color: AppColors.primary, size: 16),
                                        const SizedBox(width: 5),
                                        Text(
                                          '${record.heartRate} BPM',
                                          style: const TextStyle(
                                            color: AppColors.textPrimary,
                                            fontSize: 14,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),

                                // Hàng 3: Ghi chú triệu chứng người dùng (nếu có)
                                if (record.note.isNotEmpty) ...[
                                  const SizedBox(height: 10),
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                    decoration: BoxDecoration(
                                      color: AppColors.cardElevated,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: AppColors.border),
                                    ),
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Icon(Icons.notes_rounded, color: AppColors.primary, size: 15),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Text(
                                            record.note,
                                            style: const TextStyle(
                                              color: AppColors.textPrimary,
                                              fontSize: 12,
                                              fontStyle: FontStyle.italic,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          );
                        },
                      ),
                    ),
          ),
        ],
      ),
    );
  }
}
