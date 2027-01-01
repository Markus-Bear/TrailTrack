import 'package:trailtrack/services/trail_store.dart';

/// Keeps the saved trails in memory, failing every call while [broken].
class InMemoryTrailStore implements TrailStore {
  StoredTrails? saved;
  bool broken = false;

  @override
  Future<StoredTrails?> load() async {
    if (broken) throw Exception('Read failed');
    return saved;
  }

  @override
  Future<void> save(StoredTrails trails) async {
    if (broken) throw Exception('The phone is full');
    saved = trails;
  }
}
