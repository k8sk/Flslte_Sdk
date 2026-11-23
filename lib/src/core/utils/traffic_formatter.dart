import '../config/constants/traffic_unit.dart';

/// Presentation helpers for traffic counters.
abstract final class TrafficFormatter {
  /// Remaining bytes for [total] minus [used], floored at zero.
  static int remaining({required int total, required int used}) {
    final left = total - used;
    return left > 0 ? left : 0;
  }

  /// Usage ratio in the range `0.0`–`1.0`; zero when [total] is unknown.
  static double usageRatio({required int total, required int used}) {
    if (total <= 0) {
      return 0;
    }
    final ratio = used / total;
    return ratio > 1 ? 1 : ratio;
  }

  /// Formats [bytes] with the largest applicable unit.
  static String humanize(int bytes, {int fractionDigits = 2}) {
    if (bytes <= 0) {
      return '0 B';
    }
    if (bytes >= TrafficUnit.bytesPerGb) {
      return '${TrafficUnit.toGb(bytes).toStringAsFixed(fractionDigits)} GB';
    }
    if (bytes >= TrafficUnit.bytesPerMb) {
      final mb = bytes / TrafficUnit.bytesPerMb;
      return '${mb.toStringAsFixed(fractionDigits)} MB';
    }
    if (bytes >= TrafficUnit.bytesPerKb) {
      final kb = bytes / TrafficUnit.bytesPerKb;
      return '${kb.toStringAsFixed(fractionDigits)} KB';
    }
    return '$bytes B';
  }

  /// Whether the subscription may be used right now.
  static bool isUsable({
    required bool banned,
    required int total,
    required DateTime? expiredAt,
    DateTime? now,
  }) {
    if (banned || total <= 0) {
      return false;
    }
    if (expiredAt == null) {
      return true;
    }
    return expiredAt.isAfter(now ?? DateTime.now());
  }
}
