import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'tables.dart';

part 'app_database.g.dart';

/// Local SQLite database: the app's source of truth, synced to Supabase.
@DriftDatabase(
    tables: [Interviews, InterviewTurns, Mistakes, VocabularyItems, SyncState, PositionTitles])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  /// The database file on the device.
  factory AppDatabase.onDevice() =>
      AppDatabase(driftDatabase(name: 'ai_english'));

  @override
  int get schemaVersion => 4;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onUpgrade: (m, from, to) async {
          if (from < 2) await m.createTable(syncState);
          if (from < 3) await m.createTable(positionTitles);
          if (from < 4) await m.addColumn(interviews, interviews.feedback);
        },
      );

  Future<String?> readSyncValue(String key) async {
    final row = await (select(syncState)..where((s) => s.key.equals(key)))
        .getSingleOrNull();
    return row?.value;
  }

  Future<void> writeSyncValue(String key, String value) {
    return into(syncState)
        .insertOnConflictUpdate(SyncStateCompanion.insert(key: key, value: value));
  }

  /// Removes everything the signed-in user had on this phone, so another
  /// account never sees or uploads it.
  Future<void> clearUserData() {
    return transaction(() async {
      for (final TableInfo<Table, Object?> table in [
        mistakes,
        vocabularyItems,
        interviewTurns,
        interviews,
        syncState,
      ]) {
        await delete(table).go();
      }
    });
  }
}
