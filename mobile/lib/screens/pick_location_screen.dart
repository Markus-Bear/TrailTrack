import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../services/trail_api.dart';
import '../widgets/trail_mini_map.dart';

/// A map of the trail on which the user taps where a problem is. Closes with
/// the tapped point, or with nothing if the user goes back.
class PickLocationScreen extends StatefulWidget {
  const PickLocationScreen({
    super.key,
    required this.trailId,
    required this.trailName,
    this.api,
    this.initial,
  });

  final int trailId;
  final String trailName;
  final TrailApi? api;

  /// A point picked earlier, shown as the starting pin.
  final LatLng? initial;

  @override
  State<PickLocationScreen> createState() => _PickLocationScreenState();
}

class _PickLocationScreenState extends State<PickLocationScreen> {
  late final Future<List<List<LatLng>>?> _route = (widget.api ?? TrailApi())
      .fetchRoute(widget.trailId);
  late LatLng? _picked = widget.initial;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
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
      body: FutureBuilder(
        future: _route,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final route = snapshot.data;
          if (snapshot.hasError || route == null || route.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'The map of this trail could not be loaded. '
                  'Use your location instead, or try again later.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Tap the trail where the problem is. '
                  'The report is placed on the nearest point of the trail.',
                  style: text.bodyMedium,
                ),
              ),
              Expanded(
                child: TrailMiniMap(
                  route: route,
                  pins: [
                    if (_picked != null) MapPin(_picked!, label: 'Chosen spot'),
                  ],
                  onTap: (point) => setState(() => _picked = point),
                ),
              ),
            ],
          );
        },
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: FilledButton(
            onPressed: _picked == null
                ? null
                : () => Navigator.of(context).pop(_picked),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            child: const Text('Use this spot'),
          ),
        ),
      ),
    );
  }
}
