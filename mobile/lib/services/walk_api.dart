import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../models/walk.dart';
import 'api_client.dart';

/// Client for the backend's community walk endpoints. Every method throws an
/// [ApiException] if the request fails.
class WalkApi {
  /// @param baseUrl backend base URL, defaults to the app's own
  WalkApi({http.Client? client, String? baseUrl})
    : _api = ApiClient(client: client, baseUrl: baseUrl);

  final ApiClient _api;

  /// Walks that have not started yet, soonest first. Needs no login.
  ///
  /// @param thisWeek only walks in the next 7 days
  /// @param near only walks on trails starting near this position, which is
  ///        sent only with this request
  /// @param radiusKm how far from [near] to look
  /// @return the walks
  Future<List<WalkSummary>> fetchUpcoming({
    bool thisWeek = false,
    LatLng? near,
    double? radiusKm,
  }) async => _list(
    await _api.send(
      'GET',
      '/api/walks',
      query: {
        if (thisWeek) 'thisWeek': 'true',
        if (near != null) ...{
          'lat': '${near.latitude}',
          'lon': '${near.longitude}',
          if (radiusKm != null) 'radiusKm': '$radiusKm',
        },
      },
    ),
  );

  /// The walks the user is going to, interested in or organising, including
  /// cancelled ones and those that started in the last 30 days.
  ///
  /// @param token the user's login token
  /// @return the walks, those still to come first
  Future<List<WalkSummary>> fetchMine(String token) async =>
      _list(await _api.send('GET', '/api/walks/mine', token: token));

  static List<WalkSummary> _list(Object? walks) => [
    for (final walk in walks as List)
      WalkSummary.fromJson(walk as Map<String, dynamic>),
  ];
}
