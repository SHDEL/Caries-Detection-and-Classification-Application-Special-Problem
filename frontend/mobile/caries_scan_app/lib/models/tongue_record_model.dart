/// [TongueFeatureModel] ผลจำแนกลักษณะของลิ้นแต่ละข้อ (จากทั้งหมด 8 Labels)
class TongueFeatureModel {
  final int id;
  final int tongueRecordId;
  final String label;
  final bool isDetected;
  final double confidence;
  final double threshold;
  final DateTime? createdAt;

  TongueFeatureModel({
    required this.id,
    required this.tongueRecordId,
    required this.label,
    required this.isDetected,
    required this.confidence,
    this.threshold = 0.5,
    this.createdAt,
  });

  /// ชื่อภาษาไทยควบคู่ Label ภาษาอังกฤษ
  String get thaiTitle {
    switch (label) {
      case 'TonguePale':
        return 'ลิ้นซีด (TonguePale)';
      case 'TipSideRed':
        return 'ปลายหรือขอบลิ้นแดง (TipSideRed)';
      case 'Spot':
        return 'จุดแดงบนลิ้น (Spot)';
      case 'Ecchymosis':
        return 'จ้ำเลือด/รอยคล้ำบนลิ้น (Ecchymosis)';
      case 'Crack':
        return 'รอยแตกบนผิวลิ้น (Crack)';
      case 'Toothmark':
        return 'รอยหยักฟันที่ขอบลิ้น (Toothmark)';
      case 'FurThick':
        return 'ฝ้าลิ้นหนา (FurThick)';
      case 'FurYellow':
        return 'ฝ้าลิ้นสีเหลือง (FurYellow)';
      default:
        return label;
    }
  }

  /// คำอธิบายตามมาตรฐานของโมเดลทั้ง 8 Labels
  String get description {
    switch (label) {
      case 'TonguePale':
        return 'Indicates whether the tongue appears pale.';
      case 'TipSideRed':
        return 'Reflects if the tip or sides of the tongue are red.';
      case 'Spot':
        return 'Denotes the presence of spots on the tongue.';
      case 'Ecchymosis':
        return 'Shows whether there is ecchymosis on the tongue.';
      case 'Crack':
        return 'Indicates if there are cracks on the tongue.';
      case 'Toothmark':
        return 'Reflects the presence of tooth marks on the tongue.';
      case 'FurThick':
        return 'Describes the thickness of the tongue fur.';
      case 'FurYellow':
        return 'Indicates whether the tongue fur is yellow.';
      default:
        return '';
    }
  }

  factory TongueFeatureModel.fromJson(Map<String, dynamic> json) {
    return TongueFeatureModel(
      id: json['id'] is int
          ? json['id'] as int
          : int.tryParse(json['id']?.toString() ?? '') ?? 0,
      tongueRecordId: json['tongueRecordId'] is int
          ? json['tongueRecordId'] as int
          : int.tryParse(json['tongueRecordId']?.toString() ?? '') ?? 0,
      label: json['label'] as String? ?? '',
      isDetected: json['isDetected'] == true,
      confidence: json['confidence'] is num
          ? (json['confidence'] as num).toDouble()
          : double.tryParse(json['confidence']?.toString() ?? '') ?? 0.0,
      threshold: json['threshold'] is num
          ? (json['threshold'] as num).toDouble()
          : double.tryParse(json['threshold']?.toString() ?? '') ?? 0.5,
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString())
          : null,
    );
  }
}

/// [TongueRecordModel] ผลการตรวจคัดกรองลิ้นแต่ละรอบ
class TongueRecordModel {
  final int id;
  final int userId;
  final String imageUrl;
  final String annotatedImageUrl;
  final int detectedCount;
  final double detectorConfidence;
  final double inferenceTimeMs;
  final DateTime? createdAt;
  final List<TongueFeatureModel> features;

  TongueRecordModel({
    required this.id,
    required this.userId,
    required this.imageUrl,
    this.annotatedImageUrl = '',
    required this.detectedCount,
    this.detectorConfidence = 0.0,
    this.inferenceTimeMs = 0.0,
    this.createdAt,
    this.features = const [],
  });

  factory TongueRecordModel.fromJson(Map<String, dynamic> json) {
    return TongueRecordModel(
      id: json['id'] is int
          ? json['id'] as int
          : int.tryParse(json['id']?.toString() ?? '') ?? 0,
      userId: json['userId'] is int
          ? json['userId'] as int
          : int.tryParse(json['userId']?.toString() ?? '') ?? 0,
      imageUrl: json['imageUrl'] as String? ?? '',
      annotatedImageUrl: json['annotatedImageUrl'] as String? ?? '',
      detectedCount: json['detectedCount'] is int
          ? json['detectedCount'] as int
          : int.tryParse(json['detectedCount']?.toString() ?? '') ?? 0,
      detectorConfidence: json['detectorConfidence'] is num
          ? (json['detectorConfidence'] as num).toDouble()
          : double.tryParse(json['detectorConfidence']?.toString() ?? '') ??
              0.0,
      inferenceTimeMs: json['inferenceTimeMs'] is num
          ? (json['inferenceTimeMs'] as num).toDouble()
          : double.tryParse(json['inferenceTimeMs']?.toString() ?? '') ?? 0.0,
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString())
          : null,
      features: (json['features'] as List<dynamic>?)
              ?.map(
                (e) => TongueFeatureModel.fromJson(e as Map<String, dynamic>),
              )
              .toList() ??
          const [],
    );
  }
}
