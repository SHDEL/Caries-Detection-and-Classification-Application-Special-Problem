import 'package:caries_scan_app/models/user_model.dart';

/// [RecordImageModel] รูปถ่ายฟันในแต่ละผลการตรวจ
class RecordImageModel {
  final int id;
  final int recordId;
  final String imageUrl;
  final DateTime? createdAt;

  RecordImageModel({
    required this.id,
    required this.recordId,
    required this.imageUrl,
    this.createdAt,
  });

  factory RecordImageModel.fromJson(Map<String, dynamic> json) {
    return RecordImageModel(
      id: json['id'] is int
          ? json['id'] as int
          : int.tryParse(json['id']?.toString() ?? '') ?? 0,
      recordId: json['recordId'] is int
          ? json['recordId'] as int
          : int.tryParse(json['recordId']?.toString() ?? '') ?? 0,
      imageUrl: json['imageUrl'] as String? ?? '',
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString())
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'recordId': recordId,
      'imageUrl': imageUrl,
      'createdAt': createdAt?.toIso8601String(),
    };
  }
}

/// [ToothAssessmentModel] ผลตรวจรายซี่ของ Record
class ToothAssessmentModel {
  final int id;
  final int recordId;
  final int number;
  final String severity; // 'initial', 'moderate', 'advance'
  final DateTime? createdAt;

  ToothAssessmentModel({
    required this.id,
    required this.recordId,
    required this.number,
    required this.severity,
    this.createdAt,
  });

  String get severityLabel {
    switch (severity.toLowerCase()) {
      case 'initial':
        return 'ฟันผุระยะเริ่มต้น (Initial Caries)';
      case 'moderate':
        return 'ฟันผุระดับปานกลาง (Moderate Caries)';
      case 'advance':
        return 'ฟันผุระดับรุนแรง/ลุกลาม (Advance Caries)';
      default:
        return severity;
    }
  }

  factory ToothAssessmentModel.fromJson(Map<String, dynamic> json) {
    return ToothAssessmentModel(
      id: json['id'] is int
          ? json['id'] as int
          : int.tryParse(json['id']?.toString() ?? '') ?? 0,
      recordId: json['recordId'] is int
          ? json['recordId'] as int
          : int.tryParse(json['recordId']?.toString() ?? '') ?? 0,
      number: json['number'] is int
          ? json['number'] as int
          : int.tryParse(json['number']?.toString() ?? '') ?? 0,
      severity: json['severity'] as String? ?? 'initial',
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString())
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'recordId': recordId,
      'number': number,
      'severity': severity,
      'createdAt': createdAt?.toIso8601String(),
    };
  }
}

/// [ExportedRecordModel] ข้อมูลการส่งออกรายงาน (PDF)
class ExportedRecordModel {
  final int id;
  final int recordId;
  final String type;
  final String pdfUrl;
  final DateTime? expiresAt;
  final DateTime? createdAt;

  ExportedRecordModel({
    required this.id,
    required this.recordId,
    required this.type,
    required this.pdfUrl,
    this.expiresAt,
    this.createdAt,
  });

  factory ExportedRecordModel.fromJson(Map<String, dynamic> json) {
    return ExportedRecordModel(
      id: json['id'] is int
          ? json['id'] as int
          : int.tryParse(json['id']?.toString() ?? '') ?? 0,
      recordId: json['recordId'] is int
          ? json['recordId'] as int
          : int.tryParse(json['recordId']?.toString() ?? '') ?? 0,
      type: json['type'] as String? ?? '',
      pdfUrl: json['pdfUrl'] as String? ?? '',
      expiresAt: json['expiresAt'] != null
          ? DateTime.tryParse(json['expiresAt'].toString())
          : null,
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString())
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'recordId': recordId,
      'type': type,
      'pdfUrl': pdfUrl,
      'expiresAt': expiresAt?.toIso8601String(),
      'createdAt': createdAt?.toIso8601String(),
    };
  }
}

/// [RecordModel] ผลการสแกน/ตรวจคัดกรองแต่ละรอบ
class RecordModel {
  final int id;
  final int userId;
  final int totalInitial;
  final int totalModerate;
  final int totalAdvance;
  final int score;
  final DateTime? createdAt;
  final UserModel? user;
  final List<RecordImageModel> recordImages;
  final List<ToothAssessmentModel> toothAssessments;
  final ExportedRecordModel? exportedRecord;

  RecordModel({
    required this.id,
    required this.userId,
    required this.totalInitial,
    required this.totalModerate,
    required this.totalAdvance,
    required this.score,
    this.createdAt,
    this.user,
    this.recordImages = const [],
    this.toothAssessments = const [],
    this.exportedRecord,
  });

  int get totalTeethDetected => totalInitial + totalModerate + totalAdvance;

  factory RecordModel.fromJson(Map<String, dynamic> json) {
    return RecordModel(
      id: json['id'] is int
          ? json['id'] as int
          : int.tryParse(json['id']?.toString() ?? '') ?? 0,
      userId: json['userId'] is int
          ? json['userId'] as int
          : int.tryParse(json['userId']?.toString() ?? '') ?? 0,
      totalInitial: json['total_initial'] is int
          ? json['total_initial'] as int
          : int.tryParse(json['total_initial']?.toString() ?? '') ?? 0,
      totalModerate: json['total_moderate'] is int
          ? json['total_moderate'] as int
          : int.tryParse(json['total_moderate']?.toString() ?? '') ?? 0,
      totalAdvance: json['total_advance'] is int
          ? json['total_advance'] as int
          : int.tryParse(json['total_advance']?.toString() ?? '') ?? 0,
      score: json['score'] is int
          ? json['score'] as int
          : int.tryParse(json['score']?.toString() ?? '') ?? 0,
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString())
          : null,
      user: json['user'] != null && json['user'] is Map<String, dynamic>
          ? UserModel.fromJson(json['user'] as Map<String, dynamic>)
          : null,
      recordImages: (json['recordImages'] as List<dynamic>?)
              ?.map((e) => RecordImageModel.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
      toothAssessments: (json['toothAssessments'] as List<dynamic>?)
              ?.map((e) =>
                  ToothAssessmentModel.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
      exportedRecord: json['exportedRecord'] != null &&
              json['exportedRecord'] is Map<String, dynamic>
          ? ExportedRecordModel.fromJson(
              json['exportedRecord'] as Map<String, dynamic>)
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'userId': userId,
      'total_initial': totalInitial,
      'total_moderate': totalModerate,
      'total_advance': totalAdvance,
      'score': score,
      'createdAt': createdAt?.toIso8601String(),
      'user': user?.toJson(),
      'recordImages': recordImages.map((e) => e.toJson()).toList(),
      'toothAssessments': toothAssessments.map((e) => e.toJson()).toList(),
      'exportedRecord': exportedRecord?.toJson(),
    };
  }
}
