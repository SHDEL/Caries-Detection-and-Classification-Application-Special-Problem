import 'package:caries_scan_app/models/record_model.dart';
import 'package:caries_scan_app/models/tongue_record_model.dart';
import 'package:caries_scan_app/presentation/pages/camera_scan_page.dart';
import 'package:caries_scan_app/presentation/theme/app_colors.dart';
import 'package:caries_scan_app/presentation/widgets/app_card.dart';
import 'package:caries_scan_app/presentation/widgets/checkerboard_box.dart';
import 'package:caries_scan_app/presentation/widgets/primary_app_button.dart';
import 'package:flutter/material.dart';

/// [ScanGuidePage] หน้าเลือกโหมดสแกน (ตรวจฟัน / ตรวจลิ้น) และคำแนะนำก่อนเปิดกล้อง
class ScanGuidePage extends StatefulWidget {
  final VoidCallback? onScanPressed;
  final void Function(RecordModel createdRecord)? onScanCompleted;
  final void Function(TongueRecordModel createdTongueRecord)?
      onTongueScanCompleted;

  const ScanGuidePage({
    this.onScanPressed,
    this.onScanCompleted,
    this.onTongueScanCompleted,
    super.key,
  });

  @override
  State<ScanGuidePage> createState() => _ScanGuidePageState();
}

class _ScanGuidePageState extends State<ScanGuidePage> {
  ScanMode _selectedMode = ScanMode.teeth;

  Future<void> _openCameraScan(BuildContext context) async {
    final result = await Navigator.of(context).push<ScanSubmissionResult>(
      MaterialPageRoute(
        builder: (context) => CameraScanPage(mode: _selectedMode),
      ),
    );

    if (result != null) {
      if (result.tongueRecord != null && widget.onTongueScanCompleted != null) {
        widget.onTongueScanCompleted!(result.tongueRecord!);
      } else if (result.teethRecord != null && widget.onScanCompleted != null) {
        widget.onScanCompleted!(result.teethRecord!);
      } else if (widget.onScanPressed != null) {
        widget.onScanPressed!();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isTeeth = _selectedMode == ScanMode.teeth;

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Header
                      Text(
                        isTeeth
                            ? 'ตรวจจับฟันผุด้วย AI'
                            : 'ตรวจสุขภาพลิ้นด้วย AI',
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: Colors.black,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        isTeeth
                            ? 'เช็กสุขภาพฟันของคุณด้วยการถ่ายภาพช่องปาก 3 มุม\nและประมวลผลด้วย AI ของเรา'
                            : 'เช็กความผิดปกติเบื้องต้นบริเวณลิ้นด้วยการถ่ายภาพลิ้น\nและประมวลผลด้วย AI ของเรา',
                        style: const TextStyle(
                          fontSize: 14,
                          color: Colors.black87,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Mode Selector (ตรวจฟัน / ตรวจลิ้น)
                      _buildModeSelector(),
                      const SizedBox(height: 24),

                      // Section 1: Example Angles
                      Text(
                        isTeeth
                            ? 'ภาพตัวอย่างที่ควรถ่าย (3 มุม)'
                            : 'ภาพตัวอย่างที่ควรถ่าย (1 มุม)',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.black,
                        ),
                      ),
                      const SizedBox(height: 14),
                      if (isTeeth)
                        const Row(
                          children: [
                            Expanded(
                              child: _ExampleAngleItem(label: 'ด้านหน้า'),
                            ),
                            SizedBox(width: 12),
                            Expanded(
                              child: _ExampleAngleItem(label: 'ฟันบน'),
                            ),
                            SizedBox(width: 12),
                            Expanded(
                              child: _ExampleAngleItem(label: 'ฟันล่าง'),
                            ),
                          ],
                        )
                      else
                        const SizedBox(
                          height: 130,
                          width: double.infinity,
                          child: CheckerboardBox(borderRadius: 20),
                        ),
                      const SizedBox(height: 28),

                      // Section 2: Tips
                      const Text(
                        'เคล็ดลับให้ผลแม่นยำ',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.black,
                        ),
                      ),
                      const SizedBox(height: 14),
                      AppCard(
                        borderRadius: 24,
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: isTeeth
                              ? const [
                                  _TipRow(
                                    text:
                                        'ถ่ายในที่ที่มีแสงสว่างเพียงพอ หรือเปิดแฟลชช่วยส่องสว่าง',
                                  ),
                                  SizedBox(height: 12),
                                  _TipRow(
                                    text:
                                        'จัดตำแหน่งฟันให้อยู่ตรงกลางกรอบวงรีและโฟกัสให้คมชัด',
                                  ),
                                  SizedBox(height: 12),
                                  _TipRow(
                                    text:
                                        'บ้วนปากหรือกลืนน้ำลายก่อนถ่ายเพื่อลดแสงสะท้อนบนผิวฟัน',
                                  ),
                                ]
                              : const [
                                  _TipRow(
                                    text:
                                        'ถ่ายในแสงสว่างธรรมชาติ เพื่อให้เห็นสีผิวลิ้นตามจริง',
                                  ),
                                  SizedBox(height: 12),
                                  _TipRow(
                                    text:
                                        'แลบลิ้นออกมาตรง ๆ อย่างผ่อนคลาย ให้อยู่ในกรอบวงรี',
                                  ),
                                  SizedBox(height: 12),
                                  _TipRow(
                                    text:
                                        'หลีกเลี่ยงชา กาแฟ หรืออาหารที่มีสีจัดก่อนถ่ายประมาณ 30 นาที',
                                  ),
                                ],
                        ),
                      ),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),

              // Bottom Button using PrimaryAppButton -> Opens CameraScanPage
              PrimaryAppButton(
                text: isTeeth ? 'เริ่มสแกนฟัน' : 'เริ่มสแกนลิ้น',
                padding: const EdgeInsets.symmetric(vertical: 20),
                onPressed: () => _openCameraScan(context),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildModeSelector() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFFF2F2F7),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Expanded(
            child: _buildModeOption(
              mode: ScanMode.teeth,
              label: 'ตรวจฟัน',
              icon: Icons.sentiment_satisfied_alt_rounded,
            ),
          ),
          Expanded(
            child: _buildModeOption(
              mode: ScanMode.tongue,
              label: 'ตรวจลิ้น',
              icon: Icons.face_retouching_natural_rounded,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModeOption({
    required ScanMode mode,
    required String label,
    required IconData icon,
  }) {
    final isSelected = _selectedMode == mode;
    return GestureDetector(
      onTap: () {
        setState(() {
          _selectedMode = mode;
        });
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 18,
              color: isSelected ? Colors.white : Colors.black54,
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 15,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                color: isSelected ? Colors.white : Colors.black54,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExampleAngleItem extends StatelessWidget {
  final String label;

  const _ExampleAngleItem({required this.label});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const AspectRatio(
          aspectRatio: 1,
          child: CheckerboardBox(borderRadius: 18),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w500,
            color: Colors.black54,
          ),
        ),
      ],
    );
  }
}

class _TipRow extends StatelessWidget {
  final String text;

  const _TipRow({required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 2),
          child: Icon(
            Icons.check_circle_outline_rounded,
            size: 18,
            color: AppColors.primary,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 13.5,
              color: Colors.black87,
              height: 1.4,
            ),
          ),
        ),
      ],
    );
  }
}
