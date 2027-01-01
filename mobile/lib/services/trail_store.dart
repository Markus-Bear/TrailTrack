import 'dart:convert';

import 'package:sqflite/sqflite.dart';

/// The trails as last downloaded: the backend's GeoJSON features and when
/// they were saved.
typedef StoredTrails = ({List<Object?> features, DateTime savedAt});

/// Keeps the last downloaded trails, for opening the app without a signal.
abstract interface class TrailStore {
  /// @return the saved trails, or null if none have been saved
  Future<StoredTrails?> load();

  /// Replaces the saved trails.
  Future<void> save(StoredTrails trails);
}

/// Keeps the trails in an SQLite database in the app's private storage, one
/// row each, as Android cannot read a row over 2 MB.
class SqliteTrailStore implements TrailStore {
  /// @param factory opens the database, the phone's own by default
  /// @param path the database file, in the app's database folder by default
  SqliteTrailStore({this._factory, this._path = 'trails.db'});

  static const _table = 'saved_trails';

  final DatabaseFactory? _factory;
  final String _path;
  Database? _database;

  Future<Database> _open() async =>
      _database ??= await (_factory ?? databaseFactory).openDatabase(
        _path,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, _) => db.execute('''
            CREATE TABLE $_table (
              position INTEGER PRIMARY KEY,
              feature TEXT NOT NULL,
              saved_at INTEGER NOT NULL
            )'''),
        ),
      );

  @override
  Future<StoredTrails?> load() async {
    final rows = await (await _open()).query(_table, orderBy: 'position');
    if (rows.isEmpty) return null;
    return (
      features: [for (final row in rows) jsonDecode(row['feature'] as String)],
      savedAt: DateTime.fromMillisecondsSinceEpoch(
        rows.first['saved_at'] as int,
      ),
    );
  }

  @override
  Future<void> save(StoredTrails trails) async {
    await (await _open()).transaction((db) async {
      await db.delete(_table);
      final batch = db.batch();
      for (final (position, feature) in trails.features.indexed) {
        batch.insert(_table, {
          'position': position,
          'feature': jsonEncode(feature),
          'saved_at': trails.savedAt.millisecondsSinceEpoch,
        });
      }
      await batch.commit(noResult: true);
    });
  }
}
