import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/trail_search_result.dart';
import '../services/location_service.dart';
import '../services/trail_api.dart';
import '../view_models/search_view_model.dart';
import 'trail_detail_screen.dart';

/// Search trails by name and difficulty, or near the phone's position with "Near me".
class SearchScreen extends StatelessWidget {
  const SearchScreen({
    super.key,
    this.api,
    this.location,
    this.autofocus = true,
    this.picking = false,
  });

  final TrailApi? api;
  final LocationService? location;

  /// Whether the search box takes focus, opening the keyboard, when shown.
  final bool autofocus;

  /// Whether tapping a trail closes the screen with it, rather than opening
  /// its page.
  final bool picking;

  /// Opens the screen to choose a trail.
  ///
  /// @return the trail, or null if none was chosen
  static Future<TrailSearchResult?> pick(
    BuildContext context, {
    TrailApi? api,
    LocationService? location,
  }) => Navigator.of(context).push<TrailSearchResult>(
    MaterialPageRoute(
      builder: (_) => SearchScreen(
        api: api,
        location: location,
        autofocus: false,
        picking: true,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => SearchViewModel(
        api: api ?? TrailApi(),
        location: location ?? const DeviceLocationService(),
      )..search(),
      child: _SearchView(api: api, autofocus: autofocus, picking: picking),
    );
  }
}

class _SearchView extends StatelessWidget {
  const _SearchView({this.api, required this.autofocus, required this.picking});

  final TrailApi? api;
  final bool autofocus;
  final bool picking;

  void _choose(BuildContext context, TrailSearchResult result) {
    if (picking) {
      Navigator.of(context).pop(result);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TrailDetailScreen(
          trailId: result.id,
          trailName: result.name,
          api: api,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final model = context.watch<SearchViewModel>();
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(picking ? 'Choose a trail' : 'Search trails')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            autofocus: autofocus,
            textInputAction: TextInputAction.search,
            onChanged: model.setQuery,
            onSubmitted: (_) => model.search(),
            decoration: const InputDecoration(
              hintText: 'Search by name',
              prefixIcon: Icon(Icons.search),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final difficulty in SearchViewModel.difficultyOptions)
                FilterChip(
                  label: Text(difficulty.label),
                  selected: model.difficulties.contains(difficulty),
                  onSelected: (chosen) =>
                      model.setDifficulty(difficulty, chosen),
                ),
            ],
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Near me'),
            subtitle: const Text('Uses your location'),
            value: model.nearMe,
            onChanged: model.setNearMe,
          ),
          if (model.locationMessage != null)
            Text(
              model.locationMessage!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (model.nearMe)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final km in SearchViewModel.radiusOptions)
                  ChoiceChip(
                    label: Text('${km.round()} km'),
                    selected: model.radiusKm == km,
                    onSelected: (_) => model.setRadius(km),
                  ),
              ],
            ),
          const SizedBox(height: 12),
          // Shown over the previous results while a new search runs.
          if (model.loading && model.results.isNotEmpty)
            const LinearProgressIndicator(),
          if (model.loading && model.results.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (model.error != null)
            _Message(message: model.error!, onRetry: model.search)
          else if (model.results.isEmpty)
            _Message(
              message: switch ((model.nearMe, model.canWidenDifficulties)) {
                (true, true) =>
                  'No trails found. Try a wider radius or choose more '
                      'difficulties.',
                (true, false) => 'No trails found. Try a wider radius.',
                (false, true) => 'No trails found. Try more difficulties.',
                (false, false) => 'No trails found.',
              },
            )
          else ...[
            Text(
              '${model.results.length} '
              '${model.results.length == 1 ? 'trail' : 'trails'}, '
              '${model.resultsAreNearby ? 'nearest first' : 'A to Z'}',
              style: text.bodySmall,
            ),
            for (final result in model.results)
              _ResultRow(result: result, onTap: () => _choose(context, result)),
          ],
        ],
      ),
    );
  }
}

class _ResultRow extends StatelessWidget {
  const _ResultRow({required this.result, required this.onTap});

  final TrailSearchResult result;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final latest = result.latestReport;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(result.name),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(result.summary),
          const SizedBox(height: 4),
          Chip(
            visualDensity: VisualDensity.compact,
            label: Text(latest == null ? 'No recent reports' : latest.summary),
          ),
        ],
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Text(message, textAlign: TextAlign.center),
          if (onRetry != null)
            TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}
