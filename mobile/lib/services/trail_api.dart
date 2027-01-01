import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../models/trail.dart';
import '../models/trail_detail.dart';
import '../models/trail_search_result.dart';
import 'api_client.dart';
import 'trail_store.dart';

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
  /// @param store where to keep the trails for opening the app without a
  ///        signal, or null not to
  TrailApi({http.Client? client, String? baseUrl, this._store})
    : _api = ApiClient(client: client, baseUrl: baseUrl);

  final ApiClient _api;
  final TrailStore? _store;

  /// Fetches every trail for display on the map, and keeps them for
  /// [fetchRoute] and [savedTrails].
  ///
  /// @return the trails, ordered by name
  /// @throws TrailApiException if the backend cannot be reached or responds
  ///         with an error
  Future<List<Trail>> fetchTrails() async {
    var features = const <Object?>[];
    final trails = await _get(
      '/api/trails',
      readObject((json) {
        final parsed = Trail.listFromFeatureCollection(json);
        features = json['features'] as List;
        return parsed;
      }),
    );
    _routeCache[_api.baseUrl] = Future.value(trails);
    unawaited(_save(features));
    return trails;
  }

  Future<void> _save(List<Object?> features) async {
    try {
      await _store?.save((features: features, savedAt: DateTime.now()));
    } on Exception {
      // The trails on show do not depend on the saved copy.
    }
  }

  /// The trails as they were last downloaded, for when there is no signal.
  ///
  /// @return the trails and when they were saved, or null if there are none
  ///         or they cannot be read
  Future<({List<Trail> trails, DateTime savedAt})?> savedTrails() async {
    try {
      final saved = await _store?.load();
      if (saved == null) return null;
      final trails = Trail.listFromFeatureCollection({
        'features': saved.features,
      });
      _routeCache[_api.baseUrl] ??= Future.value(trails);
      return (trails: trails, savedAt: saved.savedAt);
    } on Exception {
      return null;
    } on TypeError {
      // Saved by a version of the app that expected other fields.
      return null;
    }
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
    return _get('/api/trails/$id', readObject(TrailDetail.fromJson));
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
    return _get('/api/trails/search', readList(TrailSearchResult.fromJson), {
      if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
      if (difficulties.isNotEmpty)
        'difficulty': difficulties.map((d) => d.label).join(','),
      if (near != null) ...{
        'lat': near.latitude.toStringAsFixed(3),
        'lon': near.longitude.toStringAsFixed(3),
        if (radiusKm != null) 'radiusKm': '$radiusKm',
      },
    });
  }

  Future<T> _get<T>(
    String path,
    T Function(Object?) parse, [
    Map<String, String>? query,
  ]) async {
    try {
      return await _api.sendParsed('GET', path, parse: parse, query: query);
    } on ApiException catch (e) {
      throw TrailApiException(e.message, notFound: e.statusCode == 404);
    }
  }
}
