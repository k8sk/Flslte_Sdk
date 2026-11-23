/// Builds a register-page invite URL from a panel supplied template.
///
/// Templates use `{baseUrl}` and `{code}` placeholders; see
/// `InviteLinkTemplate` for the per-panel values.
abstract final class InviteLinkBuilder {
  static String build({
    required String template,
    required String baseUrl,
    required String code,
  }) => template.replaceAll('{baseUrl}', baseUrl).replaceAll('{code}', code);
}
