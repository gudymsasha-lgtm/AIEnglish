import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_database.dart';

/// The single local database. Tests override it with an in-memory one.
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase.onDevice();
  ref.onDispose(db.close);
  return db;
});
