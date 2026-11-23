import '../core/config/constants/response_keys.dart';

/// Preferences accepted by the profile update endpoint.
///
/// Lives in `models` rather than in the contract because it owns a wire shape:
/// the three names below are panel fields, and keeping them beside
/// [RequestKey] is what stops them from drifting.
class UserPreferences {
  const UserPreferences({
    this.remindExpire,
    this.remindTraffic,
    this.autoRenewal,
  });

  final bool? remindExpire;
  final bool? remindTraffic;

  /// V2Board only; ignored elsewhere.
  final bool? autoRenewal;

  Map<String, dynamic> toJson() => <String, dynamic>{
    if (remindExpire != null) RequestKey.remindExpire: remindExpire! ? 1 : 0,
    if (remindTraffic != null) RequestKey.remindTraffic: remindTraffic! ? 1 : 0,
    if (autoRenewal != null) RequestKey.autoRenewal: autoRenewal! ? 1 : 0,
  };

  bool get isEmpty => toJson().isEmpty;
}
