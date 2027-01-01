import 'package:flutter/material.dart';

import '../services/location_service.dart';
import '../services/trail_api.dart';
import '../services/walk_api.dart';
import 'map_screen.dart';
import 'profile_screen.dart';
import 'search_screen.dart';
import 'walks_screen.dart';

/// The app's main screen: the Map, Search, Walks and Profile tabs with a bottom
/// navigation bar. Every tab stays alive while another is shown, so switching
/// back finds it as it was.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.api, this.walkApi, this.location});

  final TrailApi? api;
  final WalkApi? walkApi;
  final LocationService? location;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _mapTab = 0;
  static const _searchTab = 1;
  static const _walksTab = 2;

  late final TrailApi _api = widget.api ?? TrailApi();
  int _tab = _mapTab;

  /// The Walks tab is made the first time it is opened, so walks are not
  /// downloaded when the app starts.
  bool _walksOpened = false;

  /// Counts the times the map's tab is opened again, so the map fetches the
  /// current conditions each time.
  final _mapShown = ValueNotifier(0);

  /// Counts the times the Search tab is opened again, so its results show the
  /// current conditions each time.
  final _searchShown = ValueNotifier(0);

  /// Counts the taps on the Search tab while it is already open.
  final _searchTappedAgain = ValueNotifier(0);

  @override
  void dispose() {
    _mapShown.dispose();
    _searchShown.dispose();
    _searchTappedAgain.dispose();
    super.dispose();
  }

  void _show(int tab) {
    if (tab == _mapTab && _tab != _mapTab) {
      _mapShown.value++;
    }
    if (tab == _searchTab) {
      (_tab == _searchTab ? _searchTappedAgain : _searchShown).value++;
    }
    setState(() {
      _tab = tab;
      _walksOpened = _walksOpened || tab == _walksTab;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: [
          MapScreen(
            api: _api,
            location: widget.location,
            onSearch: () => _show(_searchTab),
            shown: _mapShown,
            active: _tab == _mapTab,
          ),
          SearchScreen(
            api: _api,
            location: widget.location,
            autofocus: false,
            shown: _searchShown,
            backToTop: _searchTappedAgain,
          ),
          if (_walksOpened)
            WalksScreen(
              api: widget.walkApi,
              trailApi: _api,
              location: widget.location,
            )
          else
            const SizedBox.shrink(),
          ProfileScreen(onLoggedOut: () => _show(_mapTab)),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: _show,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.map_outlined),
            selectedIcon: Icon(Icons.map),
            label: 'Map',
          ),
          NavigationDestination(icon: Icon(Icons.search), label: 'Search'),
          NavigationDestination(
            icon: Icon(Icons.groups_outlined),
            selectedIcon: Icon(Icons.groups),
            label: 'Walks',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}
