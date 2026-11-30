import 'dart:math' as math;
import 'package:caries_scan_app/models/dashboard_summary.dart';
import 'package:caries_scan_app/models/dental_tip.dart';
import 'package:caries_scan_app/presentation/theme/app_colors.dart';
import 'package:caries_scan_app/presentation/widgets/app_card.dart';
import 'package:caries_scan_app/services/api_service.dart';
import 'package:flutter/material.dart';

/// [HomeDashboardPage] หน้าหลัก Dashboard สรุปสุขภาพฟัน
class HomeDashboardPage extends StatefulWidget {
  final VoidCallback? onScanTap;

  const HomeDashboardPage({this.onScanTap, super.key});

  @override
  State<HomeDashboardPage> createState() => _HomeDashboardPageState();
}

class _HomeDashboardPageState extends State<HomeDashboardPage> {
  bool _isLoading = true;
  String? _errorMessage;
  DashboardSummary? _dashboardSummary;
  List<DentalTip> _tips = [];

  @override
  void initState() {
    super.initState();
    _fetchDashboardData();
  }

  /// ดึงข้อมูล Dashboard Summary (GET /dashboard/summary) และ Tips (GET /tips)
  Future<void> _fetchDashboardData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final summaryFuture = ApiService.instance.getDashboardSummary();
      final tipsFuture = ApiService.instance.getDentalTips();

      final results = await Future.wait([summaryFuture, tipsFuture]);

      if (mounted) {
        setState(() {
          _dashboardSummary = results[0] as DashboardSummary;
          _tips = results[1] as List<DentalTip>;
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

  String _formatThaiDate(DateTime dt) {
    final local = dt.toLocal();
    const thaiMonths = [
      'ม.ค.', 'ก.พ.', 'มี.ค.', 'เม.ย.', 'พ.ค.', 'มิ.ย.',
      'ก.ค.', 'ส.ค.', 'ก.ย.', 'ต.ค.', 'พ.ย.', 'ธ.ค.'
    ];
    final year = local.year + 543;
    return '${local.day} ${thaiMonths[local.month - 1]} $year';
  }

  @override
  Widget build(BuildContext context) {
    final user = _dashboardSummary?.user;
    final latestRecord = _dashboardSummary?.latestRecord;

    // คำนวณคะแนนและสถานะ
    final score = latestRecord?.score ?? 78;
    String statusTitle;
    if (score >= 80) {
      statusTitle = 'สุขภาพฟันดี';
    } else if (score >= 60) {
      statusTitle = 'ควรเฝ้าระวัง';
    } else {
      statusTitle = 'ควรพบทันตแพทย์';
    }

    final totalDetected = latestRecord != null
        ? latestRecord.totalTeethDetected
        : 2;
    final lastUpdatedStr = latestRecord?.createdAt != null
        ? _formatThaiDate(latestRecord!.createdAt!)
        : '14 ก.ย. 2569';

    final initialCount = latestRecord?.totalInitial ?? 1;
    final moderateCount = latestRecord?.totalModerate ?? 1;
    final advanceCount = latestRecord?.totalAdvance ?? 0;
    final needsTreatmentCount = moderateCount + advanceCount;
    final normalCount = math.max(0, 28 - (initialCount + needsTreatmentCount));

    if (_isLoading && _dashboardSummary == null) {
      return const Scaffold(
        backgroundColor: Color(0xFFFAF9FD),
        body: Center(
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFFFAF9FD),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _fetchDashboardData,
          color: AppColors.primary,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. User Greeting Header
                Row(
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: const BoxDecoration(
                        color: Color(0xFFD9D9D9),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.person,
                        size: 32,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Hi, ${user?.username.isNotEmpty == true ? user!.username : 'Kongphop'}',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: Colors.black87,
                          ),
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'Take care your tooth today.',
                          style: TextStyle(fontSize: 14, color: Colors.black54),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 22),

                // Error Banner (ถ้ามี แต่ยังแสดง UI ได้)
                if (_errorMessage != null)
                  Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.red.shade200),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline, color: Colors.red, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'ไม่สามารถโหลดข้อมูลล่าสุดได้ (กำลังแสดงผลออฟไลน์)',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: Colors.red.shade800,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.refresh, size: 18),
                          onPressed: _fetchDashboardData,
                        ),
                      ],
                    ),
                  ),

                // 2. Score Banner Card พร้อมวงกลมคะแนนสุขภาพฟัน
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 22,
                  ),
                  decoration: BoxDecoration(
                    gradient: AppColors.gradprimary,
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.28),
                        blurRadius: 18,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      // วงกลม Progress คะแนนสุขภาพฟัน
                      SizedBox(
                        width: 86,
                        height: 86,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            CustomPaint(
                              size: const Size(86, 86),
                              painter: _ScoreCirclePainter(
                                score: score.toDouble(),
                              ),
                            ),
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '$score',
                                  style: const TextStyle(
                                    fontSize: 26,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                    height: 1.1,
                                  ),
                                ),
                                const Text(
                                  'จาก 100',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w500,
                                    color: Colors.white70,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 18),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              statusTitle,
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'พบจุดที่ควรติดตาม $totalDetected ตำแหน่ง •\nอัปเดตล่าสุด $lastUpdatedStr',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: Colors.white.withValues(alpha: 0.9),
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // 3. 3 Status Summary Stat Cards พร้อมจุดสี
                Row(
                  children: [
                    _buildStatCard(
                      dotColor: const Color(0xFF16A34A),
                      value: '$normalCount',
                      label: 'ปกติ',
                      valueColor: const Color(0xFF16A34A),
                    ),
                    const SizedBox(width: 10),
                    _buildStatCard(
                      dotColor: const Color(0xFFD97706),
                      value: '$initialCount',
                      label: 'ควรเฝ้าระวัง',
                      valueColor: const Color(0xFFD97706),
                    ),
                    const SizedBox(width: 10),
                    _buildStatCard(
                      dotColor: const Color(0xFFEA580C),
                      value: '$needsTreatmentCount',
                      label: 'ควรรักษา',
                      valueColor: const Color(0xFFEA580C),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // 4. สแกนรอบถัดไป Card
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 16,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF3E8FF),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'สแกนรอบถัดไปใน 12 วัน',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF1E1B4B),
                              ),
                            ),
                            SizedBox(height: 4),
                            Text(
                              'สแกนสม่ำเสมอช่วยให้เห็นแนวโน้มได้ชัด',
                              style: TextStyle(
                                fontSize: 12,
                                color: Color(0xFF4B5563),
                                height: 1.3,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      ElevatedButton(
                        onPressed: widget.onScanTap,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF5E17EB),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 12,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: const Text(
                          'สแกนเลย',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                // 5. Tips การดูแลฟันประจำวัน Header
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'การดูแลฟันประจำวัน',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: Colors.black87,
                      ),
                    ),
                    TextButton(
                      onPressed: () {},
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text(
                        'ดูทั้งหมด',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF5E17EB),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // 6. Horizontal Slider สำหรับข้อมูล Tips การดูแลฟัน
                _buildTipsSlider(),
                const SizedBox(height: 28),

                // 7. หมายเหตุการคัดกรองเบื้องต้น AI
                const Center(
                  child: Text(
                    'ผลจาก AI เป็นการคัดกรองเบื้องต้นเท่านั้น ไม่ใช่การวินิจฉัยทางการแพทย์',
                    style: TextStyle(
                      fontSize: 11,
                      color: Color(0xFF9CA3AF),
                      height: 1.4,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTipsSlider() {
    // ถ้ามีข้อมูล tips จาก API ให้แสดงผลตาม API
    if (_tips.isNotEmpty) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        clipBehavior: Clip.none,
        child: Row(
          children: _tips.asMap().entries.map((entry) {
            final idx = entry.key;
            final tip = entry.value;
            return Padding(
              padding: EdgeInsets.only(
                right: idx < _tips.length - 1 ? 12.0 : 0.0,
              ),
              child: _buildTipCard(
                stepNumber: '${idx + 1}',
                title: tip.title,
                description: tip.content,
              ),
            );
          }).toList(),
        ),
      );
    }

    // กรณีออฟไลน์หรือไม่มีข้อมูล ให้ใช้ fallback tips
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      clipBehavior: Clip.none,
      child: Row(
        children: [
          _buildTipCard(
            stepNumber: '1',
            title: 'แปรงฟัน 2 นาที',
            description: 'เช้าและก่อนนอน ใช้ยาสีฟันผสมฟลูออไรด์',
          ),
          const SizedBox(width: 12),
          _buildTipCard(
            stepNumber: '2',
            title: 'ใช้ไหมขัดฟัน',
            description: 'วันละครั้ง เพื่อทำความสะอาดซอกฟันที่แปรงเข้าไม่ถึง',
          ),
          const SizedBox(width: 12),
          _buildTipCard(
            stepNumber: '3',
            title: 'ตรวจฟันทุก 6 เดือน',
            description: 'พบทันตแพทย์เพื่อตรวจสุขภาพช่องปากและขูดหินปูนเป็นประจำ',
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard({
    required Color dotColor,
    required String value,
    required String label,
    required Color valueColor,
  }) {
    return Expanded(
      child: AppCard(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
        borderRadius: 20,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              value,
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.bold,
                color: valueColor,
                height: 1.1,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Color(0xFF4B5563),
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTipCard({
    required String stepNumber,
    required String title,
    required String description,
  }) {
    return Container(
      width: 210,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 16,
            spreadRadius: 1,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: const Color(0xFFEDE9FE),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Center(
              child: Text(
                stepNumber,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF5E17EB),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: Colors.black87,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            description,
            style: const TextStyle(
              fontSize: 12.5,
              color: Colors.black54,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }
}

/// [_ScoreCirclePainter] วาดวงกลมขอบ Progress รอบคะแนนสุขภาพฟัน
class _ScoreCirclePainter extends CustomPainter {
  final double score;
  static const double maxScore = 100.0;

  _ScoreCirclePainter({required this.score});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    const strokeWidth = 7.0;
    final radius = (size.width - strokeWidth) / 2;

    // Track ด้านหลัง (สีขาวโปร่งแสง)
    final trackPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.25)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    canvas.drawCircle(center, radius, trackPaint);

    // Progress ด้านหน้า (สีขาวทึบ ขอบมน)
    final progressPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    final sweepAngle = (score / maxScore) * 2 * math.pi;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      sweepAngle,
      false,
      progressPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _ScoreCirclePainter oldDelegate) {
    return oldDelegate.score != score;
  }
}
