import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'screens/home_screen.dart';
import 'services/auth_api.dart';
import 'services/report_api.dart';
import 'services/report_queue.dart';
import 'services/session_store.dart';
import 'services/trail_api.dart';
import 'services/trail_store.dart';
import 'theme/app_theme.dart';
import 'view_models/auth_view_model.dart';
import 'view_models/waiting_reports.dart';
import 'widgets/ireland_limits.dart';
import 'widgets/keyboard_dismissal.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final auth = AuthViewModel(api: AuthApi(), store: SecureSessionStore());
  // Restored before the first frame, so a logged-in user never briefly
  // sees the guest "Log in" button.
  await auth.restore();
  final waiting = WaitingReports(
    queue: SqliteReportQueue(),
    api: ReportApi(),
    auth: auth,
  );
  await waiting.load();
  await IrelandCover.load();
  runApp(
    TrailTrackApp(
      auth: auth,
      waiting: waiting,
      trailApi: TrailApi(store: SqliteTrailStore()),
    ),
  );
}

/// Root of the TrailTrack app: its title, colour theme and home screen, with
/// the login state and the reports waiting to be sent available to every
/// screen.
class TrailTrackApp extends StatelessWidget {
  const TrailTrackApp({
    super.key,
    required this.auth,
    required this.waiting,
    this.trailApi,
  });

  final AuthViewModel auth;
  final WaitingReports waiting;
  final TrailApi? trailApi;

  /// Dates such as "Thu 17 Dec", with weeks starting on Monday.
  static const locale = Locale('en', 'GB');

  /// Material's texts and formats in [locale].
  static const localizationsDelegates = GlobalMaterialLocalizations.delegates;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: auth),
        ChangeNotifierProvider.value(value: waiting),
      ],
      child: MaterialApp(
        title: 'TrailTrack',
        // Hides the ribbon Flutter shows on debug builds.
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        locale: locale,
        supportedLocales: const [locale],
        localizationsDelegates: localizationsDelegates,
        builder: (_, child) => KeyboardDismissal(child: child!),
        home: HomeScreen(api: trailApi),
      ),
    );
  }
}
