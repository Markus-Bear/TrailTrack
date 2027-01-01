import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:trailtrack/models/condition_report.dart';
import 'package:trailtrack/models/waiting_report.dart';
import 'package:trailtrack/services/report_queue.dart';

import '../helpers/fake_waiting_reports.dart';

void main() {
  late Directory folder;

  setUp(() async => folder = await Directory.systemTemp.createTemp('reports'));

  /// Opens the database file as a new launch of the app would.
  SqliteReportQueue open() => SqliteReportQueue(
    factory: databaseFactoryFfiNoIsolate,
    path: '${folder.path}/reports.db',
  );

  /// Closes the database file, which Windows needs before it can be deleted.
  Future<void> close() async {
    // Opening the same path again gives the connection that is already open.
    final database = await databaseFactoryFfiNoIsolate.openDatabase(
      '${folder.path}/reports.db',
    );
    await database.close();
  }

  tearDown(() async {
    await close();
    await folder.delete(recursive: true);
  });

  test('a saved report is the same after the app restarts', () async {
    final report = WaitingReport(
      clientRef: 'ref-1',
      userId: 5,
      trailId: 9,
      trailName: 'Glenbarrow',
      conditionType: ConditionType.flooding,
      severity: Severity.moderate,
      note: "It's knee deep",
      madeAt: DateTime(2026, 12, 22, 10, 30),
      location: const LatLng(53.1226, -7.4501),
    );
    await open().save(report);
    await close();

    final read = (await open().load()).single;

    expect(read.clientRef, 'ref-1');
    expect(read.userId, 5);
    expect(read.trailId, 9);
    expect(read.trailName, 'Glenbarrow');
    expect(read.conditionType, ConditionType.flooding);
    expect(read.severity, Severity.moderate);
    expect(read.note, "It's knee deep");
    expect(read.madeAt, report.madeAt);
    expect(read.location, report.location);
    expect(read.refusal, isNull);
  });

  test('reports come back oldest first, and removed ones do not', () async {
    final queue = open();
    await queue.save(waitingReport('new', hoursAgo: 1));
    await queue.save(waitingReport('old', hoursAgo: 5));
    await queue.save(waitingReport('gone', hoursAgo: 3));
    await queue.remove('gone');

    expect((await queue.load()).map((r) => r.clientRef), ['old', 'new']);
  });

  test('a refusal replaces the report it is about', () async {
    final queue = open();
    final report = waitingReport('ref-1');
    await queue.save(report);
    await queue.save(report.refused('This trail is no longer available.'));

    final read = (await queue.load()).single;
    expect(read.refusal, 'This trail is no longer available.');
    expect(read.location, isNull);
  });
}
