import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';
import 'package:trailtrack/models/app_user.dart';
import 'package:trailtrack/models/auth_session.dart';
import 'package:trailtrack/services/auth_api.dart';
import 'package:trailtrack/services/session_store.dart';
import 'package:trailtrack/view_models/auth_view_model.dart';
import 'package:trailtrack/view_models/waiting_reports.dart';

import 'fake_waiting_reports.dart';

/// A session for the test hiker, valid for a week from [issuedAt].
AuthSession testSession({DateTime? issuedAt}) => AuthSession(
  accessToken: 'signed-token',
  expiresAt: (issuedAt ?? DateTime.now()).add(const Duration(days: 7)),
  user: const AppUser(
    id: 5,
    displayName: 'Markus',
    email: 'hiker@example.com',
    role: 'HIKER',
  ),
);

/// Keeps the session in memory instead of the phone's secure storage.
class InMemorySessionStore implements SessionStore {
  InMemorySessionStore([this.saved]);

  AuthSession? saved;

  @override
  Future<AuthSession?> load() async => saved;

  @override
  Future<void> save(AuthSession session) async => saved = session;

  @override
  Future<void> clear() async => saved = null;
}

class FailingSessionStore extends InMemorySessionStore {
  FailingSessionStore([super.saved]);

  bool failRead = false;
  bool failWrite = false;
  bool failClear = false;

  @override
  Future<AuthSession?> load() async {
    if (failRead) throw Exception('Read failed');
    return super.load();
  }

  @override
  Future<void> save(AuthSession session) async {
    await super.save(session);
    if (failWrite) throw Exception('Write failed');
  }

  @override
  Future<void> clear() async {
    if (failClear) throw Exception('Delete failed');
    await super.clear();
  }
}

/// Answers login and registration with [result], or throws [error].
class FakeAuthApi extends AuthApi {
  FakeAuthApi({this.error});

  AuthApiException? error;
  final calls = <String>[];

  Future<AuthSession> _answer(String call) async {
    calls.add(call);
    if (error != null) throw error!;
    return testSession();
  }

  @override
  Future<AuthSession> login({
    required String email,
    required String password,
  }) => _answer('login $email');

  @override
  Future<AuthSession> register({
    required String displayName,
    required String email,
    required String password,
  }) => _answer('register $displayName $email');
}

/// Provides [auth], or a guest session, and [waiting], or no waiting reports,
/// to [child].
Widget withAuth(Widget child, {AuthViewModel? auth, WaitingReports? waiting}) {
  final login =
      auth ?? AuthViewModel(api: FakeAuthApi(), store: InMemorySessionStore());
  return MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: login),
      if (waiting != null)
        ChangeNotifierProvider.value(value: waiting)
      else
        ChangeNotifierProvider(create: (_) => waitingReports(login)),
    ],
    child: child,
  );
}
