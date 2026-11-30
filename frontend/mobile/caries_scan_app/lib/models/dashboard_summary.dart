import 'package:caries_scan_app/models/record_model.dart';
import 'package:caries_scan_app/models/user_model.dart';

/// [DashboardSummary] ข้อมูลสรุปภาพรวมสำหรับหน้า Home Dashboard
class DashboardSummary {
  final UserModel? user;
  final RecordModel? latestRecord;

  DashboardSummary({
    this.user,
    this.latestRecord,
  });

  factory DashboardSummary.fromJson(Map<String, dynamic> json) {
    return DashboardSummary(
      user: json['user'] != null && json['user'] is Map<String, dynamic>
          ? UserModel.fromJson(json['user'] as Map<String, dynamic>)
          : null,
      latestRecord:
          json['latestRecord'] != null && json['latestRecord'] is Map<String, dynamic>
              ? RecordModel.fromJson(json['latestRecord'] as Map<String, dynamic>)
              : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'user': user?.toJson(),
      'latestRecord': latestRecord?.toJson(),
    };
  }
}
