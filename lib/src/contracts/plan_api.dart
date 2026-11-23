import '../models/plan.dart';

/// Plan catalogue available to the signed-in user.
abstract interface class PlanApi {
  /// All plans the current user may buy, already filtered by the panel.
  Future<List<Plan>> getPlans();

  /// A single plan.
  ///
  /// Returns `null` when the plan does not exist or is not offered to the
  /// current user.
  Future<Plan?> getPlan(int id);
}
