import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../models/route_geometry.dart';
import '../services/location_service.dart';
import '../services/trail_api.dart';
import '../widgets/trail_mini_map.dart';

/// A map of the trail on which the user shows where a problem is. Every pin
/// is moved onto the nearest point of the trail. Given the phone's position,
/// the pin starts on the trail nearest to it, with a circle for how far out
/// the position may be, and the user can tap to move it. Closes with the
/// point, or with nothing if the user goes back.
class PickLocationScreen extends StatefulWidget {
  const PickLocationScreen({
    super.key,
    required this.trailId,
    required this.trailName,
    this.api,
    this.initial,
    this.myPosition,
  });

  /// How far from the trail, in metres, a position may be to be placed on
  /// it. The backend refuses locations further away.
  static const maxMetresFromTrail = 100.0;

  final int trailId;
  final String trailName;
  final TrailApi? api;

  /// A point picked earlier, shown as the starting pin.
  final LatLng? initial;

  /// The phone's position, from which the pin starts when there is no
  /// [initial] point. Only shown on this screen.
  final LocationFound? myPosition;

  @override
  State<PickLocationScreen> createState() => _PickLocationScreenState();
}

class _PickLocationScreenState extends State<PickLocationScreen> {
  List<List<LatLng>>? _route;
  bool _loading = true;
  LatLng? _picked;

  /// How far the phone's position is from the trail, if too far to start
  /// the pin there.
  double? _tooFarMetres;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    List<List<LatLng>>? route;
    try {
      route = await (widget.api ?? TrailApi()).fetchRoute(widget.trailId);
    } on TrailApiException {
      route = null;
    }
    if (!mounted) return;
    final start = widget.initial ?? widget.myPosition?.position;
    final snapped = route == null || start == null
        ? null
        : snapToRoute(route, start);
    setState(() {
      _route = route;
      _loading = false;
      if (snapped == null) return;
      if (widget.initial == null &&
          snapped.metresAway > PickLocationScreen.maxMetresFromTrail) {
        _tooFarMetres = snapped.metresAway;
      } else {
        _picked = snapped.point;
      }
    });
  }

  void _pick(LatLng point) {
    final snapped = snapToRoute(_route!, point);
    if (snapped == null) return;
    setState(() {
      _picked = snapped.point;
      _tooFarMetres = null;
    });
  }

  String get _instructions {
    if (_tooFarMetres case final metres?) {
      return 'You seem to be about ${metres.round()} m from this trail. '
          'Tap the trail where the problem is.';
    }
    if (widget.myPosition != null && widget.initial == null) {
      return 'The pin is on the trail nearest to you. The blue circle shows '
          'how accurate your position is. Tap the trail to move the pin.';
    }
    return 'Tap the trail where the problem is. '
        'The pin goes on the nearest point of the trail.';
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final route = _route;
    final mine = widget.myPosition;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Where is it?'),
            Text(
              widget.trailName,
              style: text.bodySmall,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
      body: switch ((_loading, route)) {
        (true, _) => const Center(child: CircularProgressIndicator()),
        (false, final route?) when route.isNotEmpty => Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(_instructions, style: text.bodyMedium),
            ),
            Expanded(
              child: TrailMiniMap(
                route: route,
                pins: [
                  if (_picked != null) MapPin(_picked!, label: 'Chosen spot'),
                ],
                position: mine == null
                    ? null
                    : AccuracyCircle(mine.position, mine.accuracyMetres ?? 0),
                focus: widget.initial == null && _tooFarMetres == null
                    ? _picked
                    : null,
                onTap: _pick,
              ),
            ),
          ],
        ),
        _ => const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'The map of this trail could not be loaded. '
              'Choose "Whole trail or not sure" instead, or try again later.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      },
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: FilledButton(
            onPressed: _picked == null
                ? null
                : () => Navigator.of(context).pop(_picked),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            child: const Text('Use this spot'),
          ),
        ),
      ),
    );
  }
}
