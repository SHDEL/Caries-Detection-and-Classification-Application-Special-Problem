import 'package:caries_scan_app/presentation/pages/account_page.dart';
import 'package:caries_scan_app/presentation/pages/history_page.dart';
import 'package:caries_scan_app/presentation/pages/home_dashboard_page.dart';
import 'package:caries_scan_app/presentation/pages/record_detail_page.dart';
import 'package:caries_scan_app/presentation/pages/scan_guide_page.dart';
import 'package:caries_scan_app/presentation/pages/tongue_record_detail_page.dart';
import 'package:caries_scan_app/presentation/widgets/app_bottom_nav_bar.dart';
import 'package:flutter/material.dart';

/// [HomePage] หน้าหลักของแอปพลิเคชันที่รวมแท็บเมนูต่าง ๆ ตามดีไซน์
/// - Tab 0: HomeDashboardPage
/// - Tab 1: ScanGuidePage (ตรวจฟัน / ตรวจลิ้น)
/// - Tab 2: HistoryPage, RecordDetailPage, และ TongueRecordDetailPage
/// - Tab 3: AccountPage
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _currentIndex = 0;
  int? _selectedRecordId;
  int? _selectedTongueRecordId;
  bool _historyShowTongue = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: _buildCurrentPage(),
      bottomNavigationBar: AppBottomNavBar(
        currentIndex: _currentIndex,
        onTap: (index) {
          setState(() {
            _currentIndex = index;
            _selectedRecordId = null;
            _selectedTongueRecordId = null;
          });
        },
      ),
    );
  }

  Widget _buildCurrentPage() {
    switch (_currentIndex) {
      case 0:
        return HomeDashboardPage(
          onScanTap: () {
            setState(() {
              _currentIndex = 1;
            });
          },
        );
      case 1:
        return ScanGuidePage(
          onScanCompleted: (createdRecord) {
            setState(() {
              _currentIndex = 2;
              _historyShowTongue = false;
              _selectedTongueRecordId = null;
              _selectedRecordId = createdRecord.id;
            });
          },
          onTongueScanCompleted: (createdTongueRecord) {
            setState(() {
              _currentIndex = 2;
              _historyShowTongue = true;
              _selectedRecordId = null;
              _selectedTongueRecordId = createdTongueRecord.id;
            });
          },
        );
      case 2:
        if (_selectedTongueRecordId != null) {
          return TongueRecordDetailPage(
            tongueRecordId: _selectedTongueRecordId,
            onBack: () {
              setState(() {
                _selectedTongueRecordId = null;
                _historyShowTongue = true;
              });
            },
          );
        }
        if (_selectedRecordId != null) {
          return RecordDetailPage(
            recordId: _selectedRecordId,
            recordTitle: 'ผลการตรวจครั้งที่ $_selectedRecordId',
            onBack: () {
              setState(() {
                _selectedRecordId = null;
                _historyShowTongue = false;
              });
            },
          );
        }
        return HistoryPage(
          initialShowTongue: _historyShowTongue,
          onSelectRecord: (recordId) {
            setState(() {
              _selectedRecordId = recordId;
              _historyShowTongue = false;
            });
          },
          onSelectTongueRecord: (tongueRecordId) {
            setState(() {
              _selectedTongueRecordId = tongueRecordId;
              _historyShowTongue = true;
            });
          },
        );
      case 3:
        return const AccountPage();
      default:
        return const HomeDashboardPage();
    }
  }
}

// Alias สำหรับเรียกใช้ด้วยชื่อ HomePage หรือ HomeScreen
typedef HomeScreen = HomePage;
