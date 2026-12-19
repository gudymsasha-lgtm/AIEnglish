import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'tables.dart';

part 'app_database.g.dart';

/// Local SQLite database: the app's source of truth, synced to Supabase later.
@DriftDatabase(tables: [Interviews, InterviewTurns, Mistakes, VocabularyItems])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  /// The database file on the device.
  factory AppDatabase.onDevice() =>
      AppDatabase(driftDatabase(name: 'ai_english'));

  @override
  int get schemaVersion => 1;
}
