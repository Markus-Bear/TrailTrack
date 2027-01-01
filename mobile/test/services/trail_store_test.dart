import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:trailtrack/services/trail_store.dart';

void main() {
  late Directory folder;

  setUp(() async => folder = await Directory.systemTemp.createTemp('trails'));

  /// Opens the database file as a new launch of the app would.
  SqliteTrailStore open() => SqliteTrailStore(
    factory: databaseFactoryFfiNoIsolate,
    path: '${folder.path}/trails.db',
  );

  /// Closes the database file, which Windows needs before it can be deleted.
  Future<void> close() async {
    // Opening the same path again gives the connection that is already open.
    final database = await databaseFactoryFfiNoIsolate.openDatabase(
      '${folder.path}/trails.db',
    );
    await database.close();
  }

  tearDown(() async {
    await close();
    await folder.delete(recursive: true);
  });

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
    await close();

    final read = await open().load();

    expect(read!.features, features);
    expect(read.savedAt, savedAt);
  });
}
