import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../models/condition_report.dart';
import '../models/trail.dart';
import '../models/trail_site.dart';
import '../services/location_service.dart';
import '../services/trail_api.dart';
import '../widgets/ireland_limits.dart';
import '../widgets/map_overlays.dart';
import '../widgets/route_style.dart';
import 'search_screen.dart';
import 'trail_detail_screen.dart';

/// Home screen: an OpenStreetMap base map with every trail drawn on top.
///
/// Routes are drawn in the colour of their trail signs. Routes that share a
/// trailhead form a site, shown as a numbered pin when zoomed out. Tapping a
/// pin selects the site; tapping a route selects it, asking which route was
/// meant when several share the path. Tapping elsewhere clears the selection.
/// The selected route's current reports that say where the problem is, or
/// those of every route of the selected site, are shown as pins. Zoomed in,
/// every other route with a current problem has a marker halfway along it;
/// zoomed out, a site pin shows the worst problem of its routes. A route
/// reported closed is drawn dashed.
class MapScreen extends StatefulWidget {
  const MapScreen({
    super.key,
    this.api,
    this.location,
    this.onSearch,
    this.shown,
    this.active = true,
    this.now = DateTime.now,
  });

  final DateTime Function() now;
  final TrailApi? api;
  final LocationService? location;

  /// Notifies when the map is shown again, e.g. on returning to its tab, so
  /// that conditions reported in the meantime appear.
  final Listenable? shown;

  /// Whether the map tab is visible.
  final bool active;

  /// Opens search, e.g. by switching to the Search tab. Without it the
  /// search button opens the search screen on top of the map.
  final VoidCallback? onSearch;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  /// Centre of County Laois, used until the trails have loaded.
  static const _laois = LatLng(53.0, -7.4);

  /// Zoom from which individual routes are drawn at full width and site
  /// pins are hidden.
  static const _detailZoom = 12.5;

  late final TrailApi _api = widget.api ?? TrailApi();
  late final LocationService _location =
      widget.location ?? const DeviceLocationService();
  final MapController _mapController = MapController();
  final LayerHitNotifier<Trail> _hitNotifier = ValueNotifier(null);

  List<Trail> _trails = const [];

  /// Where each route's condition marker goes, by trail id.
  Map<int, LatLng> _halfway = const {};
  List<TrailSite> _sites = const [];
  Map<String, TrailSite> _siteById = const {};
  TrailSite? _selectedSite;
  Trail? _selectedTrail;
  bool _loading = true;
  bool _mapReady = false;
  bool _zoomedIn = false;

  /// The sites shown as pins. National Waymarked Ways are already visible as
  /// long yellow lines, so they get no pin.
  Iterable<TrailSite> get _pinnedSites =>
      _sites.where((s) => !isNationalWay(s.routes.first));

  /// The phone's position, once the user asks to see it. Kept only on the
  /// map, never sent anywhere.
  LatLng? _myPosition;
  double? _myAccuracyMetres;

  Timer? _expiry;
  DateTime? _expiresAt;
  late final AppLifecycleListener _lifecycle;

  /// The oldest position "Show my location" draws.
  static const _maxLastKnownAge = Duration(minutes: 2);
  bool _locating = false;
  String? _error;
  DateTime? _updatedAt;
  bool _refreshFailed = false;
  int _refreshRequest = 0;

  /// Current located reports of the selected route or site, shown as pins.
  List<ConditionReport> _pins = const [];

  /// Counts pin requests, so an answer for an earlier selection is ignored.
  int _pinRequest = 0;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _resume);
    widget.shown?.addListener(_refreshTrails);
    _loadTrails();
  }

  @override
  void dispose() {
    widget.shown?.removeListener(_refreshTrails);
    _expiry?.cancel();
    _lifecycle.dispose();
    _hitNotifier.dispose();
    super.dispose();
  }

  void _setTrails(List<Trail> trails, DateTime updatedAt) {
    final sites = TrailSite.group(trails);
    _updatedAt = updatedAt;
    _refreshFailed = false;
    _trails = trails;
    _sites = sites;
    _siteById = {for (final s in sites) s.id: s};
    _halfway = {for (final t in trails) t.id: ?t.halfway};
  }

  /// Shows the trails saved on the phone, if any, until the current ones
  /// arrive. Without a signal the saved ones stay, with their age.
  Future<void> _loadTrails() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final saved = await _api.savedTrails();
    if (!mounted) return;
    if (saved != null) {
      setState(() => _setTrails(saved.trails, saved.savedAt));
      _fitTo(_allPoints());
      await _fetchUpdate();
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final trails = await _api.fetchTrails();
      if (!mounted) return;
      setState(() {
        _setTrails(trails, widget.now());
        _selectedSite = null;
        _selectedTrail = null;
        _loading = false;
      });
      _fitTo(_allPoints());
    } on TrailApiException {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not load trails. Check your connection and try again.';
      });
    }
  }

  /// Fetches the trails again for their current conditions, keeping the
  /// selection and the view. Only the latest refresh can change the map.
  Future<void> _refreshTrails() async {
    if (!_loading && _updatedAt != null) await _fetchUpdate();
  }

  Future<void> _fetchUpdate() async {
    final request = ++_refreshRequest;
    try {
      final trails = await _api.fetchTrails();
      if (!mounted || request != _refreshRequest) return;
      final byId = {for (final t in trails) t.id: t};
      setState(() {
        _setTrails(trails, widget.now());
        _selectedTrail = byId[_selectedTrail?.id];
        _selectedSite = _selectedTrail != null
            ? _siteOf(_selectedTrail!)
            : _siteById[_selectedSite?.id];
      });
      // Reports made elsewhere, e.g. from a search result, get their pins.
      await _loadPins();
    } on TrailApiException {
      if (!mounted || request != _refreshRequest) return;
      setState(() => _refreshFailed = true);
    }
  }

  String _refreshMessage() {
    final updated = _updatedAt!;
    final date = DateUtils.isSameDay(updated, widget.now())
        ? ''
        : '${updated.day}/${updated.month}/${updated.year} ';
    final time = TimeOfDay.fromDateTime(updated).format(context);
    return 'Could not update conditions. Last updated $date$time.';
  }

  List<LatLng> _allPoints() => [
    for (final t in _trails)
      for (final l in t.lines) ...l,
  ];

  /// Zooms to show the given points, leaving room for the legend and the
  /// bottom card. Waits until the map has been laid out, since fitting before
  /// then calculates the zoom from a zero-size view.
  void _fitTo(List<LatLng> points) {
    if (!_mapReady || points.isEmpty) return;
    _mapController.fitCamera(
      CameraFit.bounds(
        bounds: LatLngBounds.fromPoints(points),
        padding: const EdgeInsets.fromLTRB(40, 110, 40, 270),
      ),
    );
  }

  TrailSite _siteOf(Trail trail) => _siteById[trail.siteId]!;

  void _selectSite(TrailSite site) {
    setState(() {
      _pins = const [];
      _selectedSite = site;
      _selectedTrail = site.hasSeveralRoutes ? null : site.routes.single;
    });
    _fitTo(site.allPoints);
    _loadPins();
  }

  void _selectTrail(Trail trail) {
    setState(() {
      _pins = const [];
      _selectedSite = _siteOf(trail);
      _selectedTrail = trail;
    });
    _loadPins();
  }

  void _clearSelection() {
    setState(() {
      _selectedSite = null;
      _selectedTrail = null;
    });
    _loadPins();
  }

  /// Fetches the current located reports of the selected route, or of every
  /// route of the selected site, and shows them as pins. Reports shared by
  /// several routes are shown once.
  Future<void> _loadPins() async {
    final routes = _selectedTrail != null
        ? [_selectedTrail!]
        : (_selectedSite?.routes ?? const <Trail>[]);
    final request = ++_pinRequest;
    if (routes.isEmpty) {
      setState(() => _pins = const []);
      return;
    }
    try {
      final perRoute = await Future.wait(routes.map(_locatedReports));
      if (!mounted || request != _pinRequest) return;
      final seen = <int>{};
      setState(() {
        _pins = [
          for (final reports in perRoute)
            for (final report in reports)
              if (seen.add(report.id)) report,
        ]..sort(ConditionReport.worstFirst);
      });
    } on TrailApiException {
      // Pins are extra information; the map works without them.
      if (mounted && request == _pinRequest) setState(() => _pins = const []);
    }
  }

  Future<List<ConditionReport>> _locatedReports(Trail trail) async {
    final detail = await _api.fetchTrailDetail(trail.id);
    return [
      for (final report in detail.currentConditions)
        if (report.pin != null) report,
    ];
  }

  void _showPin(ConditionReport report) {
    final elsewhere =
        report.trailName != null &&
        (_selectedSite?.routes.every((t) => t.id != report.trailId) ?? false);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            [
              '${report.summary} | ${timeAgo(report.reportedAt, DateTime.now())}',
              if (elsewhere) 'Reported on ${report.trailName}',
              if (report.note != null) report.note!,
            ].join('\n'),
          ),
        ),
      );
  }

  void _resume() {
    if (widget.active && ModalRoute.of(context)?.isCurrent == true) {
      _refreshTrails();
    }
    final expires = _expiresAt;
    if (expires != null && !widget.now().isBefore(expires)) _clearPosition();
  }

  void _clearPosition() {
    _expiry?.cancel();
    setState(() {
      _expiresAt = null;
      _myPosition = null;
      _myAccuracyMetres = null;
    });
  }

  /// Shows the phone's position on the map, with how far out it may be, and
  /// centres on it, asking for location permission the first time. A last
  /// known position older than [_maxLastKnownAge] is refused, as it would be
  /// drawn as where the walker is now. So is one outside [irelandBounds], which
  /// the map cannot show.
  Future<void> _showMyLocation() async {
    setState(() => _locating = true);
    LocationResult result;
    try {
      result = await _location.tryPosition();
    } finally {
      if (mounted) setState(() => _locating = false);
    }
    if (!mounted) return;
    final now = widget.now();
    final fixedAt = result is LocationFound ? result.fixedAt : null;
    final expires = (fixedAt ?? now).add(_maxLastKnownAge);
    if (!expires.isAfter(now)) {
      result = const LocationUnavailable(
        'Could not find where you are now. Try again somewhere more open.',
      );
    } else if (result is LocationFound &&
        !irelandBounds.contains(result.position)) {
      result = const LocationUnavailable(
        'You are outside Ireland, so you are not on this map.',
      );
    }
    switch (result) {
      case LocationFound(:final position, :final accuracyMetres):
        setState(() {
          _expiry?.cancel();
          _expiresAt = expires;
          _expiry = Timer(expires.difference(now), _clearPosition);
          _myPosition = position;
          _myAccuracyMetres = accuracyMetres;
        });
        final zoom = _mapController.camera.zoom;
        _mapController.move(position, zoom < 13 ? 13 : zoom);
      case LocationUnavailable(:final reason, :final settingsNeeded):
        _clearPosition();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(reason),
            action: settingsNeeded
                ? SnackBarAction(
                    label: 'Settings',
                    onPressed: _location.openSettings,
                  )
                : null,
          ),
        );
    }
  }

  Future<void> _onRouteTapped() async {
    final hit = _hitNotifier.value;
    if (hit == null || hit.hitValues.isEmpty) return;
    // A route split into several sections can be hit more than once.
    final routes = hit.hitValues.toSet().toList();
    if (routes.length == 1) {
      _selectTrail(routes.single);
      return;
    }
    final chosen = await chooseRoute(context, routes, _siteOf);
    if (chosen != null && mounted) _selectTrail(chosen);
  }

  @override
  Widget build(BuildContext context) {
    final legend = RouteLegend(
      problems: _trails.any((t) => t.worstProblem != null),
      closures: _trails.any((t) => t.closed),
    );
    final scaler = MediaQuery.textScalerOf(context);
    final compact = scaler.scale(12) > 18;
    final pinSize = (14 + scaler.scale(14)).clamp(28.0, 36.0);
    final iconSize = (10 + scaler.scale(14)).clamp(24.0, 36.0);
    final buttonSize = iconSize + 24;
    final buttonConstraints = BoxConstraints.tight(Size.square(buttonSize));
    return Scaffold(
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _laois,
              initialZoom: 9,
              minZoom: irelandMinZoom,
              cameraConstraint: CameraConstraint.containCenter(
                bounds: irelandBounds,
              ),
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
              ),
              onMapReady: () {
                _mapReady = true;
                _fitTo(_allPoints());
              },
              onPositionChanged: (camera, _) {
                final zoomedIn = camera.zoom >= _detailZoom;
                if (zoomedIn != _zoomedIn) setState(() => _zoomedIn = zoomedIn);
              },
              onTap: (_, _) => _clearSelection(),
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.github.markusbear.trailtrack',
              ),
              const IrelandOnlyLayer(),
              GestureDetector(
                onTap: _onRouteTapped,
                child: PolylineLayer<Trail>(
                  hitNotifier: _hitNotifier,
                  polylines: _buildPolylines(),
                ),
              ),
              MarkerLayer(
                markers: [
                  // Zoomed out, the site pins show the worst problem instead.
                  for (final trail in _trails)
                    if ((trail.worstProblem, _halfway[trail.id])
                        case (final problem?, final point?)
                        when trail != _selectedTrail &&
                            (_zoomedIn ||
                                _selectedSite != null ||
                                isNationalWay(trail)))
                      Marker(
                        point: point,
                        width: ConditionMarker.size,
                        height: ConditionMarker.size,
                        child: ConditionMarker(
                          trail: trail,
                          problem: problem,
                          onTap: () => _selectTrail(trail),
                        ),
                      ),
                ],
              ),
              if (_pins.isNotEmpty)
                MarkerLayer(
                  markers: [
                    // The last marker is on top and gets the tap.
                    for (final report in _pins.reversed)
                      Marker(
                        point: report.pin!,
                        width: 48,
                        height: 48,
                        alignment: Alignment.topCenter,
                        child: Semantics(
                          label: report.summary,
                          button: true,
                          child: GestureDetector(
                            onTap: () => _showPin(report),
                            child: Icon(
                              Icons.location_on,
                              size: 48,
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              if (_myPosition != null)
                CircleLayer(
                  circles: [
                    if (_myAccuracyMetres case final metres? when metres > 0)
                      CircleMarker(
                        point: _myPosition!,
                        radius: metres,
                        useRadiusInMeter: true,
                        color: const Color(0x331E88E5),
                        borderColor: const Color(0x881E88E5),
                        borderStrokeWidth: 1,
                      ),
                    CircleMarker(
                      point: _myPosition!,
                      radius: 9,
                      color: const Color(0xFF1E88E5),
                      borderColor: Colors.white,
                      borderStrokeWidth: 3,
                    ),
                  ],
                ),
              if (!_zoomedIn && _selectedSite == null)
                MarkerLayer(
                  markers: [
                    for (final site in _pinnedSites)
                      Marker(
                        point: site.location,
                        width: SitePinArea.size,
                        height: SitePinArea.size,
                        child: SitePinArea(
                          site: site,
                          onTap: () => _selectSite(site),
                        ),
                      ),
                    for (final site in _pinnedSites)
                      Marker(
                        point: site.location,
                        width: pinSize,
                        height: pinSize,
                        child: SitePin(
                          site: site,
                          onTap: () => _selectSite(site),
                        ),
                      ),
                  ],
                ),
            ],
          ),
          SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_trails.isNotEmpty && compact)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: IconButton.filledTonal(
                      tooltip: 'Map legend',
                      iconSize: iconSize,
                      constraints: buttonConstraints,
                      icon: const Icon(Icons.legend_toggle),
                      onPressed: () => showModalBottomSheet<void>(
                        context: context,
                        showDragHandle: true,
                        builder: (_) => SingleChildScrollView(child: legend),
                      ),
                    ),
                  )
                else if (_trails.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(right: 56),
                    child: legend,
                  )
                else
                  // Leave space for Search when there is no legend.
                  SizedBox(height: buttonSize + 24),
                if (_error != null || _refreshFailed)
                  Center(
                    child: ErrorBanner(
                      message: _error ?? _refreshMessage(),
                      onRetry: _refreshFailed ? _refreshTrails : _loadTrails,
                      onHide: _refreshFailed
                          ? () => setState(() => _refreshFailed = false)
                          : null,
                    ),
                  ),
              ],
            ),
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: IconButton.filledTonal(
                  tooltip: 'Search trails',
                  iconSize: iconSize,
                  constraints: buttonConstraints,
                  icon: const Icon(Icons.search),
                  onPressed:
                      widget.onSearch ??
                      () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => SearchScreen(api: _api),
                        ),
                      ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (_selectedSite == null)
                  Padding(
                    padding: const EdgeInsets.only(right: 16, bottom: 8),
                    child: IconButton.filled(
                      constraints: buttonConstraints,
                      iconSize: iconSize,
                      tooltip: 'Show my location',
                      onPressed: _locating ? null : _showMyLocation,
                      icon: _locating
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.my_location),
                    ),
                  ),
                const AttributionBar(),
              ],
            ),
          ),
          if (_loading)
            const IgnorePointer(
              child: Center(child: CircularProgressIndicator()),
            ),
          if (_selectedSite != null)
            Align(
              alignment: Alignment.bottomCenter,
              child: SelectionCard(
                site: _selectedSite!,
                selected: _selectedTrail,
                onSelectRoute: _selectTrail,
                onViewDetails: (trail) async {
                  await Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => TrailDetailScreen(
                        trailId: trail.id,
                        trailName: trail.name,
                        api: _api,
                      ),
                    ),
                  );
                  // A report may have been added on the detail page.
                  if (mounted) _refreshTrails();
                },
              ),
            ),
        ],
      ),
    );
  }

  /// Builds the route lines. Within a site, longer routes are drawn first and
  /// wider, so where routes share a path each one stays visible as a band of
  /// its own colour.
  List<Polyline<Trail>> _buildPolylines() {
    final polylines = <Polyline<Trail>>[];
    final selectedSite = _selectedSite;
    final selectedTrail = _selectedTrail;
    final orderedSites = [
      for (final site in _sites)
        if (site != selectedSite) site,
      ?selectedSite,
    ];
    for (final site in orderedSites) {
      final routes = [
        for (final r in site.routes)
          if (r != selectedTrail) r,
        if (selectedTrail != null && selectedSite == site) selectedTrail,
      ];
      for (final trail in routes) {
        final bandWidth =
            3.0 * (site.routes.length - site.routes.indexOf(trail));
        final double width;
        final double opacity;
        if (trail == selectedTrail) {
          width = 7;
          opacity = 1;
        } else if (site == selectedSite) {
          width = bandWidth;
          opacity = selectedTrail == null ? 1 : 0.35;
        } else {
          width = _zoomedIn ? bandWidth : 2.5;
          opacity = selectedSite == null ? 1 : 0.2;
        }
        final national = isNationalWay(trail);
        for (final line in trail.lines) {
          polylines.add(
            Polyline<Trail>(
              points: line,
              hitValue: trail,
              strokeWidth: width,
              color: routeColour(trail, site).withValues(alpha: opacity),
              borderStrokeWidth: national ? 1.2 : 0,
              borderColor: Colors.black.withValues(alpha: opacity),
              pattern: trail.closed
                  ? StrokePattern.dashed(segments: [width * 2.5, width * 1.5])
                  : const StrokePattern.solid(),
            ),
          );
        }
      }
    }
    return polylines;
  }
}
