import 'package:caries_scan_app/models/tongue_record_model.dart';
import 'package:caries_scan_app/presentation/theme/app_colors.dart';
import 'package:caries_scan_app/presentation/widgets/app_card.dart';
import 'package:caries_scan_app/presentation/widgets/checkerboard_box.dart';
import 'package:caries_scan_app/presentation/widgets/export_record_bottom_sheet.dart';
import 'package:caries_scan_app/presentation/widgets/full_screen_image_viewer.dart';
import 'package:caries_scan_app/presentation/widgets/primary_app_button.dart';
import 'package:caries_scan_app/services/api_service.dart';
import 'package:caries_scan_app/services/pdf_export_service.dart';
import 'package:flutter/material.dart';

/// [TongueRecordDetailPage] หน้ารายละเอียดผลการตรวจสุขภาพลิ้นทั้ง 8 Labels
class TongueRecordDetailPage extends StatefulWidget {
  final int? tongueRecordId;
  final TongueRecordModel? initialRecord;
  final VoidCallback? onBack;

  const TongueRecordDetailPage({
    this.tongueRecordId,
    this.initialRecord,
    this.onBack,
    super.key,
  });

  @override
  State<TongueRecordDetailPage> createState() => _TongueRecordDetailPageState();
}

class _TongueRecordDetailPageState extends State<TongueRecordDetailPage> {
  bool _isLoading = false;
  String? _errorMessage;
  TongueRecordModel? _record;
  int _activeImageIndex = 0;

  @override
  void initState() {
    super.initState();
    _record = widget.initialRecord;
    if (_record == null && widget.tongueRecordId != null) {
      _fetchDetail(widget.tongueRecordId!);
    }
  }

  Future<void> _fetchDetail(int id) async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final record = await ApiService.instance.getTongueRecordDetail(id);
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
        ? 'ผลตรวจลิ้นครั้งที่ ${_record!.id}'
        : 'ผลตรวจสุขภาพลิ้น';

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 12.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header Bar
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
                  const SizedBox(width: 44),
                ],
              ),
              const SizedBox(height: 20),

              Expanded(child: _buildBody()),

              // Export Button using PrimaryAppButton
              PrimaryAppButton(
                text: 'Export this record',
                padding: const EdgeInsets.symmetric(vertical: 20),
                onPressed: (_record == null && widget.tongueRecordId == null)
                    ? null
                    : () {
                        final targetId = _record?.id ?? widget.tongueRecordId!;
                        showExportRecordBottomSheet(
                          context,
                          recordTitle: title,
                          onSavePdf: () =>
                              PdfExportService.exportAndShareTonguePdf(
                                targetId,
                              ),
                          onCopyLink: () =>
                              PdfExportService.copyTongueShareLink(targetId),
                          onRevokeLink: () =>
                              PdfExportService.revokeTongueShareLink(targetId),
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
                if (widget.tongueRecordId != null) {
                  _fetchDetail(widget.tongueRecordId!);
                }
              },
              child: const Text('ลองใหม่อีกครั้ง'),
            ),
          ],
        ),
      );
    }

    final record = _record;
    if (record == null) {
      return const Center(child: Text('ไม่พบข้อมูลผลการตรวจลิ้น'));
    }

    // เรียงให้คุณลักษณะที่ตรวจพบ (isDetected = true) ขึ้นก่อนเพื่อง่ายต่อการสังเกต
    final sortedFeatures = [...record.features]
      ..sort((a, b) {
        if (a.isDetected == b.isDetected) return a.id.compareTo(b.id);
        return a.isDetected ? -1 : 1;
      });

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Tongue Image Preview (Slide ดูได้ทั้งภาพที่มีกรอบ Detect และภาพ Original + กดดูเต็มจอได้)
          _buildImagePreview(record),
          const SizedBox(height: 24),

          // Summary Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'ผลการตรวจจับลิ้น (8 รายการ)',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.black87,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: record.detectedCount > 0
                      ? const Color(0xFFFEF3C7)
                      : const Color(0xFFDCFCE7),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'พบ ${record.detectedCount}/8 ลักษณะ',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                    color: record.detectedCount > 0
                        ? const Color(0xFFD97706)
                        : const Color(0xFF16A34A),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // 8 Tongue Feature Cards
          ...sortedFeatures.map(_buildFeatureCard),

          const SizedBox(height: 8),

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
                    'ข้อจำกัดความรับผิดชอบทางการแพทย์: ผลการจำแนกลักษณะลิ้นนี้เป็นเพียงการคัดกรองเบื้องต้นด้วย AI เท่านั้น ไม่ใช่การวินิจฉัยโรคทางคลินิก กรุณาปรึกษาแพทย์หรือผู้เชี่ยวชาญเพื่อรับคำแนะนำเพิ่มเติม',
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

  /// แสดงรูปภาพแบบเลื่อนซ้าย-ขวา (ภาพที่มีกรอบ Detect + ภาพต้นฉบับ) และแตะดูเต็มจอได้
  Widget _buildImagePreview(TongueRecordModel record) {
    final List<String> imageUrls = [];
    final List<String> captions = [];

    if (record.annotatedImageUrl.isNotEmpty) {
      imageUrls.add(ApiService.resolveImageUrl(record.annotatedImageUrl));
      captions.add('ภาพตรวจจับ AI');
    }
    if (record.imageUrl.isNotEmpty) {
      imageUrls.add(ApiService.resolveImageUrl(record.imageUrl));
      captions.add('ภาพต้นฉบับ');
    }

    if (imageUrls.isEmpty) {
      return const SizedBox(
        height: 250,
        width: double.infinity,
        child: CheckerboardBox(borderRadius: 24),
      );
    }

    return Column(
      children: [
        SizedBox(
          height: 250,
          child: PageView.builder(
            itemCount: imageUrls.length,
            onPageChanged: (index) {
              setState(() {
                _activeImageIndex = index;
              });
            },
            itemBuilder: (context, index) {
              return GestureDetector(
                onTap: () => openFullScreenImageViewer(
                  context,
                  imageUrls: imageUrls,
                  captions: captions,
                  initialIndex: index,
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: imageUrls.length > 1 ? 4.0 : 0.0,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.network(
                          imageUrls[index],
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) =>
                              const CheckerboardBox(borderRadius: 24),
                        ),
                        // ป้ายกำกับมุมซ้ายบน (ภาพตรวจจับ AI / ภาพต้นฉบับ)
                        Positioned(
                          top: 12,
                          left: 12,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.55),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Text(
                              captions[index],
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                        // ไอคอนขยายเต็มจอมุมขวาบน
                        Positioned(
                          top: 12,
                          right: 12,
                          child: Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.55),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.fullscreen_rounded,
                              color: Colors.white,
                              size: 18,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        if (imageUrls.length > 1) ...[
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(imageUrls.length, (index) {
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
      ],
    );
  }

  Widget _buildFeatureCard(TongueFeatureModel feature) {
    final detected = feature.isDetected;
    final pct = (feature.confidence * 100).toStringAsFixed(1);
    final threshPct = (feature.threshold * 100).round();

    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: AppCard(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        borderRadius: 20,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: detected
                    ? const Color(0xFFFFEDD5)
                    : const Color(0xFFDCFCE7),
                shape: BoxShape.circle,
              ),
              child: Icon(
                detected ? Icons.warning_amber_rounded : Icons.check_rounded,
                size: 20,
                color: detected
                    ? const Color(0xFFEA580C)
                    : const Color(0xFF16A34A),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    feature.thaiTitle,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    feature.description,
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'ความน่าจะเป็น $pct% (เกณฑ์ตัดสิน $threshPct%)',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Colors.grey.shade500,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: detected
                    ? const Color(0xFFFFEDD5)
                    : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                detected ? 'ตรวจพบ' : 'ไม่พบ',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: detected
                      ? const Color(0xFFEA580C)
                      : Colors.grey.shade700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
