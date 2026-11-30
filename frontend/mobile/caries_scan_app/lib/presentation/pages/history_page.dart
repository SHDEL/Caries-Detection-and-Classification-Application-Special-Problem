import 'package:caries_scan_app/models/record_model.dart';
import 'package:caries_scan_app/presentation/theme/app_colors.dart';
import 'package:caries_scan_app/presentation/widgets/app_card.dart';
import 'package:caries_scan_app/presentation/widgets/checkerboard_box.dart';
import 'package:caries_scan_app/services/api_service.dart';
import 'package:flutter/material.dart';

/// [HistoryPage] หน้าประวัติการตรวจจับฟันผุ (ดึงข้อมูลผ่าน GET /api/v1/records)
class HistoryPage extends StatefulWidget {
  final ValueChanged<int>? onSelectRecord;

  const HistoryPage({
    this.onSelectRecord,
    super.key,
  });

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  int _selectedFilterIndex = 0;
  bool _isLoading = true;
  String? _errorMessage;
  List<RecordModel> _records = [];

  final List<String> _filters = const [
    'ทั้งหมด',
    'Initial Caries',
    'Moderate Caries',
    'Severe Caries',
  ];

  @override
  void initState() {
    super.initState();
    _fetchHistoryRecords();
  }

  /// ดึงข้อมูลประวัติการตรวจทั้งหมดจาก API
  Future<void> _fetchHistoryRecords() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final records = await ApiService.instance.getHistoryRecords();
      if (mounted) {
        setState(() {
          _records = records;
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

  /// กรอง Record ตามแท็บตัวกรอง
  List<RecordModel> get _filteredRecords {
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
            const SizedBox(height: 18),

            // Filter Chips Horizontal List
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
                          color: isSelected ? AppColors.primary : Colors.white,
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
                            fontWeight:
                                isSelected ? FontWeight.bold : FontWeight.w500,
                            color: isSelected ? Colors.white : Colors.black87,
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
            const SizedBox(height: 16),

            // History List
            Expanded(
              child: RefreshIndicator(
                onRefresh: _fetchHistoryRecords,
                color: AppColors.primary,
                child: _buildBody(),
              ),
            ),
          ],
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

    if (_errorMessage != null && _records.isEmpty) {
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
                onPressed: _fetchHistoryRecords,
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

    final filtered = _filteredRecords;
    if (filtered.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.history_toggle_off, size: 56, color: Colors.grey.shade400),
            const SizedBox(height: 12),
            Text(
              _records.isEmpty
                  ? 'ยังไม่มีประวัติการตรวจจับ'
                  : 'ไม่พบรายการที่ตรงกับตัวกรอง',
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

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      itemCount: filtered.length,
      separatorBuilder: (context, index) => const SizedBox(height: 16),
      itemBuilder: (context, index) {
        final record = filtered[index];
        final hasImage = record.recordImages.isNotEmpty;
        final imageUrl = hasImage ? record.recordImages.first.imageUrl : '';

        return AppCard(
          padding: const EdgeInsets.all(16),
          borderRadius: 24,
          onTap: () {
            if (widget.onSelectRecord != null) {
              widget.onSelectRecord!(record.id);
            }
          },
          child: Row(
            children: [
              // Image Thumbnail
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
              // Record Details
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ผลการตรวจครั้งที่ ${record.id}',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primary,
                      ),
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
                      'พบฟันผุ ${record.totalTeethDetected} ตำแหน่ง • คะแนน ${record.score}',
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
}
