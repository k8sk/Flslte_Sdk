/// Conversion helpers for traffic values.
///
/// User traffic counters are bytes. Plan quotas are expressed in gigabytes.
abstract final class TrafficUnit {
  static const int bytesPerGb = 1073741824;
  static const int bytesPerMb = 1048576;
  static const int bytesPerKb = 1024;

  static double toGb(int bytes) => bytes / bytesPerGb;

  static int gbToBytes(num gb) => (gb * bytesPerGb).round();
}
