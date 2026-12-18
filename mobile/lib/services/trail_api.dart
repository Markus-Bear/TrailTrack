import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../models/trail.dart';
import '../models/trail_detail.dart';
import '../models/trail_search_result.dart';
import 'api_client.dart';

/// Thrown when trails cannot be loaded from the backend.
class TrailApiException implements Exception {
  const TrailApiException(this.message, {this.notFound = false});

  final String message;

  /// Whether the backend has no trail with the requested id.
  final bool notFound;

  @override
  String toString() => 'TrailApiException: $message';
}

/// Client for the backend's trail endpoints.
class TrailApi {
  /// @param baseUrl backend base URL, defaults to the app's own
  TrailApi({http.Client? client, String? baseUrl})
    : _api = ApiClient(client: client, baseUrl: baseUrl);

  final ApiClient _api;

  /// Fetches every trail for display on the map.
  ///
  /// @return the trails, ordered by name
  /// @throws TrailApiException if the backend cannot be reached or responds
  ///         with an error
  Future<List<Trail>> fetchTrails() async {
    final trails = await _get('/api/trails');
    return Trail.listFromFeatureCollection(trails as Map<String, dynamic>);
  }

  /// The route of one trail, from the same data as the map. The trails are
  /// downloaded once per backend address and kept for later calls.
  ///
  /// @param id the trail's id
  /// @return the trail's lines, or null if there is no such trail
  /// @throws TrailApiException if the trails cannot be fetched
  Future<List<List<LatLng>>?> fetchRoute(int id) async {
    final trails = await (_routeCache[_api.baseUrl] ??= fetchTrails()
        .catchError((Object e) {
          _routeCache.remove(_api.baseUrl);
          throw e;
        }));
    for (final trail in trails) {
      if (trail.id == id) return trail.lines;
    }
    return null;
  }

  static final Map<String, Future<List<Trail>>> _routeCache = {};

  /// Fetches one trail's details and recent condition reports.
  ///
  /// @param id the trail's id
  /// @return the trail detail
  /// @throws TrailApiException if the backend cannot be reached, responds
  ///         with an error, or has no such trail (then [TrailApiException.notFound])
  Future<TrailDetail> fetchTrailDetail(int id) async {
    final detail = await _get('/api/trails/$id');
    return TrailDetail.fromJson(detail as Map<String, dynamic>);
  }

  /// Searches trails by name, by difficulty and, with a position, by distance.
  /// The position is sent only with this request.
  ///
  /// @param query text the trail name must contain, or null for any name
  /// @param difficulties the difficulties to look for, or none for all trails
  /// @param near the searcher's position, or null to search by name only
  /// @param radiusKm how far from [near] to look
  /// @return matching trails, nearest first with a position, otherwise A to Z
  /// @throws TrailApiException if the backend cannot be reached or responds
  ///         with an error
  Future<List<TrailSearchResult>> searchTrails({
    String? query,
    Set<Difficulty> difficulties = const {},
    LatLng? near,
    double? radiusKm,
  }) async {
    final results = await _get('/api/trails/search', {
      if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
      if (difficulties.isNotEmpty)
        'difficulty': difficulties.map((d) => d.label).join(','),
      if (near != null) ...{
        'lat': near.latitude.toStringAsFixed(3),
        'lon': near.longitude.toStringAsFixed(3),
        if (radiusKm != null) 'radiusKm': '$radiusKm',
      },
    });
    return [
      for (final r in results as List)
        TrailSearchResult.fromJson(r as Map<String, dynamic>),
    ];
  }

  Future<Object?> _get(String path, [Map<String, String>? query]) async {
    try {
      return await _api.send('GET', path, query: query);
    } on ApiException catch (e) {
      throw TrailApiException(e.message, notFound: e.statusCode == 404);
    }
  }
}
