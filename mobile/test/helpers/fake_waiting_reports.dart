import 'package:trailtrack/models/condition_report.dart';
import 'package:trailtrack/models/waiting_report.dart';
import 'package:trailtrack/services/report_api.dart';
import 'package:trailtrack/services/report_queue.dart';
import 'package:trailtrack/view_models/auth_view_model.dart';
import 'package:trailtrack/view_models/waiting_reports.dart';

import 'fake_report_api.dart';

class InMemoryReportQueue implements ReportQueue {
  InMemoryReportQueue([List<WaitingReport> reports = const []])
    : saved = {for (final r in reports) r.clientRef: r};

  final Map<String, WaitingReport> saved;
  bool broken = false;

  void _check() {
    if (broken) throw Exception('The phone is full');
  }

  @override
  Future<List<WaitingReport>> load() async {
    _check();
    return saved.values.toList()..sort((a, b) => a.madeAt.compareTo(b.madeAt));
  }

  @override
  Future<void> save(WaitingReport report) async {
    _check();
    saved[report.clientRef] = report;
  }

  @override
  Future<void> remove(String clientRef) async {
    _check();
    saved.remove(clientRef);
  }
}

WaitingReports waitingReports(
  AuthViewModel auth, {
  ReportQueue? queue,
  ReportApi? api,
}) => WaitingReports(
  queue: queue ?? InMemoryReportQueue(),
  api: api ?? FakeReportApi(),
  auth: auth,
);

WaitingReport waitingReport(
  String clientRef, {
  int userId = 5,
  int hoursAgo = 2,
  String? refusal,
}) => WaitingReport(
  clientRef: clientRef,
  userId: userId,
  trailId: 9,
  trailName: 'Glenbarrow - Waterfall Loop',
  conditionType: ConditionType.fallenTree,
  severity: Severity.high,
  note: '',
  madeAt: DateTime.now().subtract(Duration(hours: hoursAgo)),
  refusal: refusal,
);
