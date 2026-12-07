import 'dart:typed_data';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../models/blood_pressure_record.dart';
import '../models/blood_pressure_evaluation.dart';
import '../models/medical_profile.dart';
import 'package:flutter/material.dart' show DateTimeRange;
/// Dịch vụ Xuất Báo Cáo Y Tế Dạng PDF Chuẩn A4 (PDF Export Service)
class PdfExportService {
  /// HÀM XUẤT BÁO CÁO Y TẾ THEO DÕI HUYẾT ÁP (Chuẩn khổ A4, Font Serif Tinos tiếng Việt)
  static Future<Uint8List> generateMedicalReport({
    required List<BloodPressureRecord> records,
    required MedicalProfile profile,
    DateTimeRange? dateRange,
  }) async {
    final pdf = pw.Document();

    // 1. Tải Font Serif Tinos hỗ trợ đầy đủ ký tự Tiếng Việt Unicode
    final tinosRegular = await PdfGoogleFonts.tinosRegular();
    final tinosBold = await PdfGoogleFonts.tinosBold();
    final tinosItalic = await PdfGoogleFonts.tinosItalic();

    final theme = pw.ThemeData.withFont(
      base: tinosRegular,
      bold: tinosBold,
      italic: tinosItalic,
    );

    // 2. Tính toán các chỉ số trung bình (Averages)
    int avgSys = 0;
    int avgDia = 0;
    int avgPulse = 0;
    if (records.isNotEmpty) {
      final totalSys = records.fold<int>(0, (sum, r) => sum + r.systolic);
      final totalDia = records.fold<int>(0, (sum, r) => sum + r.diastolic);
      final totalPulse = records.fold<int>(0, (sum, r) => sum + r.heartRate);
      avgSys = totalSys ~/ records.length;
      avgDia = totalDia ~/ records.length;
      avgPulse = totalPulse ~/ records.length;
    }

    final avgEval = evaluateBloodPressure(avgSys, avgDia);
    final reportDateFormat = DateFormat('dd/MM/yyyy HH:mm');
    final nowFormatted = DateFormat('dd/MM/yyyy').format(DateTime.now());

    // 3. Xây dựng trang PDF khổ A4 chuẩn
    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 36, vertical: 36),
        theme: theme,
        header: (context) => _buildPdfHeader(),
        footer: (context) => _buildPdfFooter(context, nowFormatted),
        build: (context) => [
          pw.SizedBox(height: 10),

          // TIÊU ĐỀ BÁO CÁO
          pw.Center(
            child: pw.Column(
              children: [
                pw.Text(
                  'HỒ SƠ THEO DÕI HUYẾT ÁP & TIM MẠCH',
                  style: pw.TextStyle(
                    fontSize: 18,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.red900,
                  ),
                ),
                pw.SizedBox(height: 4),
                pw.Text(
                  dateRange != null
                      ? 'Giai đoạn theo dõi: ${DateFormat('dd/MM/yyyy').format(dateRange.start)} - ${DateFormat('dd/MM/yyyy').format(dateRange.end)}'
                      : 'Báo cáo tổng hợp quá trình theo dõi tại nhà',
                  style: const pw.TextStyle(fontSize: 11, color: PdfColors.grey700),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 16),

          // KHỐI 1: THÔNG TIN BỆNH NHÂN (HỒ SƠ Y TẾ)
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey400, width: 1),
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
              color: PdfColors.grey100,
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('Họ và tên bệnh nhân: ${profile.fullName}',
                        style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12)),
                    pw.Text('Tuổi: ${profile.age}  |  Giới tính: ${profile.gender}',
                        style: const pw.TextStyle(fontSize: 11)),
                  ],
                ),
                pw.SizedBox(height: 6),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('Chiều cao: ${profile.height.toStringAsFixed(0)} cm  |  Cân nặng: ${profile.weight.toStringAsFixed(0)} kg',
                        style: const pw.TextStyle(fontSize: 11)),
                    pw.Text('Chỉ số BMI: ${profile.bmi.toStringAsFixed(1)} (${profile.bmiCategory})',
                        style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11, color: PdfColors.red800)),
                  ],
                ),
                pw.SizedBox(height: 6),
                pw.Text('Tiền sử bệnh lý nền: ${profile.conditionsFormatted}',
                    style: const pw.TextStyle(fontSize: 11, color: PdfColors.grey800)),
              ],
            ),
          ),
          pw.SizedBox(height: 18),

          // KHỐI 2: BẢNG CHI TIẾT CÁC LẦN ĐO
          pw.Text('CHI TIẾT NHẬT KÝ ĐO HUYẾT ÁP:',
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12)),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headers: [
              'STT',
              'Thời gian đo',
              'Tâm thu\n(mmHg)',
              'Tâm trương\n(mmHg)',
              'Nhịp tim\n(BPM)',
              'Phân loại y tế',
              'Ghi chú triệu chứng',
            ],
            data: List.generate(records.length, (i) {
              final r = records[i];
              final eval = evaluateBloodPressure(r.systolic, r.diastolic);
              return [
                '${i + 1}',
                reportDateFormat.format(r.timestamp),
                '${r.systolic}',
                '${r.diastolic}',
                '${r.heartRate}',
                eval.status,
                r.note.isNotEmpty ? r.note : '--',
              ];
            }),
            border: pw.TableBorder.all(color: PdfColors.grey300),
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10, color: PdfColors.white),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.red800),
            cellStyle: const pw.TextStyle(fontSize: 9.5),
            cellAlignment: pw.Alignment.center,
            cellAlignments: {
              1: pw.Alignment.centerLeft,
              6: pw.Alignment.centerLeft,
            },
            headerHeight: 28,
            cellHeight: 22,
          ),
          pw.SizedBox(height: 18),

          // KHỐI 3: TỔNG HỢP TRUNG BÌNH & KẾT LUẬN
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.red800, width: 1.2),
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
              children: [
                pw.Column(
                  children: [
                    pw.Text('Huyết áp Trung bình', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
                    pw.SizedBox(height: 2),
                    pw.Text('$avgSys / $avgDia mmHg',
                        style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold, color: PdfColors.red900)),
                  ],
                ),
                pw.Column(
                  children: [
                    pw.Text('Nhịp tim TB', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
                    pw.SizedBox(height: 2),
                    pw.Text('$avgPulse BPM',
                        style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold)),
                  ],
                ),
                pw.Column(
                  children: [
                    pw.Text('Đánh giá Tổng thể', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
                    pw.SizedBox(height: 2),
                    pw.Text(avgEval.status,
                        style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: PdfColors.red800)),
                  ],
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 24),

          // KHỐI 4: CHỖ KÝ TÊN BÁC SĨ & BỆNH NHÂN
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(
                children: [
                  pw.Text('Người theo dõi / Bệnh nhân',
                      style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
                  pw.SizedBox(height: 4),
                  pw.Text('(Ký và ghi rõ họ tên)',
                      style: const pw.TextStyle(fontSize: 9, fontStyle: pw.FontStyle.italic, color: PdfColors.grey600)),
                  pw.SizedBox(height: 45),
                  pw.Text(profile.fullName, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
                ],
              ),
              pw.Column(
                children: [
                  pw.Text('Bác sĩ Chuyên khoa Tim mạch',
                      style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
                  pw.SizedBox(height: 4),
                  pw.Text('(Xác nhận & Cho lời khuyên)',
                      style: const pw.TextStyle(fontSize: 9, fontStyle: pw.FontStyle.italic, color: PdfColors.grey600)),
                  pw.SizedBox(height: 45),
                  pw.Text('...................................................',
                      style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey400)),
                ],
              ),
            ],
          ),
        ],
      ),
    );

    return pdf.save();
  }

  static pw.Widget _buildPdfHeader() {
    return pw.Container(
      padding: const pw.EdgeInsets.only(bottom: 8),
      decoration: const pw.BoxDecoration(
        border: pw.Border(bottom: pw.BorderSide(color: PdfColors.red800, width: 2)),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text('SMARTHEALTH - TRỢ LÝ Y TẾ TIM MẠCH',
                  style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11, color: PdfColors.red900)),
              pw.Text('Ứng dụng Theo dõi Huyết áp & Cảnh báo Sức khỏe Thông minh',
                  style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
            ],
          ),
          pw.Text('BÁO CÁO Y KHOA',
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12, color: PdfColors.grey800)),
        ],
      ),
    );
  }

  static pw.Widget _buildPdfFooter(pw.Context context, String date) {
    return pw.Container(
      padding: const pw.EdgeInsets.only(top: 8),
      decoration: const pw.BoxDecoration(
        border: pw.Border(top: pw.BorderSide(color: PdfColors.grey300, width: 0.5)),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text('Ngày in báo cáo: $date', style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey600)),
          pw.Text('Trang ${context.pageNumber} / ${context.pagesCount}',
              style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey600)),
        ],
      ),
    );
  }
}

