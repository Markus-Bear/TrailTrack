import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/trail_search_result.dart';
import '../services/location_service.dart';
import '../services/trail_api.dart';
import '../view_models/search_view_model.dart';
import '../widgets/condition_style.dart';
import '../widgets/icon_circle.dart';
import 'trail_detail_screen.dart';

/// Search trails by name and difficulty, or near the phone's position with "Near me".
class SearchScreen extends StatelessWidget {
  const SearchScreen({
    super.key,
    this.api,
    this.location,
    this.autofocus = true,
    this.picking = false,
    this.shown,
    this.backToTop,
  });

  final TrailApi? api;
  final LocationService? location;

  /// Whether the search box takes focus, opening the keyboard, when shown.
  final bool autofocus;

  /// Whether tapping a trail closes the screen with it, rather than opening
  /// its page.
  final bool picking;

  /// Notifies when the screen is shown again, so it repeats its search.
  final Listenable? shown;

  /// Notifies when the list should scroll back to its top.
  final Listenable? backToTop;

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
      child: _SearchView(
        api: api,
        autofocus: autofocus,
        picking: picking,
        shown: shown,
        backToTop: backToTop,
      ),
    );
  }
}

class _SearchView extends StatefulWidget {
  const _SearchView({
    this.api,
    required this.autofocus,
    required this.picking,
    this.shown,
    this.backToTop,
  });

  final TrailApi? api;
  final bool autofocus;
  final bool picking;
  final Listenable? shown;
  final Listenable? backToTop;

  @override
  State<_SearchView> createState() => _SearchViewState();
}

class _SearchViewState extends State<_SearchView> {
  /// How far down the list the "Back to top" button appears.
  static const _farDown = 400.0;

  final _text = TextEditingController();
  final _scroll = ScrollController();
  bool _scrolledDown = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    widget.shown?.addListener(_searchAgain);
    widget.backToTop?.addListener(_toTop);
  }

  @override
  void didUpdateWidget(_SearchView old) {
    super.didUpdateWidget(old);
    if (old.shown != widget.shown) {
      old.shown?.removeListener(_searchAgain);
      widget.shown?.addListener(_searchAgain);
    }
    if (old.backToTop != widget.backToTop) {
      old.backToTop?.removeListener(_toTop);
      widget.backToTop?.addListener(_toTop);
    }
  }

  @override
  void dispose() {
    widget.shown?.removeListener(_searchAgain);
    widget.backToTop?.removeListener(_toTop);
    _scroll.dispose();
    _text.dispose();
    super.dispose();
  }

  void _onScroll() {
    final down = _scroll.offset > _farDown;
    if (down != _scrolledDown) setState(() => _scrolledDown = down);
  }

  /// Repeats the search with the same text, filters and position.
  void _searchAgain() => context.read<SearchViewModel>().search();

  void _toTop() {
    if (!_scroll.hasClients) return;
    _scroll.animateTo(
      0,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  /// Empties the search box and searches at once, without the typing delay.
  void _clear() {
    _text.clear();
    context.read<SearchViewModel>()
      ..setQuery('')
      ..search();
  }

  Future<void> _choose(BuildContext context, TrailSearchResult result) async {
    if (widget.picking) {
      Navigator.of(context).pop(result);
      return;
    }
    final model = context.read<SearchViewModel>();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TrailDetailScreen(
          trailId: result.id,
          trailName: result.name,
          api: widget.api,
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
    // Near me adds a row of radius filters above the search results.
    final gap = SizedBox(height: model.nearMe ? 8 : 12);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.picking ? 'Choose a trail' : 'Search trails'),
      ),
      floatingActionButton: _scrolledDown
          ? FloatingActionButton.small(
              heroTag: null,
              tooltip: 'Back to top',
              onPressed: _toTop,
              child: const Icon(Icons.arrow_upward),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: model.refresh,
        child: ListView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            // Keeps the end of the list above the phone's navigation buttons
            // and the "Back to top" button.
            72 + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            ValueListenableBuilder(
              valueListenable: _text,
              builder: (_, value, _) => TextField(
                controller: _text,
                autofocus: widget.autofocus,
                textInputAction: TextInputAction.search,
                onChanged: model.setQuery,
                onSubmitted: (_) => model.search(),
                decoration: InputDecoration(
                  hintText: 'Search by name',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: value.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.close),
                          onPressed: _clear,
                        ),
                ),
              ),
            ),
            gap,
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
            gap,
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
            gap,
            if (model.locationMessage != null)
              Text(
                model.locationMessage!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (model.locationSettingsNeeded)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: model.openLocationSettings,
                  child: const Text('Open settings'),
                ),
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
            gap,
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
              Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  leading: model.nearMe
                      ? null
                      : const IconCircle(Icons.search_off),
                  title: Text('No trails found.', style: text.titleMedium),
                  subtitle: switch ((
                    model.nearMe,
                    model.canWidenDifficulties,
                  )) {
                    (true, true) => const Text(
                      'Try a wider radius or choose more difficulties.',
                    ),
                    (true, false) => const Text('Try a wider radius.'),
                    (false, true) => const Text('Try more difficulties.'),
                    (false, false) when model.query.trim().isNotEmpty =>
                      const Text('Try a shorter name.'),
                    (false, false) => null,
                  },
                ),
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
                    ClosureStatus(result.worstCondition, closed: result.closed),
                    WorstCondition(
                      result.worstCondition,
                      more: result.moreConditions,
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
