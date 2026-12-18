import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../models/new_walk.dart';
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
          'lat': near.latitude.toStringAsFixed(3),
          'lon': near.longitude.toStringAsFixed(3),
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

  /// @param id the walk's id
  /// @param token the user's login token, or null for a guest, who is not
  ///        told the meeting point
  /// @return the walk
  Future<WalkDetail> fetchWalk(int id, {String? token}) async =>
      _detail(await _api.send('GET', '/api/walks/$id', token: token));

  /// Creates a walk with the user as its organiser. Sending the same
  /// [clientRef] again returns the walk already stored, as it was sent first.
  ///
  /// @param walk the walk
  /// @param clientRef a UUID made once per walk
  /// @param token the user's login token
  /// @return the stored walk
  Future<WalkDetail> create(
    NewWalk walk,
    String clientRef,
    String token,
  ) async => _detail(
    await _api.send(
      'POST',
      '/api/walks',
      token: token,
      body: walk.toJson(clientRef),
    ),
  );

  /// Says whether the user is going or interested, replacing any earlier
  /// answer. Sending the same answer twice does no harm.
  ///
  /// @param id the walk's id
  /// @param status the answer
  /// @param token the user's login token
  /// @return the updated walk
  Future<WalkDetail> respond(int id, RsvpStatus status, String token) async =>
      _detail(
        await _api.send(
          'PUT',
          '/api/walks/$id/rsvp',
          token: token,
          body: {'status': status.apiName},
        ),
      );

  /// Takes back the user's answer. The organiser cannot leave.
  ///
  /// @param id the walk's id
  /// @param token the user's login token
  /// @return the updated walk
  Future<WalkDetail> leave(int id, String token) async =>
      _detail(await _api.send('DELETE', '/api/walks/$id/rsvp', token: token));

  /// Cancels the walk, which only its organiser can do.
  ///
  /// @param id the walk's id
  /// @param token the user's login token
  /// @return the cancelled walk
  Future<WalkDetail> cancel(int id, String token) async =>
      _detail(await _api.send('POST', '/api/walks/$id/cancel', token: token));

  /// Who is coming, which only the organiser and people going can see.
  ///
  /// @param id the walk's id
  /// @param token the user's login token
  /// @return the people going, then the people interested
  Future<List<Attendee>> fetchAttendees(int id, String token) async {
    final people = await _api.send(
      'GET',
      '/api/walks/$id/attendees',
      token: token,
    );
    return [
      for (final person in people as List)
        Attendee.fromJson(person as Map<String, dynamic>),
    ];
  }

  static WalkDetail _detail(Object? walk) =>
      WalkDetail.fromJson(walk as Map<String, dynamic>);

  static List<WalkSummary> _list(Object? walks) => [
    for (final walk in walks as List)
      WalkSummary.fromJson(walk as Map<String, dynamic>),
  ];
}
