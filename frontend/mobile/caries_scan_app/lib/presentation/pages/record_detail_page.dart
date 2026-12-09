import 'package:caries_scan_app/models/record_model.dart';
import 'package:caries_scan_app/presentation/theme/app_colors.dart';
import 'package:caries_scan_app/presentation/widgets/app_card.dart';
import 'package:caries_scan_app/presentation/widgets/checkerboard_box.dart';
import 'package:caries_scan_app/presentation/widgets/export_record_bottom_sheet.dart';
import 'package:caries_scan_app/presentation/widgets/full_screen_image_viewer.dart';
import 'package:caries_scan_app/presentation/widgets/primary_app_button.dart';
import 'package:caries_scan_app/services/api_service.dart';
import 'package:caries_scan_app/services/pdf_export_service.dart';
import 'package:flutter/material.dart';

/// [RecordDetailPage] หน้ารายละเอียดผลการตรวจ (ดึงข้อมูลผ่าน GET /api/v1/records/:id)
class RecordDetailPage extends StatefulWidget {
  final int? recordId;
  final String recordTitle;
  final VoidCallback? onBack;

  const RecordDetailPage({
    this.recordId,
    this.recordTitle = 'ผลการตรวจ',
    this.onBack,
    super.key,
  });

  @override
  State<RecordDetailPage> createState() => _RecordDetailPageState();
}

class _RecordDetailPageState extends State<RecordDetailPage> {
  bool _isLoading = false;
  String? _errorMessage;
  RecordModel? _record;
  int _activeImageIndex = 0;

  @override
  void initState() {
    super.initState();
    if (widget.recordId != null) {
      _fetchRecordDetail(widget.recordId!);
    }
  }

  /// ดึงข้อมูลรายละเอียดผลการตรวจรายรอบ
  Future<void> _fetchRecordDetail(int id) async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final record = await ApiService.instance.getRecordDetail(id);
      if (mounted) {
        setState(() {
          _record = record;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = _record != null
        ? 'ผลการตรวจครั้งที่ ${_record!.id}'
        : widget.recordTitle;

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 12.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Custom Header Bar with Back Button
              Row(
                children: [
                  GestureDetector(
                    onTap: widget.onBack ?? () => Navigator.maybePop(context),
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(0xFFE5E5EA),
                          width: 1.2,
                        ),
                      ),
                      child: const Icon(
                        Icons.chevron_left_rounded,
                        size: 28,
                        color: Colors.black87,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Center(
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: Colors.black,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 44), // Placeholder to balance back button
                ],
              ),
              const SizedBox(height: 20),

              // Scrollable Body Content
              Expanded(
                child: _buildBody(),
              ),

              // Export Button using PrimaryAppButton
              PrimaryAppButton(
                text: 'Export this record',
                padding: const EdgeInsets.symmetric(vertical: 20),
                onPressed: (_record == null && widget.recordId == null)
                    ? null
                    : () {
                        final targetId = _record?.id ?? widget.recordId!;
                        showExportRecordBottomSheet(
                          context,
                          recordTitle: title,
                          onSavePdf: () =>
                              PdfExportService.exportAndShareTeethPdf(targetId),
                          onCopyLink: () =>
                              PdfExportService.copyTeethShareLink(targetId),
                          onRevokeLink: () =>
                              PdfExportService.revokeTeethShareLink(targetId),
                        );
                      },
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    }

    if (_errorMessage != null && _record == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 50, color: Colors.redAccent),
            const SizedBox(height: 12),
            Text(
              'เกิดข้อผิดพลาดในการโหลดข้อมูล: $_errorMessage',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.black54),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () {
                if (widget.recordId != null) {
                  _fetchRecordDetail(widget.recordId!);
                }
              },
              child: const Text('ลองใหม่อีกครั้ง'),
            ),
          ],
        ),
      );
    }

    final images = _record?.recordImages ?? [];
    final assessments = _record?.toothAssessments ?? [];

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Image Preview (รองรับทั้งภาพเดียวและหลายภาพ)
          _buildImagePreview(images),
          const SizedBox(height: 24),

          // Section Title
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'ตำแหน่งที่ตรวจพบทั้งหมด (${assessments.length})',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.black87,
                ),
              ),
              if (_record != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'คะแนน: ${_record!.score}/100',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primary,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),

          // Severity Detection Cards
          if (assessments.isNotEmpty) ...[
            ...assessments.map(_buildAssessmentCard),
          ] else ...[
            _buildDetectionCard('ไม่พบรอยโรคฟันผุ'),
          ],
          const SizedBox(height: 16),

          // Medical Disclaimer (Clinical Compliance)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFBEB),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFFDE68A)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.info_outline_rounded,
                  color: Color(0xFFD97706),
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'ข้อจำกัดความรับผิดชอบทางการแพทย์: ผลลัพธ์นี้เป็นเพียงการคัดกรองเบื้องต้นด้วย AI เท่านั้น ไม่ใช่การวินิจฉัยโรคทางคลินิก กรุณาพบทันตแพทย์เพื่อตรวจวินิจฉัยอย่างละเอียด',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.amber.shade900,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  /// แสดงตัวอย่างรูปภาพสแกน (รองรับการเลื่อนดูและแตะเพื่อดูรูปเต็มจอ)
  Widget _buildImagePreview(List<RecordImageModel> images) {
    if (images.isEmpty) {
      return const SizedBox(
        height: 260,
        width: double.infinity,
        child: CheckerboardBox(borderRadius: 24),
      );
    }

    final resolvedUrls = images
        .map((img) => ApiService.resolveImageUrl(img.imageUrl))
        .toList();

    if (images.length == 1) {
      return GestureDetector(
        onTap: () => openFullScreenImageViewer(
          context,
          imageUrls: resolvedUrls,
          initialIndex: 0,
        ),
        child: SizedBox(
          height: 260,
          width: double.infinity,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: Image.network(
              resolvedUrls.first,
              fit: BoxFit.cover,
              errorBuilder: (_, error, stackTrace) =>
                  const CheckerboardBox(borderRadius: 24),
            ),
          ),
        ),
      );
    }

    // กรณีมีหลายภาพ (3 ภาพ) ให้สามารถเลื่อนดูได้ และแตะดูเต็มจอได้
    return Column(
      children: [
        SizedBox(
          height: 250,
          child: PageView.builder(
            itemCount: images.length,
            onPageChanged: (index) {
              setState(() {
                _activeImageIndex = index;
              });
            },
            itemBuilder: (context, index) {
              return GestureDetector(
                onTap: () => openFullScreenImageViewer(
                  context,
                  imageUrls: resolvedUrls,
                  initialIndex: index,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4.0),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: Image.network(
                      resolvedUrls[index],
                      fit: BoxFit.cover,
                      errorBuilder: (_, error, stackTrace) =>
                          const CheckerboardBox(borderRadius: 24),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 10),
        // Dots Indicator
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(images.length, (index) {
            final isActive = index == _activeImageIndex;
            return Container(
              margin: const EdgeInsets.symmetric(horizontal: 4),
              width: isActive ? 18 : 7,
              height: 7,
              decoration: BoxDecoration(
                color: isActive ? AppColors.primary : Colors.grey.shade300,
                borderRadius: BorderRadius.circular(4),
              ),
            );
          }),
        ),
      ],
    );
  }

  /// แสดง Card รายซี่ที่มีข้อมูลจาก API
  Widget _buildAssessmentCard(ToothAssessmentModel assessment) {
    Color badgeColor;
    Color badgeTextColor;
    String badgeTitle;

    switch (assessment.severity.toLowerCase()) {
      case 'initial':
        badgeColor = const Color(0xFFFEF3C7);
        badgeTextColor = const Color(0xFFD97706);
        badgeTitle = 'ระยะเริ่มต้น';
        break;
      case 'moderate':
        badgeColor = const Color(0xFFFFEDD5);
        badgeTextColor = const Color(0xFFEA580C);
        badgeTitle = 'ระยะปานกลาง';
        break;
      case 'advance':
        badgeColor = const Color(0xFFFEE2E2);
        badgeTextColor = const Color(0xFFDC2626);
        badgeTitle = 'ระยะลุกลาม';
        break;
      default:
        badgeColor = Colors.grey.shade100;
        badgeTextColor = Colors.black87;
        badgeTitle = assessment.severity;
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 14.0),
      child: AppCard(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        borderRadius: 22,
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Text(
                  '#${assessment.number}',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'ฟันซี่ที่ ${assessment.number}',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    assessment.severityLabel,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: Colors.grey.shade700,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: badgeColor,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                badgeTitle,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: badgeTextColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetectionCard(String title) {
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
      borderRadius: 26,
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: Colors.black87,
        ),
      ),
    );
  }
}
