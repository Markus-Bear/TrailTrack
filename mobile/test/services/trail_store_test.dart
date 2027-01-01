import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:trailtrack/services/trail_store.dart';

void main() {
  late Directory folder;

  setUp(() async => folder = await Directory.systemTemp.createTemp('trails'));
  tearDown(() => folder.delete(recursive: true));

  /// Opens the database file as a new launch of the app would.
  SqliteTrailStore open() => SqliteTrailStore(
    factory: databaseFactoryFfiNoIsolate,
    path: '${folder.path}/trails.db',
  );

  test('there are no trails before any are saved', () async {
    expect(await open().load(), isNull);
  });

  test('the last saved trails come back in order after a restart', () async {
    final savedAt = DateTime(2026, 12, 22, 10, 30);
    final features = [
      for (var id = 30; id > 0; id--) {'id': id, 'name': "St. Brigid's $id"},
    ];
    await open().save((
      features: [
        {'id': 99},
      ],
      savedAt: DateTime(2026, 12, 1),
    ));
    await open().save((features: features, savedAt: savedAt));

    final read = await open().load();

    expect(read!.features, features);
    expect(read.savedAt, savedAt);
  });
}
