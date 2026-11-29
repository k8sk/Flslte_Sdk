import '../core/config/constants/response_keys.dart';
import '../core/utils/json_read.dart';

/// Credentials returned by the login and register endpoints.
///
/// [accessToken] is the value servers expect in the `Authorization` header
/// (`auth_data`). [subscriptionToken] is the 32 character subscription secret
/// (`token`) and must never be used for API authentication.
class AuthResult {
  const AuthResult({
    required this.accessToken,
    required this.subscriptionToken,
    required this.isAdmin,
  });

  /// Decodes a login/register payload.
  ///
  /// Returns `null` when the panel omitted `auth_data`, because no other field
  /// can stand in as an access token; the API layer turns that into
  /// `EnvelopeException` with the host's own message.
  static AuthResult? tryFromJson(Map<String, dynamic> json) {
    final accessToken = JsonRead.textOrNull(json[ResponseKey.authData]);
    if (accessToken == null) {
      return null;
    }
    return AuthResult(
      accessToken: accessToken,
      subscriptionToken: JsonRead.text(json[ResponseKey.subscriptionToken]),
      isAdmin: JsonRead.boolean(json[ResponseKey.isAdmin]),
    );
  }

  final String accessToken;
  final String subscriptionToken;
  final bool isAdmin;

  /// Redacted description safe for logs.
  ///
  /// Both tokens are secrets, so only their presence is reported.
  @override
  String toString() =>
      'AuthResult(isAdmin: $isAdmin, hasAccessToken: ${accessToken.isNotEmpty}, '
      'hasSubscriptionToken: ${subscriptionToken.isNotEmpty})';
}
