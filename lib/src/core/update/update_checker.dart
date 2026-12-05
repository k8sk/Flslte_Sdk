import 'app_update_info.dart';
import 'app_version.dart';

/// How urgently the host should prompt for an update.
enum UpdateUrgency {
  /// Already current.
  none,

  /// Newer build published; prompt at the host's discretion.
  optional,

  /// Below `minimum_supported_version` or the publisher set `force_update`.
  forced,
}

/// The decision about one installed build.
class UpdateDecision {
  const UpdateDecision({required this.urgency, this.installed, this.available});

  const UpdateDecision.none({this.installed, this.available})
    : urgency = UpdateUrgency.none;

  final UpdateUrgency urgency;
  final AppVersion? installed;
  final AppUpdateInfo? available;

  bool get requiresUpdate => urgency != UpdateUrgency.none;
  bool get isForced => urgency == UpdateUrgency.forced;
}

/// Decides whether the installed build should update.
///
/// Two independent triggers force an update: the build is older than the
/// publisher's `minimum_supported_version`, or the publisher set
/// `force_update`. Either is enough, because a server that stops accepting an
/// old client must not be second-guessed by its own "optional" flag.
class UpdateChecker {
  const UpdateChecker();

  /// Evaluates [info] against the [installed] version.
  ///
  /// Returns [UpdateUrgency.none] when [info] is missing, when the installed
  /// build is already at or above the published version, and when either
  /// version fails to parse (a malformed document must not force an update).
  UpdateDecision evaluate({
    required AppVersion? installed,
    required AppUpdateInfo? info,
  }) {
    if (installed == null || info == null) {
      return const UpdateDecision(urgency: UpdateUrgency.none);
    }
    final minimum = info.minimumSupportedVersion;
    if (minimum != null && installed < minimum) {
      return UpdateDecision(
        urgency: UpdateUrgency.forced,
        installed: installed,
        available: info,
      );
    }
    if (info.version <= installed) {
      return UpdateDecision(
        urgency: UpdateUrgency.none,
        installed: installed,
        available: info,
      );
    }
    return UpdateDecision(
      urgency: info.forceUpdate ? UpdateUrgency.forced : UpdateUrgency.optional,
      installed: installed,
      available: info,
    );
  }
}
