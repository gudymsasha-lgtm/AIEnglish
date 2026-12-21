import 'package:ai_english/data/local/app_database.dart';
import 'package:ai_english/data/repositories/position_titles_repository.dart';
import 'package:ai_english/features/interview/positions_repository.dart';
import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late PositionTitlesRepository titles;

  setUp(() {
    db = AppDatabase(DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true));
    titles = PositionTitlesRepository(db);
  });
  tearDown(() => db.close());

  const flutterDev = Position(id: 'flutter_dev', titleUk: 'Flutter-розробник', titleEn: 'Flutter developer');
  const qa = Position(id: 'qa', titleUk: 'Тестувальник (QA)', titleEn: 'QA engineer');

  test('saveAll then watchUkTitles gives id → Ukrainian title', () async {
    await titles.saveAll([flutterDev]);
    expect(await titles.watchUkTitles().first, {'flutter_dev': 'Flutter-розробник'});
  });

  test('saving again updates a title and keeps positions not in the new list', () async {
    await titles.saveAll([flutterDev, qa]);
    await titles.saveAll([const Position(id: 'flutter_dev', titleUk: 'Flutter dev', titleEn: 'Flutter developer')]);
    expect(await titles.watchUkTitles().first, {'flutter_dev': 'Flutter dev', 'qa': 'Тестувальник (QA)'});
  });
}
