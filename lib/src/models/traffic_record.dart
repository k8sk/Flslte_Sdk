import '../core/utils/json_read.dart';

/// One daily traffic record from `/user/stat/getTrafficLog`.
class TrafficRecord {
  factory TrafficRecord.fromJson(Map<String, dynamic> json) => TrafficRecord(
    uploadBytes: JsonRead.integer(json['u']),
    downloadBytes: JsonRead.integer(json['d']),
    rate: JsonRead.decimal(json['server_rate'], fallback: 1),
    recordedAt: JsonRead.timestamp(json['record_at']),
  );

  const TrafficRecord({
    required this.uploadBytes,
    required this.downloadBytes,
    required this.rate,
    this.recordedAt,
  });

  final int uploadBytes;
  final int downloadBytes;

  /// Server multiplier applied to this record, e.g. `1.0`.
  final double rate;

  final DateTime? recordedAt;

  int get totalBytes => uploadBytes + downloadBytes;
}
