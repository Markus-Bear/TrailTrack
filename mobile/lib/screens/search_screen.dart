import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/trail_search_result.dart';
import '../services/location_service.dart';
import '../services/trail_api.dart';
import '../view_models/search_view_model.dart';
import '../widgets/condition_style.dart';
import '../widgets/icon_circle.dart';
import '../widgets/message_card.dart';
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

  Future<void> _choose(BuildContext context, TrailSearchResult result) async {
    if (picking) {
      Navigator.of(context).pop(result);
      return;
    }
    final model = context.read<SearchViewModel>();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TrailDetailScreen(
          trailId: result.id,
          trailName: result.name,
          api: api,
        ),
      ),
    );
    // A report may have been added on the trail's page.
    model.search();
  }

  @override
  Widget build(BuildContext context) {
    final model = context.watch<SearchViewModel>();
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(picking ? 'Choose a trail' : 'Search trails')),
      body: RefreshIndicator(
        onRefresh: model.search,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            // Keeps the end of the list above the phone's navigation buttons.
            16 + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            TextField(
              autofocus: autofocus,
              textInputAction: TextInputAction.search,
              onChanged: model.setQuery,
              onSubmitted: (_) => model.search(),
              decoration: const InputDecoration(
                hintText: 'Search by name',
                prefixIcon: Icon(Icons.search),
              ),
            ),
            const SizedBox(height: 12),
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
            const SizedBox(height: 12),
            Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: SwitchListTile(
                secondary: const IconCircle(Icons.near_me),
                title: Text(
                  'Near me',
                  style: text.bodyLarge?.copyWith(fontWeight: FontWeight.bold),
                ),
                subtitle: const Text('Uses your location'),
                value: model.nearMe,
                onChanged: model.setNearMe,
              ),
            ),
            const SizedBox(height: 12),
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
              MessageCard(
                icon: Icons.search_off,
                title: 'No trails found.',
                advice: switch ((model.nearMe, model.canWidenDifficulties)) {
                  (true, true) =>
                    'Try a wider radius or choose more difficulties.',
                  (true, false) => 'Try a wider radius.',
                  (false, true) => 'Try more difficulties.',
                  (false, false) when model.query.trim().isNotEmpty =>
                    'Try a shorter name.',
                  (false, false) => null,
                },
              )
            else ...[
              Text(
                '${model.results.length} '
                '${model.results.length == 1 ? 'trail' : 'trails'}, '
                '${model.resultsAreNearby ? 'nearest first' : 'A to Z'}',
                style: text.bodyMedium,
              ),
              const SizedBox(height: 8),
              for (final result in model.results)
                _ResultRow(
                  result: result,
                  onTap: () => _choose(context, result),
                ),
            ],
          ],
        ),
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
    final theme = Theme.of(context);
    final worst = result.worstCondition;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
          child: Row(
            spacing: 8,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      result.name,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontSize: 17,
                      ),
                    ),
                    Text(result.summary, style: theme.textTheme.bodyMedium),
                    const SizedBox(height: 8),
                    if (worst == null)
                      const _NoConditionsPill()
                    else
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          ConditionPill(worst),
                          if (result.moreConditions > 0)
                            Text(
                              '+${result.moreConditions} more',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: theme.colorScheme.primary),
            ],
          ),
        ),
      ),
    );
  }
}

/// Takes the place of a [ConditionPill] for a trail without any.
class _NoConditionsPill extends StatelessWidget {
  const _NoConditionsPill();

  @override
  Widget build(BuildContext context) {
    final colours = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 14),
      decoration: BoxDecoration(
        color: const Color(0xFFE4E9E2),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colours.outline, width: 1.5),
      ),
      child: Text(
        'No current conditions',
        style: TextStyle(
          color: colours.onSurface,
          fontSize: 14,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Text(message, textAlign: TextAlign.center),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}
