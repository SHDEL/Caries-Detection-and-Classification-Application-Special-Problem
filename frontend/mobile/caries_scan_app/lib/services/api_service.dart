import 'package:caries_scan_app/models/dashboard_summary.dart';
import 'package:caries_scan_app/models/dental_tip.dart';
import 'package:caries_scan_app/models/record_model.dart';
import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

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
            final idToken =
                await FirebaseAuth.instance.currentUser?.getIdToken();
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

  /// คำนวณ Base URL อัตโนมัติตาม Platform (Android Emulator ใช้ 10.0.2.2, Web/Desktop/iOS ใช้ localhost)
  static String _resolveBaseUrl() {
    if (kIsWeb) return 'http://localhost:8080/api/v1';
    if (defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:8080/api/v1';
    }
    return 'http://localhost:8080/api/v1';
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
}
