import 'package:caries_scan_app/models/dashboard_summary.dart';
import 'package:caries_scan_app/models/dental_tip.dart';
import 'package:caries_scan_app/models/record_model.dart';
import 'package:caries_scan_app/models/tongue_record_model.dart';
import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

/// [ApiService] Service สำหรับติดต่อ REST API ของระบบ Go Backend
/// ออกแบบเป็น Singleton Instance ตาม Best Practice
class ApiService {
  // Singleton instance
  static final ApiService instance = ApiService._internal();

  factory ApiService() => instance;

  final Dio _dio;

  Dio get dio => _dio;

  ApiService._internal()
    : _dio = Dio(
        BaseOptions(
          baseUrl: _resolveBaseUrl(),
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 10),
          headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
        ),
      ) {
    // แนบ Firebase ID Token อัตโนมัติในทุก Request ผ่าน Interceptor
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          try {
            final idToken = await FirebaseAuth.instance.currentUser
                ?.getIdToken();
            if (idToken != null && idToken.isNotEmpty) {
              options.headers['Authorization'] = 'Bearer $idToken';
            }
          } catch (e) {
            debugPrint('Error getting Firebase ID token: $e');
          }
          return handler.next(options);
        },
        onError: (DioException e, handler) {
          debugPrint('API Error [${e.response?.statusCode}]: ${e.message}');
          return handler.next(e);
        },
      ),
    );
  }

  /// Origin หลักของ Backend (ใช้สำหรับแสดงรูปภาพจาก /uploads)
  /// สามารถ override ได้ด้วย --dart-define=API_ORIGIN=http://...
  static String get baseOrigin {
    const envOrigin = String.fromEnvironment('API_ORIGIN');
    if (envOrigin.isNotEmpty) return envOrigin;

    if (kIsWeb) return 'http://localhost:8080';
    if (defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:8080';
    }
    return 'http://localhost:8080';
  }

  /// แปลง relative path (เช่น /uploads/xxx.jpg) เป็น URL เต็ม
  static String resolveImageUrl(String url) {
    if (url.isEmpty) return '';
    if (url.startsWith('http://') || url.startsWith('https://')) {
      return url;
    }
    if (url.startsWith('/')) {
      return '$baseOrigin$url';
    }
    return '$baseOrigin/$url';
  }

  /// คำนวณ Base URL อัตโนมัติตาม Platform (Android Emulator ใช้ 10.0.2.2, Web/Desktop/iOS ใช้ localhost)
  static String _resolveBaseUrl() {
    return '$baseOrigin/api/v1';
  }

  // ============================================================
  // Auth & User Profile API
  // ============================================================

  /// ดึงข้อมูลโปรไฟล์และ Sync User ลง PostgreSQL ใน Backend (Instance Method)
  Future<Response> syncProfile() async {
    return await _dio.get('/me');
  }

  /// เพื่อรองรับ Static call เดิมที่ AuthService ใช้งาน
  static Future<Response> syncUserProfile() => instance.syncProfile();

  // ============================================================
  // 1. หน้าแรก (Home/Dashboard)
  // ============================================================

  /// ดึงข้อมูลคำแนะนำการดูแลฟัน GET /api/v1/tips
  Future<List<DentalTip>> getDentalTips() async {
    final response = await _dio.get('/tips');
    final data = response.data;
    if (data is Map<String, dynamic> && data['data'] is List) {
      return (data['data'] as List)
          .map((e) => DentalTip.fromJson(e as Map<String, dynamic>))
          .toList();
    }
    return [];
  }

  /// ดึงข้อมูลสรุป Dashboard GET /api/v1/dashboard/summary
  Future<DashboardSummary> getDashboardSummary() async {
    final response = await _dio.get('/dashboard/summary');
    if (response.data is Map<String, dynamic>) {
      return DashboardSummary.fromJson(response.data as Map<String, dynamic>);
    }
    throw Exception('รูปแบบข้อมูล Dashboard Summary ไม่ถูกต้อง');
  }

  // ============================================================
  // 2. หน้าประวัติ (History) และรายละเอียดผลตรวจ
  // ============================================================

  /// ดึงประวัติการสแกนทั้งหมด GET /api/v1/records
  Future<List<RecordModel>> getHistoryRecords() async {
    final response = await _dio.get('/records');
    final data = response.data;
    if (data is Map<String, dynamic> && data['data'] is List) {
      return (data['data'] as List)
          .map((e) => RecordModel.fromJson(e as Map<String, dynamic>))
          .toList();
    }
    return [];
  }

  /// ดึงรายละเอียดผลการตรวจรายรอบตาม ID: GET /api/v1/records/:id
  Future<RecordModel> getRecordDetail(int id) async {
    final response = await _dio.get('/records/$id');
    final data = response.data;
    if (data is Map<String, dynamic> && data['data'] is Map<String, dynamic>) {
      return RecordModel.fromJson(data['data'] as Map<String, dynamic>);
    }
    throw Exception('ไม่พบข้อมูลผลการตรวจ ID: $id');
  }

  /// อัปโหลดรูปภาพ 3 มุมเพื่อวิเคราะห์ด้วย Mock AI และบันทึกผลลงฐานข้อมูล: POST /api/v1/records
  Future<RecordModel> createScanRecord(List<XFile> images) async {
    final formData = FormData();

    for (int i = 0; i < images.length; i++) {
      final file = images[i];
      final bytes = await file.readAsBytes();
      final filename = file.name.isNotEmpty ? file.name : 'angle_$i.jpg';
      formData.files.add(
        MapEntry('images', MultipartFile.fromBytes(bytes, filename: filename)),
      );
    }

    final response = await _dio.post(
      '/records',
      data: formData,
      options: Options(
        contentType: 'multipart/form-data',
        receiveTimeout: const Duration(seconds: 30),
        sendTimeout: const Duration(seconds: 30),
      ),
    );

    final data = response.data;
    if (data is Map<String, dynamic> && data['data'] is Map<String, dynamic>) {
      return RecordModel.fromJson(data['data'] as Map<String, dynamic>);
    }
    throw Exception('ไม่สามารถอ่านข้อมูลผลการตรวจที่สร้างขึ้นได้');
  }

  // ============================================================
  // 3. ระบบตรวจสุขภาพลิ้น (Tongue Screening - TongueDx FastAPI 8 Labels)
  // ============================================================

  /// อัปโหลดรูปภาพลิ้น 1 มุมเพื่อวิเคราะห์ผ่าน TongueDx FastAPI: POST /api/v1/tongue-records
  Future<TongueRecordModel> createTongueRecord(XFile image) async {
    final bytes = await image.readAsBytes();
    final filename = image.name.isNotEmpty ? image.name : 'tongue.jpg';

    final formData = FormData.fromMap({
      'image': MultipartFile.fromBytes(bytes, filename: filename),
    });

    try {
      final response = await _dio.post(
        '/tongue-records',
        data: formData,
        options: Options(
          contentType: 'multipart/form-data',
          // เผื่อเวลา 65 วินาที ตามสเปก TongueDx FastAPI (CPU + Thread Lock Queue)
          receiveTimeout: const Duration(seconds: 65),
          sendTimeout: const Duration(seconds: 65),
        ),
      );

      final data = response.data;
      if (data is Map<String, dynamic> && data['data'] is Map<String, dynamic>) {
        return TongueRecordModel.fromJson(data['data'] as Map<String, dynamic>);
      }
      throw Exception('ไม่สามารถอ่านข้อมูลผลการตรวจลิ้นที่สร้างขึ้นได้');
    } on DioException catch (e) {
      final respData = e.response?.data;
      if (respData is Map<String, dynamic> && respData['error'] is String) {
        throw Exception(respData['error'] as String);
      }
      throw Exception('ไม่สามารถเชื่อมต่อเซิร์ฟเวอร์วิเคราะห์ภาพลิ้นได้ (${e.message})');
    }
  }

  /// ดึงประวัติการสแกนลิ้นทั้งหมด GET /api/v1/tongue-records
  Future<List<TongueRecordModel>> getTongueRecords() async {
    final response = await _dio.get('/tongue-records');
    final data = response.data;
    if (data is Map<String, dynamic> && data['data'] is List) {
      return (data['data'] as List)
          .map((e) => TongueRecordModel.fromJson(e as Map<String, dynamic>))
          .toList();
    }
    return [];
  }

  /// ดึงรายละเอียดผลการตรวจลิ้นรายรอบตาม ID: GET /api/v1/tongue-records/:id
  Future<TongueRecordModel> getTongueRecordDetail(int id) async {
    final response = await _dio.get('/tongue-records/$id');
    final data = response.data;
    if (data is Map<String, dynamic> && data['data'] is Map<String, dynamic>) {
      return TongueRecordModel.fromJson(data['data'] as Map<String, dynamic>);
    }
    throw Exception('ไม่พบข้อมูลผลการตรวจลิ้น ID: $id');
  }

  // ============================================================
  // 4. ระบบส่งออกรายงาน (Export PDF)
  // ============================================================

  /// ขอสร้างไฟล์ PDF สำหรับผลการตรวจฟัน: POST /api/v1/records/:id/export
  Future<String> exportTeethRecordPdf(int recordId) async {
    try {
      final response = await _dio.post(
        '/records/$recordId/export',
        data: {'type': 'pdf'},
      );
      final data = response.data;
      if (data is Map<String, dynamic> && data['pdfUrl'] is String) {
        final pdfUrl = data['pdfUrl'] as String;
        if (pdfUrl.isNotEmpty) {
          return resolveImageUrl(pdfUrl);
        }
      }
      throw Exception('เซิร์ฟเวอร์ไม่ได้ส่ง URL ของไฟล์ PDF กลับมา');
    } on DioException catch (e) {
      final respData = e.response?.data;
      if (respData is Map<String, dynamic> && respData['error'] is String) {
        throw Exception(respData['error'] as String);
      }
      throw Exception('สร้างรายงาน PDF ไม่สำเร็จ (${e.message})');
    }
  }

  /// ขอสร้างไฟล์ PDF สำหรับผลการตรวจลิ้น: POST /api/v1/tongue-records/:id/export
  Future<String> exportTongueRecordPdf(int tongueRecordId) async {
    try {
      final response = await _dio.post(
        '/tongue-records/$tongueRecordId/export',
        data: {'type': 'pdf'},
      );
      final data = response.data;
      if (data is Map<String, dynamic> && data['pdfUrl'] is String) {
        final pdfUrl = data['pdfUrl'] as String;
        if (pdfUrl.isNotEmpty) {
          return resolveImageUrl(pdfUrl);
        }
      }
      throw Exception('เซิร์ฟเวอร์ไม่ได้ส่ง URL ของไฟล์ PDF กลับมา');
    } on DioException catch (e) {
      final respData = e.response?.data;
      if (respData is Map<String, dynamic> && respData['error'] is String) {
        throw Exception(respData['error'] as String);
      }
      throw Exception('สร้างรายงาน PDF ไม่สำเร็จ (${e.message})');
    }
  }

  /// ขอสร้างลิงก์แชร์รายงานฟัน (หมดอายุใน 7 วัน): POST /api/v1/records/:id/export (type=link)
  Future<String> createTeethShareLink(int recordId) async {
    try {
      final response = await _dio.post(
        '/records/$recordId/export',
        data: {'type': 'link'},
      );
      final data = response.data;
      if (data is Map<String, dynamic> && data['shareUrl'] is String) {
        final shareUrl = data['shareUrl'] as String;
        if (shareUrl.isNotEmpty) return shareUrl;
      }
      throw Exception('เซิร์ฟเวอร์ไม่ได้ส่งลิงก์แชร์กลับมา');
    } on DioException catch (e) {
      final respData = e.response?.data;
      if (respData is Map<String, dynamic> && respData['error'] is String) {
        throw Exception(respData['error'] as String);
      }
      throw Exception('สร้างลิงก์แชร์ไม่สำเร็จ (${e.message})');
    }
  }

  /// ขอสร้างลิงก์แชร์รายงานลิ้น (หมดอายุใน 7 วัน): POST /api/v1/tongue-records/:id/export (type=link)
  Future<String> createTongueShareLink(int tongueRecordId) async {
    try {
      final response = await _dio.post(
        '/tongue-records/$tongueRecordId/export',
        data: {'type': 'link'},
      );
      final data = response.data;
      if (data is Map<String, dynamic> && data['shareUrl'] is String) {
        final shareUrl = data['shareUrl'] as String;
        if (shareUrl.isNotEmpty) return shareUrl;
      }
      throw Exception('เซิร์ฟเวอร์ไม่ได้ส่งลิงก์แชร์กลับมา');
    } on DioException catch (e) {
      final respData = e.response?.data;
      if (respData is Map<String, dynamic> && respData['error'] is String) {
        throw Exception(respData['error'] as String);
      }
      throw Exception('สร้างลิงก์แชร์ไม่สำเร็จ (${e.message})');
    }
  }

  /// ยกเลิกลิงก์แชร์รายงานฟัน: DELETE /api/v1/records/:id/export/link
  Future<bool> revokeTeethShareLink(int recordId) async {
    try {
      final response = await _dio.delete('/records/$recordId/export/link');
      final data = response.data;
      if (data is Map<String, dynamic>) {
        return data['revoked'] == true;
      }
      return false;
    } on DioException catch (e) {
      final respData = e.response?.data;
      if (respData is Map<String, dynamic> && respData['error'] is String) {
        throw Exception(respData['error'] as String);
      }
      throw Exception('ยกเลิกลิงก์แชร์ไม่สำเร็จ (${e.message})');
    }
  }

  /// ยกเลิกลิงก์แชร์รายงานลิ้น: DELETE /api/v1/tongue-records/:id/export/link
  Future<bool> revokeTongueShareLink(int tongueRecordId) async {
    try {
      final response =
          await _dio.delete('/tongue-records/$tongueRecordId/export/link');
      final data = response.data;
      if (data is Map<String, dynamic>) {
        return data['revoked'] == true;
      }
      return false;
    } on DioException catch (e) {
      final respData = e.response?.data;
      if (respData is Map<String, dynamic> && respData['error'] is String) {
        throw Exception(respData['error'] as String);
      }
      throw Exception('ยกเลิกลิงก์แชร์ไม่สำเร็จ (${e.message})');
    }
  }
}
