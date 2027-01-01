import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../models/condition_report.dart';
import 'api_client.dart';

/// Client for submitting condition reports.
class ReportApi {
  /// @param baseUrl backend base URL, defaults to the app's own
  ReportApi({http.Client? client, String? baseUrl})
    : _api = ApiClient(client: client, baseUrl: baseUrl);

  final ApiClient _api;

  /// Submits a report. Sending the same [clientRef] again returns the report
  /// already stored instead of creating a second one.
  ///
  /// @param trailId the trail the report is about
  /// @param token the user's login token
  /// @param severity ignored for clear reports
  /// @param clientRef a UUID made once per report, see [newClientRef]
  /// @param location optional: where on the trail the problem is
  /// @param reportedAt when the report was made, if it is sent later
  /// @return the stored report
  /// @throws ApiException if the report is rejected, the login has expired or
  ///         the server cannot be reached
  Future<ConditionReport> submit({
    required int trailId,
    required String token,
    required ConditionType conditionType,
    required Severity? severity,
    required String? note,
    required String clientRef,
    LatLng? location,
    DateTime? reportedAt,
  }) async {
    try {
      return await _api.sendParsed(
        'POST',
        '/api/trails/$trailId/reports',
        parse: readObject(ConditionReport.fromJson),
        token: token,
        body: {
          'conditionType': conditionType.apiName,
          if (conditionType != ConditionType.clear)
            'severity': severity?.apiName,
          if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
          'clientRef': clientRef,
          if (location != null)
            'location': {
              'latitude': location.latitude,
              'longitude': location.longitude,
            },
          if (reportedAt != null)
            'reportedAt': reportedAt.toUtc().toIso8601String(),
        },
      );
    } on ApiException catch (e) {
      throw ApiException(
        switch (e) {
          ApiException(unreadableSuccess: true) => 'Your report may already have been saved. Try sending it again without changing it.',
          ApiException(noConnection: true) => 'No connection, try again.',
          ApiException(loginNeeded: true) => e.message,
          // Too many reports: the message says how long to wait.
          ApiException(statusCode: 429) => e.message,
          ApiException(statusCode: 404) => 'This trail is no longer available.',
          _ =>
            e.fieldErrors['location'] ??
                e.fieldErrors['reportedAt'] ??
                'The report could not be sent. Please try again.',
        },
        statusCode: e.statusCode,
        fieldErrors: e.fieldErrors,
      );
    }
  }

  /// Says whether a reported problem is still there, in place of any earlier
  /// answer from the same user.
  ///
  /// @param token the user's login token
  /// @return whether the answer counts: false for an account under a day old
  /// @throws ApiException if the report is no longer current (404 or 409),
  ///         the login has expired or the server cannot be reached
  Future<bool> vote({
    required int reportId,
    required String token,
    required bool stillThere,
  }) async {
    try {
      return await _api.sendParsed(
        'PUT',
        '/api/reports/$reportId/vote',
        parse: readObject((json) => json['counted'] as bool),
        token: token,
        body: {'stillThere': stillThere},
      );
    } on ApiException catch (e) {
      throw ApiException(switch (e) {
        ApiException(noConnection: true) => 'No connection, try again.',
        ApiException(loginNeeded: true) => e.message,
        // Too many answers: the message says how long to wait.
        ApiException(statusCode: 429) => e.message,
        ApiException(statusCode: 404 || 409) =>
          'This report is no longer current.',
        _ => 'Your answer could not be sent. Please try again.',
      }, statusCode: e.statusCode);
    }
  }
}

/// A random version 4 UUID, used as the clientRef of a report or walk.
String newClientRef([Random? random]) {
  final rng = random ?? Random.secure();
  final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}
