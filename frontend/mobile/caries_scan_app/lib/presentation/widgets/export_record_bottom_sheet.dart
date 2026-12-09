import 'package:caries_scan_app/presentation/theme/app_colors.dart';
import 'package:caries_scan_app/presentation/widgets/outline_app_button.dart';
import 'package:caries_scan_app/services/pdf_export_service.dart';
import 'package:flutter/material.dart';

/// [showExportRecordBottomSheet] เปิด BottomSheet สำหรับส่งออกผลตรวจ (Save to PDF / Copy Link / Revoke Link)
void showExportRecordBottomSheet(
  BuildContext context, {
  String recordTitle = 'ผลการตรวจ',
  Future<void> Function()? onSavePdf,
  Future<String> Function()? onCopyLink,
  Future<bool> Function()? onRevokeLink,
}) {
  final messenger = ScaffoldMessenger.of(context);

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (sheetContext) {
      return ExportRecordBottomSheet(
        recordTitle: recordTitle,
        parentMessenger: messenger,
        onSavePdf: onSavePdf,
        onCopyLink: onCopyLink,
        onRevokeLink: onRevokeLink,
      );
    },
  );
}

class ExportRecordBottomSheet extends StatefulWidget {
  final String recordTitle;
  final ScaffoldMessengerState? parentMessenger;
  final Future<void> Function()? onSavePdf;
  final Future<String> Function()? onCopyLink;
  final Future<bool> Function()? onRevokeLink;

  const ExportRecordBottomSheet({
    this.recordTitle = 'ผลการตรวจ',
    this.parentMessenger,
    this.onSavePdf,
    this.onCopyLink,
    this.onRevokeLink,
    super.key,
  });

  @override
  State<ExportRecordBottomSheet> createState() =>
      _ExportRecordBottomSheetState();
}

class _ExportRecordBottomSheetState extends State<ExportRecordBottomSheet> {
  bool _isGeneratingPdf = false;
  bool _isGeneratingLink = false;
  bool _isRevokingLink = false;

  bool get _isBusy =>
      _isGeneratingPdf || _isGeneratingLink || _isRevokingLink;

  void _showMessage(SnackBar snackBar) {
    final messenger = widget.parentMessenger ?? ScaffoldMessenger.maybeOf(context);
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(snackBar);
  }

  Future<void> _handleSavePdf() async {
    if (_isBusy) return;

    if (widget.onSavePdf == null) {
      Navigator.pop(context);
      return;
    }

    setState(() {
      _isGeneratingPdf = true;
    });

    try {
      await widget.onSavePdf!();
      if (mounted) {
        Navigator.pop(context);
      }
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString().replaceFirst('Exception: ', '');
      _showMessage(
        SnackBar(
          content: Text('ส่งออกไฟล์ PDF ไม่สำเร็จ: $msg'),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isGeneratingPdf = false;
        });
      }
    }
  }

  Future<void> _handleCopyLink() async {
    if (_isBusy) return;

    if (widget.onCopyLink == null) {
      Navigator.pop(context);
      return;
    }

    setState(() {
      _isGeneratingLink = true;
    });

    try {
      final shareUrl = await widget.onCopyLink!();
      if (mounted) {
        Navigator.pop(context);
      }
      _showMessage(
        SnackBar(
          content: Text('คัดลอกลิงก์แล้ว (หมดอายุใน 7 วัน)\n$shareUrl'),
          duration: const Duration(seconds: 5),
          action: SnackBarAction(
            label: 'แชร์ต่อ',
            textColor: const Color(0xFFE9D5FF),
            onPressed: () {
              PdfExportService.shareLinkText(shareUrl);
            },
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString().replaceFirst('Exception: ', '');
      _showMessage(
        SnackBar(
          content: Text('สร้างลิงก์แชร์ไม่สำเร็จ: $msg'),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isGeneratingLink = false;
        });
      }
    }
  }

  Future<void> _handleRevokeLink() async {
    if (_isBusy || widget.onRevokeLink == null) return;

    setState(() {
      _isRevokingLink = true;
    });

    try {
      final revoked = await widget.onRevokeLink!();
      if (mounted) {
        Navigator.pop(context);
      }
      _showMessage(
        SnackBar(
          content: Text(
            revoked
                ? 'ยกเลิกลิงก์ที่แชร์อยู่เรียบร้อยแล้ว ผู้รับจะไม่สามารถเปิดดูลิงก์เดิมได้อีก'
                : 'ยังไม่มีลิงก์ที่เปิดแชร์ไว้สำหรับรายการนี้',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString().replaceFirst('Exception: ', '');
      _showMessage(
        SnackBar(
          content: Text('ยกเลิกลิงก์ไม่สำเร็จ: $msg'),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isRevokingLink = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        top: 14,
        left: 24,
        right: 24,
        bottom: MediaQuery.of(context).viewInsets.bottom + 36,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Drag handle indicator
          Center(
            child: Container(
              width: 50,
              height: 4.5,
              decoration: BoxDecoration(
                color: const Color(0xFFC7C7CC),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Title
          Text(
            'ส่งออก${widget.recordTitle}',
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: Colors.black87,
            ),
          ),
          const SizedBox(height: 20),

          // Option 1: Save to PDF
          _buildExportOption(
            title: _isGeneratingPdf ? 'Generating PDF...' : 'Save to PDF',
            subtitle: 'Include image, English clinical analysis & disclaimer',
            icon: Icons.picture_as_pdf_rounded,
            isLoading: _isGeneratingPdf,
            onTap: _handleSavePdf,
          ),
          const SizedBox(height: 14),

          // Option 2: Copy Link
          _buildExportOption(
            title: _isGeneratingLink ? 'Creating Link...' : 'Copy Link',
            subtitle: 'for viewer, expires in 7 days, cancelable',
            icon: Icons.link_rounded,
            isLoading: _isGeneratingLink,
            onTap: _handleCopyLink,
          ),

          // Cancel active shared link action
          if (widget.onRevokeLink != null) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _isBusy ? null : _handleRevokeLink,
                icon: _isRevokingLink
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.redAccent,
                        ),
                      )
                    : const Icon(
                        Icons.link_off_rounded,
                        size: 17,
                        color: Colors.redAccent,
                      ),
                label: const Text(
                  'ยกเลิกลิงก์ที่แชร์อยู่ (Revoke active link)',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: Colors.redAccent,
                  ),
                ),
              ),
            ),
          ] else
            const SizedBox(height: 18),

          const SizedBox(height: 8),

          // Cancel button using OutlineAppButton
          OutlineAppButton(
            text: 'ยกเลิก',
            fontSize: 16,
            padding: const EdgeInsets.symmetric(vertical: 16),
            onPressed: _isBusy ? null : () => Navigator.pop(context),
          ),
        ],
      ),
    );
  }

  Widget _buildExportOption({
    required String title,
    required String subtitle,
    required IconData icon,
    required bool isLoading,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(22),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: const Color(0xFFC7C7CC),
            width: 1.2,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: const Color(0xFFF1DEFC),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Center(
                child: isLoading
                    ? const SizedBox(
                        width: 26,
                        height: 26,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.8,
                          color: AppColors.primary,
                        ),
                      )
                    : Icon(
                        icon,
                        size: 30,
                        color: AppColors.primary,
                      ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 13,
                      color: Colors.black54,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
