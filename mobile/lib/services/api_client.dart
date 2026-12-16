import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config.dart';

/// Thrown when a request to the backend fails.
class ApiException implements Exception {
  const ApiException(
    this.message, {
    this.statusCode,
    this.fieldErrors = const {},
  });

  /// A message that can be shown to the user.
  final String message;

  /// The backend's HTTP status, or null if it could not be reached.
  final int? statusCode;

  /// Messages for individual fields the backend rejected, keyed by field
  /// name.
  final Map<String, String> fieldErrors;

  /// Whether the backend could not be reached.
  bool get noConnection => statusCode == null;

  /// Whether the request needs a login, or the login token sent with it is no
  /// longer valid.
  bool get loginNeeded => statusCode == 401;

  @override
  String toString() => 'ApiException($statusCode): $message';
}

/// Sends JSON requests to the backend and turns every failure into an
/// [ApiException].
class ApiClient {
  /// @param baseUrl backend base URL, defaults to [apiBaseUrl]
  ApiClient({http.Client? client, String? baseUrl})
    : _client = client ?? http.Client(),
      baseUrl = baseUrl ?? apiBaseUrl;

  static const _timeout = Duration(seconds: 15);

  final http.Client _client;
  final String baseUrl;

  /// Sends a request and waits up to 15 seconds for the answer.
  ///
  /// @param method the HTTP method, e.g. "GET"
  /// @param path the path below the base URL, e.g. "/api/trails"
  /// @param query query parameters, if any
  /// @param token the user's login token, or null to send the request as a
  ///        guest
  /// @param body sent as JSON, if given
  /// @return the decoded JSON answer, or null if it is empty
  /// @throws ApiException if the backend cannot be reached or answers with an
  ///         error
  Future<Object?> send(
    String method,
    String path, {
    Map<String, String>? query,
    String? token,
    Object? body,
  }) async {
    final url = Uri.parse('$baseUrl$path');
    final request = http.Request(
      method,
      query == null || query.isEmpty
          ? url
          : url.replace(queryParameters: query),
    );
    if (token != null) request.headers['Authorization'] = 'Bearer $token';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }

    final http.Response response;
    try {
      response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(_timeout);
    } on Exception {
      throw const ApiException(
        'Could not reach the server. Check your connection and try again.',
      );
    }
    if (response.statusCode < 200 || response.statusCode > 299) {
      throw _errorFrom(response, sentToken: token != null);
    }
    if (response.body.isEmpty) return null;
    try {
      return jsonDecode(response.body);
    } on FormatException {
      throw ApiException(_unknownError, statusCode: response.statusCode);
    }
  }

  static const _unknownError = 'Something went wrong. Please try again.';

  /// Reads the backend's problem detail: its "detail" message and, for
  /// validation failures, its per-field "errors".
  static ApiException _errorFrom(
    http.Response response, {
    required bool sentToken,
  }) {
    final status = response.statusCode;
    if (status == 401 && sentToken) {
      return ApiException(
        'Your login has expired. Please log in again.',
        statusCode: status,
      );
    }
    Object? problem;
    try {
      problem = jsonDecode(response.body);
    } on FormatException {
      // Not from the backend itself, e.g. the hosting provider's error page.
    }
    if (problem is! Map<String, dynamic>) {
      return ApiException(_unknownError, statusCode: status);
    }
    final detail = problem['detail'];
    final errors = problem['errors'];
    return ApiException(
      detail is String ? detail : _unknownError,
      statusCode: status,
      fieldErrors: errors is Map<String, dynamic>
          ? errors.map((field, message) => MapEntry(field, '$message'))
          : const {},
    );
  }
}
