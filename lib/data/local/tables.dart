import 'package:drift/drift.dart';

/// Columns every synced table has: a UUID made on the device, the time of
/// the last change (UTC) and whether the change still has to reach Supabase.
mixin SyncColumns on Table {
  TextColumn get id => text()();
  DateTimeColumn get updatedAt => dateTime()();
  BoolColumn get isDirty => boolean().withDefault(const Constant(true))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// One interview. [status] is `inProgress`, `finished` or `abandoned`
/// (a new interview was started before this one was finished);
/// [level] is `A1`, `A2`, `B1`, `B2` or `C1`.
class Interviews extends Table with SyncColumns {
  TextColumn get positionId => text()();
  TextColumn get level => text()();
  TextColumn get status => text()();
  DateTimeColumn get startedAt => dateTime()();
  DateTimeColumn get finishedAt => dateTime().nullable()();
  IntColumn get score => integer().nullable()();

  /// Short feedback in Ukrainian from the interview summary.
  TextColumn get feedback => text().nullable()();
}

/// One question of the interviewer and the user's answer to it.
class InterviewTurns extends Table with SyncColumns {
  TextColumn get interviewId => text().references(Interviews, #id)();
  IntColumn get orderIndex => integer()();
  TextColumn get question => text()();
  TextColumn get answer => text().nullable()();
}

/// A phrase with a mistake, its better version and why.
class Mistakes extends Table with SyncColumns {
  TextColumn get interviewId => text()();
  TextColumn get turnId => text()();
  TextColumn get original => text()();
  TextColumn get corrected => text()();
  TextColumn get explanation => text()();
  BoolColumn get learned => boolean().withDefault(const Constant(false))();
}

/// Small key/value store for sync: `owner_user_id` (whose data is on this
/// phone) and `cursor:<server table>` (latest server `synced_at` pulled, ISO UTC).
class SyncState extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

/// A new word to learn.
class VocabularyItems extends Table with SyncColumns {
  TextColumn get interviewId => text().nullable()();
  TextColumn get word => text()();
  TextColumn get translation => text()();
  TextColumn get example => text()();
  BoolColumn get learned => boolean().withDefault(const Constant(false))();
}

/// Local copy of the server's position names, so history shows them offline.
/// Not synced: it is refreshed whenever the start screen loads positions.
class PositionTitles extends Table {
  TextColumn get id => text()();
  TextColumn get titleUk => text()();
  TextColumn get titleEn => text()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}
