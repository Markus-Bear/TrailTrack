import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/location_service.dart';
import '../services/trail_api.dart';
import '../services/walk_api.dart';
import '../view_models/waiting_reports.dart';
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

  late final WaitingReports _waiting = context.read<WaitingReports>();
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _waiting.onSent = _showSent;
    _lifecycle = AppLifecycleListener(
      onResume: _waiting.resume,
      onPause: _waiting.pause,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _waiting.resume());
  }

  /// Says what became of the reports that were waiting, and shows the new
  /// conditions on the map.
  void _showSent(int sent, int refused) {
    if (!mounted) return;
    if (sent > 0) _mapShown.value++;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          [
            if (sent == 1) 'Your waiting report was sent.',
            if (sent > 1) 'Your $sent waiting reports were sent.',
            if (refused > 0)
              '${refused == 1 ? 'A report was' : '$refused reports were'} not '
                  'accepted. See Profile for why.',
          ].join(' '),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _waiting
      ..onSent = null
      ..pause();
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

  /// The Profile tab's icon, with how many reports have not been sent.
  static Widget _profileIcon(IconData icon, int notSent) => Badge.count(
    count: notSent,
    isLabelVisible: notSent > 0,
    child: Icon(
      icon,
      semanticLabel: switch (notSent) {
        0 => null,
        1 => '1 report not sent',
        _ => '$notSent reports not sent',
      },
    ),
  );

  @override
  Widget build(BuildContext context) {
    final notSent = context.select<WaitingReports, int>((w) => w.mine.length);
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
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.map_outlined),
            selectedIcon: Icon(Icons.map),
            label: 'Map',
          ),
          const NavigationDestination(
            icon: Icon(Icons.search),
            label: 'Search',
          ),
          const NavigationDestination(
            icon: Icon(Icons.groups_outlined),
            selectedIcon: Icon(Icons.groups),
            label: 'Walks',
          ),
          NavigationDestination(
            icon: _profileIcon(Icons.person_outline, notSent),
            selectedIcon: _profileIcon(Icons.person, notSent),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}
