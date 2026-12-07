import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/medical_profile.dart';
import '../services/firebase_service.dart';
import '../widgets/app_design_system.dart';
import '../utils/vietnamese_telex_formatter.dart';

/// Màn hình Hồ sơ Sức khỏe Cá nhân & Bệnh lý nền (ProfileScreen)
/// Thiết kế chuẩn Modern Healthcare + AI Dashboard + Premium Dark Mode
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  late TextEditingController _nameController;
  late TextEditingController _ageController;
  late TextEditingController _heightController;
  late TextEditingController _weightController;

  String _gender = 'Nam';
  List<String> _selectedConditions = [];
  bool _isLoading = true;

  // Danh mục các bệnh lý nền phổ biến trong tim mạch
  static const List<String> _commonConditions = [
    'Tiểu đường',
    'Mỡ máu cao',
    'Gút (Gout)',
    'Bệnh tim mạch',
    'Huyết áp di truyền',
    'Bệnh thận',
    'Xơ vữa động mạch',
  ];

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController();
    _ageController = TextEditingController();
    _heightController = TextEditingController();
    _weightController = TextEditingController();
    _loadProfileData();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _ageController.dispose();
    _heightController.dispose();
    _weightController.dispose();
    super.dispose();
  }

  Future<void> _loadProfileData() async {
    final currentUid = FirebaseService().currentUserId;
    final profile = await MedicalProfile.loadFromPrefs(currentUid);
    if (mounted) {
      setState(() {
        _nameController.text = profile.fullName;
        _ageController.text = profile.age.toString();
        _heightController.text = profile.height.toStringAsFixed(0);
        _weightController.text = profile.weight.toStringAsFixed(0);
        _gender = profile.gender;
        _selectedConditions = List<String>.from(profile.conditions);
        _isLoading = false;
      });
    }
  }

  /// Tính toán BMI trực tiếp theo thời gian thực (Live BMI)
  double get _currentBmi {
    final h = double.tryParse(_heightController.text.trim()) ?? 0;
    final w = double.tryParse(_weightController.text.trim()) ?? 0;
    if (h <= 0) return 0.0;
    final m = h / 100;
    return w / (m * m);
  }

  String get _currentBmiCategory {
    final val = _currentBmi;
    if (val <= 0) return 'Chưa xác định';
    if (val < 18.5) return 'Thiếu cân';
    if (val < 23.0) return 'Bình thường';
    if (val < 25.0) return 'Thừa cân';
    return 'Béo phì';
  }

  Color get _currentBmiColor {
    final val = _currentBmi;
    if (val <= 0) return AppColors.textSecondary;
    if (val < 18.5) return AppColors.secondary; // Cyan
    if (val < 23.0) return AppColors.success; // Xanh lá
    if (val < 25.0) return AppColors.warning; // Vàng
    return AppColors.danger; // Đỏ hồng
  }

  Future<void> _saveProfile() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final updated = MedicalProfile(
      fullName: _nameController.text.trim(),
      age: int.tryParse(_ageController.text.trim()) ?? 50,
      gender: _gender,
      height: double.tryParse(_heightController.text.trim()) ?? 170.0,
      weight: double.tryParse(_weightController.text.trim()) ?? 70.0,
      conditions: _selectedConditions,
    );

    final currentUid = FirebaseService().currentUserId;
    await updated.saveToPrefs(currentUid);
    await FirebaseService().saveUserProfileToCloud(updated);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.cardElevated,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: AppColors.primary, width: 1),
          ),
          content: const Row(
            children: [
              Icon(Icons.check_circle_rounded, color: AppColors.primary, size: 20),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Đã cập nhật Hồ sơ Sức khỏe thành công!',
                  style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),
      );
      Navigator.pop(context, updated);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const CustomAppBar(
        title: 'Hồ Sơ Y Tế & Thể Trạng',
        subtitle: 'Thông tin cá nhân hóa cho Cố vấn AI',
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
          : SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // === 1. THẺ BMI THỜI GIAN THỰC ===
                    _buildBmiLiveCard(),
                    const SizedBox(height: 20),

                    // === 2. NHÓM THÔNG TIN CÁ NHÂN ===
                    const AppSectionHeader(title: 'Thông Tin Cơ Bản'),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Họ và tên bệnh nhân',
                          style: TextStyle(color: AppColors.textPrimary, fontSize: 15, fontWeight: FontWeight.w700),
                        ),
                        GestureDetector(
                          onTap: () async {
                            final data = await Clipboard.getData('text/plain');
                            if (data?.text != null && data!.text!.trim().isNotEmpty) {
                              setState(() {
                                _nameController.text = data.text!.trim();
                              });
                            }
                          },
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.paste_rounded, color: AppColors.secondary, size: 14),
                              SizedBox(width: 4),
                              Text(
                                'Dán từ bộ nhớ tạm',
                                style: TextStyle(color: AppColors.secondary, fontSize: 12.5, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _buildInputField(
                      controller: _nameController,
                      label: 'Họ và tên',
                      hintText: 'Ví dụ: Phan Thị Thanh Vân',
                      icon: Icons.person_rounded,
                      inputFormatters: const [VietnameseTelexFormatter()],
                      suffixIcon: _nameController.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded, color: AppColors.textSecondary, size: 18),
                              onPressed: () => setState(() => _nameController.clear()),
                            )
                          : null,
                      onChanged: (_) => setState(() {}),
                      validator: (v) => (v == null || v.trim().isEmpty) ? 'Vui lòng nhập họ tên' : null,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _buildInputField(
                            controller: _ageController,
                            label: 'Tuổi',
                            icon: Icons.cake_rounded,
                            keyboardType: TextInputType.number,
                            validator: (v) {
                              final val = int.tryParse(v ?? '');
                              if (val == null || val <= 0 || val > 120) return 'Tuổi không hợp lệ';
                              return null;
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(child: _buildGenderSelector()),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _buildInputField(
                            controller: _heightController,
                            label: 'Chiều cao (cm)',
                            icon: Icons.height_rounded,
                            keyboardType: TextInputType.number,
                            onChanged: (_) => setState(() {}),
                            validator: (v) {
                              final val = double.tryParse(v ?? '');
                              if (val == null || val < 50 || val > 250) return 'Sai cm';
                              return null;
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _buildInputField(
                            controller: _weightController,
                            label: 'Cân nặng (kg)',
                            icon: Icons.fitness_center_rounded,
                            keyboardType: TextInputType.number,
                            onChanged: (_) => setState(() {}),
                            validator: (v) {
                              final val = double.tryParse(v ?? '');
                              if (val == null || val < 20 || val > 300) return 'Sai kg';
                              return null;
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),

                    // === 3. NHÓM TIỀN SỬ BỆNH LÝ NỀN ===
                    const AppSectionHeader(title: 'Tiền Sử Bệnh Nền & Nguy Cơ'),
                    const SizedBox(height: 4),
                    const Text(
                      'Dữ liệu sẽ được gửi kèm đến AI Gemini để cá nhân hóa chuẩn xác lời khuyên tim mạch.',
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                    ),
                    const SizedBox(height: 12),
                    _buildConditionCheckboxes(),
                    const SizedBox(height: 28),

                    // === 4. NÚT LƯU HỒ SƠ (XANH NGỌC #2DD4BF) ===
                    SizedBox(
                      width: double.infinity,
                      child: AppPrimaryButton(
                        label: 'Lưu Hồ Sơ Sức Khỏe',
                        icon: Icons.bookmark_added_rounded,
                        onPressed: _saveProfile,
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
    );
  }

  /// Thẻ BMI thời gian thực sắc nét
  Widget _buildBmiLiveCard() {
    final bmi = _currentBmi;
    final cat = _currentBmiCategory;
    final col = _currentBmiColor;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: col.withOpacity(0.4), width: 1.2),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: col.withOpacity(0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.speed_rounded, color: col, size: 28),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Chỉ số BMI cơ thể',
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 13, fontWeight: FontWeight.w500),
                    ),
                    AppStatusBadge(text: cat, color: col),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  bmi > 0 ? bmi.toStringAsFixed(1) : '--',
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 26,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  bmi < 18.5
                      ? 'Dưới chuẩn cân nặng, cần tăng cường dinh dưỡng.'
                      : (bmi < 23.0
                          ? 'Thể trạng lý tưởng! Hãy tiếp tục duy trì chế độ này.'
                          : (bmi < 25.0
                              ? 'Hơi thừa cân, tăng nguy cơ áp lực mạch máu.'
                              : 'Béo phì, cần tư vấn chuyên khoa để giảm tải cho tim.')),
                  style: TextStyle(color: col.withOpacity(0.9), fontSize: 11.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInputField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    String? hintText,
    Widget? suffixIcon,
    TextInputType keyboardType = TextInputType.text,
    List<TextInputFormatter>? inputFormatters,
    void Function(String)? onChanged,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      enableSuggestions: false,
      autocorrect: false,
      style: const TextStyle(color: AppColors.textPrimary, fontSize: 16, fontWeight: FontWeight.w600),
      onChanged: onChanged,
      validator: validator,
      decoration: InputDecoration(
        labelText: label,
        hintText: hintText,
        labelStyle: const TextStyle(color: AppColors.textSecondary, fontSize: 15, fontWeight: FontWeight.w600),
        hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 14),
        prefixIcon: Icon(icon, color: AppColors.primary, size: 22),
        suffixIcon: suffixIcon,
        filled: true,
        fillColor: AppColors.cardElevated,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.border, width: 1.2),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.border, width: 1.2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.8),
        ),
      ),
    );
  }

  Widget _buildGenderSelector() {
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: AppColors.cardElevated,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: ['Nam', 'Nữ'].map((g) {
          final isSelected = _gender == g;
          return Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _gender = g),
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
                decoration: BoxDecoration(
                  color: isSelected ? AppColors.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Center(
                  child: Text(
                    g,
                    style: TextStyle(
                      color: isSelected ? const Color(0xFF0B1220) : AppColors.textSecondary,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildConditionCheckboxes() {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: _commonConditions.map((cond) {
          final isChecked = _selectedConditions.contains(cond);
          return Theme(
            data: ThemeData.dark().copyWith(
              unselectedWidgetColor: AppColors.textSecondary,
            ),
            child: CheckboxListTile(
              activeColor: AppColors.primary,
              checkColor: const Color(0xFF0B1220),
              dense: true,
              title: Text(
                cond,
                style: TextStyle(
                  color: isChecked ? AppColors.textPrimary : AppColors.textSecondary,
                  fontWeight: isChecked ? FontWeight.w700 : FontWeight.normal,
                  fontSize: 13.5,
                ),
              ),
              value: isChecked,
              onChanged: (val) {
                setState(() {
                  if (val == true) {
                    _selectedConditions.add(cond);
                  } else {
                    _selectedConditions.remove(cond);
                  }
                });
              },
            ),
          );
        }).toList(),
      ),
    );
  }
}
