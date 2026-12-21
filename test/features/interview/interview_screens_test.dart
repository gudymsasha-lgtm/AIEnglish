import 'package:ai_english/features/interview/interview_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../test_app.dart';

Future<void> startInterview(WidgetTester tester, TestApp app) async {
  await app.pickPosition(tester, 'Flutter-розробник');
  await app.tap(tester, find.text('Почати'));
}

/// Holds the mic while the recognizer "hears" [answer], then lets go.
Future<void> say(WidgetTester tester, TestApp app, String answer) async {
  app.recognizer.nextAnswer = answer;
  final gesture = await tester.startGesture(tester.getCenter(find.byKey(const Key('mic'))));
  await app.settle(tester);
  await gesture.up();
  await app.settle(tester);
}

void main() {
  testWidgets('home shows positions, levels and today\'s limit', (tester) async {
    final app = TestApp()..remainingToday = 2;
    await app.pump(tester);

    // Positions stay in a closed list until it is opened.
    expect(find.text('Офіціант'), findsNothing);
    await app.tap(tester, find.byKey(const Key('position')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Flutter-розробник'), findsWidgets);
    expect(find.text('Офіціант'), findsWidgets);
    await app.tap(tester, find.text('Офіціант').last);
    await tester.pump(const Duration(milliseconds: 300));
    for (final level in ['A1', 'A2', 'B1', 'B2', 'C1']) {
      expect(find.text(level), findsOneWidget);
    }
    expect(find.text('Сьогодні лишилось: 2 з 3'), findsOneWidget);
    await app.dispose(tester);
  });

  testWidgets('Start needs a position and a remaining interview', (tester) async {
    final app = TestApp()..remainingToday = 0;
    await app.pump(tester);

    FilledButton startButton() =>
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Почати'));
    expect(startButton().onPressed, isNull);
    await app.pickPosition(tester, 'Flutter-розробник');
    expect(startButton().onPressed, isNull, reason: '0 of 3 left');
    await app.dispose(tester);
  });

  testWidgets('no internet: a clear message and a retry button', (tester) async {
    final app = TestApp()..serverListsFail = true;
    await app.pump(tester);

    expect(find.text('Потрібен інтернет, щоб почати співбесіду'), findsOneWidget);
    app.serverListsFail = false;
    await app.tap(tester, find.text('Спробувати ще'));
    expect(find.byKey(const Key('position')), findsOneWidget);
    expect(find.text('Потрібен інтернет, щоб почати співбесіду'), findsNothing);
    await app.dispose(tester);
  });

  testWidgets('interview: first question, answer, mistake mark and correction', (tester) async {
    final app = TestApp();
    app.api.mistakesFor['I am work as developer'] = const [
      MistakeDraft(original: 'I am work', corrected: 'I work', explanation: 'Зайве am.'),
    ];
    await app.pump(tester);
    await startInterview(tester, app);

    expect(find.text('Q1?'), findsOneWidget);
    expect(find.text('Тримай і говори'), findsOneWidget);
    expect(app.speaker.spoken, ['Q1?']);

    await say(tester, app, 'I am work as developer');

    expect(find.text('I am work as developer'), findsOneWidget);
    expect(find.text('Q2?'), findsOneWidget);
    await app.tap(tester, find.byTooltip('Є помилка: натисни, щоб побачити, як краще'));
    expect(find.text('Як краще'), findsOneWidget);
    expect(find.text('I work'), findsOneWidget);
    expect(find.text('Зайве am.'), findsOneWidget);
    await app.dispose(tester);
  });

  testWidgets('a network error shows Retry, which continues', (tester) async {
    final app = TestApp();
    await app.pump(tester);
    await startInterview(tester, app);

    app.api.failNext = InterviewApiError.network;
    await say(tester, app, 'My answer.');
    expect(find.text("Немає з'єднання з інтернетом. Спробуй ще раз"), findsOneWidget);

    await app.tap(tester, find.text('Спробувати ще'));
    expect(find.text('Q2?'), findsOneWidget);
    await app.dispose(tester);
  });

  testWidgets('daily limit on start says so', (tester) async {
    final app = TestApp();
    app.api.failNext = InterviewApiError.dailyLimit;
    await app.pump(tester);
    await startInterview(tester, app);

    expect(find.text('На сьогодні все: 3 з 3. Повертайся завтра'), findsOneWidget);
    expect(find.text('Спробувати ще'), findsNothing);
    await app.dispose(tester);
  });

  testWidgets('after the interview "Подивитися підсумок" opens the summary', (tester) async {
    final app = TestApp();
    app.api.questionsPerInterview = 2;
    await app.pump(tester);
    await startInterview(tester, app);
    await say(tester, app, 'One.');
    await say(tester, app, 'Two.');

    expect(find.text('Співбесіду завершено'), findsOneWidget);
    await app.tap(tester, find.text('Подивитися підсумок'));
    await app.settle(tester);
    expect(find.text('Оцінка: 7 з 10'), findsOneWidget);
    expect(find.text('One.'), findsOneWidget);
    await app.dispose(tester);
  });

  testWidgets('an unfinished interview can be continued from home', (tester) async {
    final app = TestApp();
    await app.pump(tester);
    await startInterview(tester, app);
    await say(tester, app, 'First answer.');
    await app.tap(tester, find.byType(BackButton));

    expect(find.text('Незавершена співбесіда'), findsOneWidget);
    app.speaker.spoken.clear();
    await app.tap(tester, find.text('Продовжити'));

    expect(find.text('First answer.'), findsOneWidget);
    expect(app.speaker.spoken, ['Q2?']);
    expect(app.api.startCalls, hasLength(1));
    await app.dispose(tester);
  });

  testWidgets('an empty answer shows a hint', (tester) async {
    final app = TestApp();
    await app.pump(tester);
    await startInterview(tester, app);
    await say(tester, app, '');
    expect(find.text('Я нічого не почув. Тримай кнопку й говори'), findsOneWidget);
    await app.dispose(tester);
  });
}
