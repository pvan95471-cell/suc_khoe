import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import '../models/blood_pressure_record.dart';
import '../models/medical_profile.dart';
import '../services/pdf_export_service.dart';
import '../widgets/app_design_system.dart';

/// Màn hình Xem Trước & Xuất Báo Cáo Y Tế PDF (PdfPreviewScreen)
/// Thiết kế chuẩn Modern Healthcare + AI Dashboard + Premium Dark Mode
class PdfPreviewScreen extends StatelessWidget {
  final List<BloodPressureRecord> records;
  final MedicalProfile profile;
  final DateTimeRange? dateRange;

  const PdfPreviewScreen({
    super.key,
    required this.records,
    required this.profile,
    this.dateRange,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: CustomAppBar(
        title: 'Xem Trước Báo Cáo Y Tế',
        subtitle: '${profile.fullName} • ${records.length} bản ghi đo',
        actions: [
          IconButton(
            icon: const Icon(Icons.share_rounded, color: AppColors.primary),
            tooltip: 'Chia sẻ qua Zalo / Bác sĩ',
            onPressed: () async {
              final bytes = await PdfExportService.generateMedicalReport(
                records: records,
                profile: profile,
                dateRange: dateRange,
              );
              await Printing.sharePdf(
                bytes: bytes,
                filename: 'Bao_Cao_Huyet_Ap_${profile.fullName.replaceAll(' ', '_')}.pdf',
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // Banner thông tin tóm tắt báo cáo
          Container(
            width: double.infinity,
            margin: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.picture_as_pdf_rounded, color: AppColors.primary, size: 18),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Báo cáo: ${profile.fullName}',
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'Sẵn sàng in hoặc gửi trực tiếp cho bác sĩ điều trị',
                        style: TextStyle(color: AppColors.textSecondary, fontSize: 11),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                AppStatusBadge(
                  text: 'PDF',
                  color: AppColors.primary,
                ),
              ],
            ),
          ),

          // Trình hiển thị PDF chuẩn mực
          Expanded(
            child: Container(
              margin: const EdgeInsets.fromLTRB(18, 0, 18, 16),
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: Theme(
                data: ThemeData.dark().copyWith(
                  scaffoldBackgroundColor: AppColors.card,
                  colorScheme: const ColorScheme.dark(
                    primary: AppColors.primary,
                    surface: AppColors.card,
                  ),
                ),
                child: PdfPreview(
                  build: (format) => PdfExportService.generateMedicalReport(
                    records: records,
                    profile: profile,
                    dateRange: dateRange,
                  ),
                  canChangeOrientation: false,
                  canChangePageFormat: false,
                  canDebug: false,
                  pdfFileName: 'Bao_Cao_Huyet_Ap_${profile.fullName.replaceAll(' ', '_')}.pdf',
                  actions: [
                    IconButton(
                      icon: const Icon(Icons.share_rounded, color: AppColors.primary),
                      tooltip: 'Chia sẻ qua Zalo / Bác sĩ',
                      onPressed: () async {
                        final bytes = await PdfExportService.generateMedicalReport(
                          records: records,
                          profile: profile,
                          dateRange: dateRange,
                        );
                        await Printing.sharePdf(
                          bytes: bytes,
                          filename: 'Bao_Cao_Huyet_Ap_${profile.fullName.replaceAll(' ', '_')}.pdf',
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
