import 'package:drift/drift.dart';

import '../../features/interview/positions_repository.dart';
import '../local/app_database.dart';

/// Keeps the position names on the phone, so the history can show them
/// without internet.
class PositionTitlesRepository {
  PositionTitlesRepository(this._db);

  final AppDatabase _db;

  /// Adds or updates [positions]; positions not in the list are kept.
  Future<void> saveAll(List<Position> positions) {
    return _db.batch((batch) {
      for (final p in positions) {
        batch.insert(
          _db.positionTitles,
          PositionTitlesCompanion.insert(id: p.id, titleUk: p.titleUk, titleEn: p.titleEn),
          mode: InsertMode.insertOrReplace,
        );
      }
    });
  }

  /// Position id → Ukrainian title.
  Stream<Map<String, String>> watchUkTitles() {
    return _db.select(_db.positionTitles).watch().map(
          (rows) => {for (final row in rows) row.id: row.titleUk},
        );
  }
}
