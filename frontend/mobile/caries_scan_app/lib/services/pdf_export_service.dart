import 'package:caries_scan_app/services/api_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// [PdfExportService] จัดการการสร้าง ดาวน์โหลด แชร์ไฟล์ PDF และสร้าง/ยกเลิก Share Link (7 วัน)
class PdfExportService {
  /// ส่งออกผลตรวจฟันเป็นไฟล์ PDF แล้วเปิดเมนู Share / Save to Files ของระบบ
  static Future<void> exportAndShareTeethPdf(int recordId) async {
    final fullPdfUrl = await ApiService.instance.exportTeethRecordPdf(recordId);
    final fileName = 'Dental_Caries_Report_$recordId.pdf';
    await _downloadAndShare(fullPdfUrl: fullPdfUrl, fileName: fileName);
  }

  /// ส่งออกผลตรวจลิ้นเป็นไฟล์ PDF แล้วเปิดเมนู Share / Save to Files ของระบบ
  static Future<void> exportAndShareTonguePdf(int tongueRecordId) async {
    final fullPdfUrl =
        await ApiService.instance.exportTongueRecordPdf(tongueRecordId);
    final fileName = 'Tongue_Health_Report_$tongueRecordId.pdf';
    await _downloadAndShare(fullPdfUrl: fullPdfUrl, fileName: fileName);
  }

  /// สร้างและคัดลอก Share Link รายงานฟันลง Clipboard
  static Future<String> copyTeethShareLink(int recordId) async {
    final shareUrl = await ApiService.instance.createTeethShareLink(recordId);
    await Clipboard.setData(ClipboardData(text: shareUrl));
    return shareUrl;
  }

  /// สร้างและคัดลอก Share Link รายงานลิ้นลง Clipboard
  static Future<String> copyTongueShareLink(int tongueRecordId) async {
    final shareUrl =
        await ApiService.instance.createTongueShareLink(tongueRecordId);
    await Clipboard.setData(ClipboardData(text: shareUrl));
    return shareUrl;
  }

  /// ยกเลิกลิงก์แชร์รายงานฟัน
  static Future<bool> revokeTeethShareLink(int recordId) {
    return ApiService.instance.revokeTeethShareLink(recordId);
  }

  /// ยกเลิกลิงก์แชร์รายงานลิ้น
  static Future<bool> revokeTongueShareLink(int tongueRecordId) {
    return ApiService.instance.revokeTongueShareLink(tongueRecordId);
  }

  /// เปิด Share Sheet ของระบบเพื่อส่งข้อความลิงก์ต่อ
  static Future<void> shareLinkText(String shareUrl) async {
    await SharePlus.instance.share(ShareParams(text: shareUrl));
  }

  static Future<void> _downloadAndShare({
    required String fullPdfUrl,
    required String fileName,
  }) async {
    final dio = ApiService.instance.dio;

    if (kIsWeb) {
      final response = await dio.get<List<int>>(
        fullPdfUrl,
        options: Options(responseType: ResponseType.bytes),
      );
      final bytes = Uint8List.fromList(response.data ?? const []);
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              bytes,
              name: fileName,
              mimeType: 'application/pdf',
            ),
          ],
          title: fileName,
        ),
      );
      return;
    }

    final tempDir = await getTemporaryDirectory();
    final localFilePath = '${tempDir.path}/$fileName';

    await dio.download(
      fullPdfUrl,
      localFilePath,
      options: Options(
        receiveTimeout: const Duration(seconds: 30),
      ),
    );

    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile(
            localFilePath,
            name: fileName,
            mimeType: 'application/pdf',
          ),
        ],
        title: fileName,
      ),
    );
  }
}
