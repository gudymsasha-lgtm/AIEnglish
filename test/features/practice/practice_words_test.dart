import 'package:ai_english/data/local/app_database.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

import '../../test_app.dart';
import 'practice_mistakes_test.dart' show addMistakes;

Future<void> addWord(WidgetTester tester, TestApp app) {
  return tester.runAsync(() => app.db.into(app.db.vocabularyItems).insert(VocabularyItemsCompanion.insert(
        id: 'w1', word: 'deadline', translation: 'термін', example: 'We met the deadline.',
        interviewId: const Value(null), updatedAt: DateTime.utc(2026, 12, 21))));
}

Future<void> openWords(WidgetTester tester, TestApp app) async {
  await app.pump(tester);
  await app.tap(tester, find.text('Повторення'));
  await app.tap(tester, find.text('Слова'));
}

void main() {
  testWidgets('the words section shows a word card', (tester) async {
    final app = TestApp();
    await addWord(tester, app);
    await openWords(tester, app);

    expect(find.text('deadline'), findsOneWidget);
    expect(find.text('термін'), findsNothing);
    await app.tap(tester, find.text('Показати відповідь'));
    expect(find.text('термін'), findsOneWidget);
    expect(find.text('We met the deadline.'), findsOneWidget);
    await app.dispose(tester);
  });

  testWidgets('Знаю on a word marks it learned', (tester) async {
    final app = TestApp();
    await addWord(tester, app);
    await openWords(tester, app);
    await app.tap(tester, find.text('Показати відповідь'));
    await app.tap(tester, find.text('Знаю'));

    final word = await tester.runAsync(() => app.db.select(app.db.vocabularyItems).getSingle());
    expect(word!.learned, isTrue);
    expect(find.text("Нові слова з'являться після підсумку співбесіди"), findsOneWidget);
    await app.dispose(tester);
  });

  testWidgets('no words shows the hint about the summary', (tester) async {
    final app = TestApp();
    await openWords(tester, app);

    expect(find.text("Нові слова з'являться після підсумку співбесіди"), findsOneWidget);
    await app.dispose(tester);
  });

  testWidgets("switching sections keeps each section's place", (tester) async {
    final app = TestApp();
    await addMistakes(tester, app);
    await app.pump(tester);
    await app.tap(tester, find.text('Повторення'));
    await app.tap(tester, find.text('Показати відповідь'));
    await app.tap(tester, find.text('Ще повторю'));
    expect(find.text('He go'), findsOneWidget);

    await app.tap(tester, find.text('Слова'));
    await app.tap(tester, find.text('Помилки'));

    expect(find.text('He go'), findsOneWidget);
    await app.dispose(tester);
  });
}
