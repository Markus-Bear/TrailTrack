import 'package:http/http.dart' as http;

import '../models/auth_session.dart';
import 'api_client.dart';

/// Thrown when registering or logging in fails.
class AuthApiException implements Exception {
  const AuthApiException(this.message, {this.fieldErrors = const {}});

  /// A message that can be shown to the user.
  final String message;

  /// Messages for individual fields the backend rejected, keyed by field
  /// name (displayName, email, password).
  final Map<String, String> fieldErrors;

  @override
  String toString() => 'AuthApiException: $message';
}

/// Client for the backend's account endpoints.
class AuthApi {
  /// @param baseUrl backend base URL, defaults to the app's own
  AuthApi({http.Client? client, String? baseUrl})
    : _api = ApiClient(client: client, baseUrl: baseUrl);

  final ApiClient _api;

  /// Creates an account and signs the user in.
  ///
  /// @return the new session
  /// @throws AuthApiException if the details are rejected, the email is
  ///         already registered, or the server cannot be reached
  Future<AuthSession> register({
    required String displayName,
    required String email,
    required String password,
  }) => _post('/api/auth/register', {
    'displayName': displayName,
    'email': email,
    'password': password,
  });

  /// Logs in with an email and password.
  ///
  /// @return the new session
  /// @throws AuthApiException if the email or password is wrong, or the
  ///         server cannot be reached
  Future<AuthSession> login({
    required String email,
    required String password,
  }) => _post('/api/auth/login', {'email': email, 'password': password});

  /// The backend reports its BCrypt length check under its own name; it
  /// belongs to the password field.
  static const _fieldNames = {'passwordWithinBcryptLimit': 'password'};

  Future<AuthSession> _post(String path, Map<String, String> body) async {
    try {
      return await _api.sendParsed(
        'POST',
        path,
        body: body,
        parse: readObject(AuthSession.fromJson),
      );
    } on ApiException catch (e) {
      throw AuthApiException(
        e.message,
        fieldErrors: e.fieldErrors.map(
          (field, message) => MapEntry(_fieldNames[field] ?? field, message),
        ),
      );
    }
  }
}
