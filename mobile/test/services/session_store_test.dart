import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trailtrack/services/session_store.dart';

import '../helpers/fake_auth.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('a new store restores the saved account and expiry', () async {
    final session = testSession();
    await SecureSessionStore().save(session);
    final restored = await SecureSessionStore().load();
    expect(restored?.toJson(), session.toJson());
  });

  test('a cleared login stays cleared when the store reopens', () async {
    await SecureSessionStore().save(testSession());
    await SecureSessionStore().clear();
    expect(await SecureSessionStore().load(), isNull);
  });

  test(
    'an unreadable session is removed without touching other data',
    () async {
      const storage = FlutterSecureStorage();
      await storage.write(key: 'auth_session', value: '{"user":{}}');
      await storage.write(key: 'other', value: 'keep');
      expect(await SecureSessionStore().load(), isNull);
      expect(await storage.read(key: 'auth_session'), isNull);
      expect(await storage.read(key: 'other'), 'keep');
    },
  );
}
