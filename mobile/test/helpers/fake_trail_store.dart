import 'package:trailtrack/services/trail_store.dart';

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
