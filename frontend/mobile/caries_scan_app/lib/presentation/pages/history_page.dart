import 'package:caries_scan_app/models/record_model.dart';
import 'package:caries_scan_app/models/tongue_record_model.dart';
import 'package:caries_scan_app/presentation/theme/app_colors.dart';
import 'package:caries_scan_app/presentation/widgets/app_card.dart';
import 'package:caries_scan_app/presentation/widgets/checkerboard_box.dart';
import 'package:caries_scan_app/services/api_service.dart';
import 'package:flutter/material.dart';

/// [HistoryPage] หน้าประวัติการตรวจจับ (รองรับสลับดูทั้งประวัติตรวจฟันและตรวจลิ้น)
class HistoryPage extends StatefulWidget {
  final ValueChanged<int>? onSelectRecord;
  final ValueChanged<int>? onSelectTongueRecord;
  final bool initialShowTongue;

  const HistoryPage({
    this.onSelectRecord,
    this.onSelectTongueRecord,
    this.initialShowTongue = false,
    super.key,
  });

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  late bool _showTongue;
  int _selectedFilterIndex = 0;
  bool _isLoading = true;
  String? _errorMessage;
  List<RecordModel> _records = [];
  List<TongueRecordModel> _tongueRecords = [];

  final List<String> _filters = const [
    'ทั้งหมด',
    'Initial Caries',
    'Moderate Caries',
    'Severe Caries',
  ];

  @override
  void initState() {
    super.initState();
    _showTongue = widget.initialShowTongue;
    _fetchAllHistory();
  }

  Future<void> _fetchAllHistory() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final results = await Future.wait([
        ApiService.instance.getHistoryRecords(),
        ApiService.instance.getTongueRecords(),
      ]);
      if (mounted) {
        setState(() {
          _records = results[0] as List<RecordModel>;
          _tongueRecords = results[1] as List<TongueRecordModel>;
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

  List<RecordModel> get _filteredTeethRecords {
    switch (_selectedFilterIndex) {
      case 1:
        return _records.where((r) => r.totalInitial > 0).toList();
      case 2:
        return _records.where((r) => r.totalModerate > 0).toList();
      case 3:
        return _records.where((r) => r.totalAdvance > 0).toList();
      default:
        return _records;
    }
  }

  String _formatDateTime(DateTime? dt) {
    if (dt == null) return '-';
    final local = dt.toLocal();
    const months = [
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December'
    ];
    final minuteStr = local.minute.toString().padLeft(2, '0');
    final hourStr = local.hour.toString().padLeft(2, '0');
    return '${local.day} ${months[local.month - 1]} ${local.year} - $hourStr:$minuteStr';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Page Title
            const Padding(
              padding: EdgeInsets.only(left: 24.0, right: 24.0, top: 16.0),
              child: Text(
                'ประวัติการตรวจจับ',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: Colors.black,
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Category Switcher (ตรวจฟัน / ตรวจลิ้น)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24.0),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: const Color(0xFFF2F2F7),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _buildCategoryTab(
                        label: 'ประวัติตรวจฟัน',
                        isSelected: !_showTongue,
                        onTap: () => setState(() => _showTongue = false),
                      ),
                    ),
                    Expanded(
                      child: _buildCategoryTab(
                        label: 'ประวัติตรวจลิ้น',
                        isSelected: _showTongue,
                        onTap: () => setState(() => _showTongue = true),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Filter Chips (แสดงเฉพาะโหมดฟัน)
            if (!_showTongue) ...[
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: List.generate(_filters.length, (index) {
                    final isSelected = _selectedFilterIndex == index;
                    return Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: GestureDetector(
                        onTap: () {
                          setState(() {
                            _selectedFilterIndex = index;
                          });
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color:
                                isSelected ? AppColors.primary : Colors.white,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                              color: isSelected
                                  ? AppColors.primary
                                  : const Color(0xFFC7C7CC),
                              width: 1.2,
                            ),
                          ),
                          child: Text(
                            _filters[index],
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: isSelected
                                  ? FontWeight.bold
                                  : FontWeight.w500,
                              color: isSelected ? Colors.white : Colors.black87,
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ),
              const SizedBox(height: 12),
            ],

            // History List
            Expanded(
              child: RefreshIndicator(
                onRefresh: _fetchAllHistory,
                color: AppColors.primary,
                child: _buildBody(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryTab({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(13),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
              color: isSelected ? Colors.white : Colors.black54,
            ),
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

    if (_errorMessage != null && _records.isEmpty && _tongueRecords.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off, size: 54, color: Colors.grey),
              const SizedBox(height: 12),
              const Text(
                'ไม่สามารถโหลดประวัติได้',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12, color: Colors.black54),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _fetchAllHistory,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: const Text('ลองใหม่อีกครั้ง'),
              ),
            ],
          ),
        ),
      );
    }

    if (_showTongue) {
      return _buildTongueList();
    }
    return _buildTeethList();
  }

  Widget _buildTeethList() {
    final filtered = _filteredTeethRecords;
    if (filtered.isEmpty) {
      return _buildEmptyState(
        _records.isEmpty
            ? 'ยังไม่มีประวัติการตรวจฟัน'
            : 'ไม่พบรายการที่ตรงกับตัวกรอง',
      );
    }

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      itemCount: filtered.length,
      separatorBuilder: (context, index) => const SizedBox(height: 16),
      itemBuilder: (context, index) {
        final record = filtered[index];
        final hasImage = record.recordImages.isNotEmpty;
        final imageUrl = hasImage
            ? ApiService.resolveImageUrl(record.recordImages.first.imageUrl)
            : '';

        return AppCard(
          padding: const EdgeInsets.all(16),
          borderRadius: 24,
          onTap: () => widget.onSelectRecord?.call(record.id),
          child: Row(
            children: [
              SizedBox(
                width: 80,
                height: 80,
                child: hasImage
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: Image.network(
                          imageUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) =>
                              const CheckerboardBox(borderRadius: 18),
                        ),
                      )
                    : const CheckerboardBox(borderRadius: 18),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'ผลการตรวจครั้งที่ ${record.id}',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primary,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '${record.score} คะแนน',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _formatDateTime(record.createdAt),
                      style: const TextStyle(
                        fontSize: 13,
                        color: Colors.black54,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      record.totalTeethDetected > 0
                          ? 'พบฟันผุ ${record.totalTeethDetected} ตำแหน่ง'
                          : 'ไม่พบรอยโรคฟันผุ',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Colors.black87,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTongueList() {
    if (_tongueRecords.isEmpty) {
      return _buildEmptyState('ยังไม่มีประวัติการตรวจลิ้น');
    }

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      itemCount: _tongueRecords.length,
      separatorBuilder: (context, index) => const SizedBox(height: 16),
      itemBuilder: (context, index) {
        final record = _tongueRecords[index];
        final imageUrl = ApiService.resolveImageUrl(record.imageUrl);
        final detectedLabels = record.features
            .where((f) => f.isDetected)
            .map((f) => f.label)
            .join(', ');

        return AppCard(
          padding: const EdgeInsets.all(16),
          borderRadius: 24,
          onTap: () => widget.onSelectTongueRecord?.call(record.id),
          child: Row(
            children: [
              SizedBox(
                width: 80,
                height: 80,
                child: imageUrl.isNotEmpty
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: Image.network(
                          imageUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) =>
                              const CheckerboardBox(borderRadius: 18),
                        ),
                      )
                    : const CheckerboardBox(borderRadius: 18),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ผลตรวจลิ้นครั้งที่ ${record.id}',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _formatDateTime(record.createdAt),
                      style: const TextStyle(
                        fontSize: 13,
                        color: Colors.black54,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      record.detectedCount > 0
                          ? 'พบ ${record.detectedCount} ลักษณะ ($detectedLabels)'
                          : 'ไม่พบลักษณะผิดปกติ',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: Colors.black87,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildEmptyState(String message) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.history_toggle_off, size: 56, color: Colors.grey.shade400),
          const SizedBox(height: 12),
          Text(
            message,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: Colors.grey.shade600,
            ),
          ),
        ],
      ),
    );
  }
}
