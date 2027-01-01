import 'package:latlong2/latlong.dart';
import 'package:sqflite/sqflite.dart';

import '../models/condition_report.dart';
import '../models/waiting_report.dart';

/// Keeps reports that are waiting to be sent, also while the app is closed.
abstract interface class ReportQueue {
  /// @return every waiting report, oldest first
  Future<List<WaitingReport>> load();

  /// Saves a report, replacing the one with the same reference.
  Future<void> save(WaitingReport report);

  /// Forgets the report with the given reference, if there is one.
  Future<void> remove(String clientRef);
}

/// Keeps waiting reports in an SQLite database in the app's private storage.
class SqliteReportQueue implements ReportQueue {
  /// @param factory opens the database, the phone's own by default
  /// @param path the database file, in the app's database folder by default
  SqliteReportQueue({this._factory, this._path = 'reports.db'});

  static const _table = 'waiting_reports';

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
              client_ref TEXT PRIMARY KEY,
              user_id INTEGER NOT NULL,
              trail_id INTEGER NOT NULL,
              trail_name TEXT NOT NULL,
              condition_type TEXT NOT NULL,
              severity TEXT,
              note TEXT NOT NULL,
              made_at INTEGER NOT NULL,
              latitude REAL,
              longitude REAL,
              refusal TEXT
            )'''),
        ),
      );

  @override
  Future<List<WaitingReport>> load() async {
    final rows = await (await _open()).query(_table, orderBy: 'made_at');
    return rows.map(_fromRow).toList();
  }

  @override
  Future<void> save(WaitingReport report) async =>
      (await _open()).insert(_table, {
        'client_ref': report.clientRef,
        'user_id': report.userId,
        'trail_id': report.trailId,
        'trail_name': report.trailName,
        'condition_type': report.conditionType.apiName,
        'severity': report.severity?.apiName,
        'note': report.note,
        'made_at': report.madeAt.millisecondsSinceEpoch,
        'latitude': report.location?.latitude,
        'longitude': report.location?.longitude,
        'refusal': report.refusal,
      }, conflictAlgorithm: ConflictAlgorithm.replace);

  @override
  Future<void> remove(String clientRef) async => (await _open()).delete(
    _table,
    where: 'client_ref = ?',
    whereArgs: [clientRef],
  );

  static WaitingReport _fromRow(Map<String, Object?> row) {
    final latitude = row['latitude'] as double?;
    final longitude = row['longitude'] as double?;
    return WaitingReport(
      clientRef: row['client_ref'] as String,
      userId: row['user_id'] as int,
      trailId: row['trail_id'] as int,
      trailName: row['trail_name'] as String,
      conditionType: ConditionType.parse(row['condition_type'] as String),
      severity: Severity.parse(row['severity'] as String?),
      note: row['note'] as String,
      madeAt: DateTime.fromMillisecondsSinceEpoch(row['made_at'] as int),
      location: latitude == null || longitude == null
          ? null
          : LatLng(latitude, longitude),
      refusal: row['refusal'] as String?,
    );
  }
}
