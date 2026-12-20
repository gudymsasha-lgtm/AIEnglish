import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ai_english/features/interview/interview_api.dart';
import 'package:ai_english/features/interview/supabase_interview_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const id = '5e7c0000-0000-4000-8000-000000000001';

/// A real FunctionsClient whose HTTP answers come from [reply].
({SupabaseInterviewApi api, List<http.Request> sent}) apiWith(
  Future<http.Response> Function(http.Request) reply,
) {
  final sent = <http.Request>[];
  final client = FunctionsClient(
    'https://example.supabase.co/functions/v1',
    {'Authorization': 'Bearer user-token'},
    httpClient: MockClient((request) {
      sent.add(request);
      return reply(request);
    }),
  );
  return (api: SupabaseInterviewApi(client), sent: sent);
}

http.Response jsonResponse(int status, Object body) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json'},
    );

Future<InterviewApiError> errorOf(Future<void> call) async {
  try {
    await call;
  } on InterviewApiException catch (e) {
    return e.error;
  }
  fail('expected InterviewApiException');
}

void main() {
  test('start sends the request and reads the first question', () async {
    final (:api, :sent) = apiWith((_) async =>
        jsonResponse(200, {'question': 'Tell me about yourself.', 'remainingToday': 2}));

    final result =
        await api.start(interviewId: id, positionId: 'flutter_dev', level: 'B1');

    expect(result.question, 'Tell me about yourself.');
    expect(result.remainingToday, 2);
    expect(sent.single.url.path, '/functions/v1/interview');
    expect(jsonDecode(sent.single.body), {
      'action': 'start',
      'interviewId': id,
      'positionId': 'flutter_dev',
      'level': 'B1',
    });
  });

  test('next sends all turns and reads mistakes', () async {
    final (:api, :sent) = apiWith((_) async => jsonResponse(200, {
          'mistakes': [
            {'original': 'I am work', 'corrected': 'I work', 'explanation': 'Зайве am.'},
          ],
          'nextQuestion': 'Why Flutter?',
          'done': false,
        }));

    final result = await api.next(
      interviewId: id,
      positionId: 'flutter_dev',
      level: 'B1',
      turns: const [QaPair(question: 'Q1?', answer: 'I am work.')],
    );

    expect(result.mistakes.single.corrected, 'I work');
    expect(result.mistakes.single.explanation, 'Зайве am.');
    expect(result.nextQuestion, 'Why Flutter?');
    expect(result.done, isFalse);
    expect(jsonDecode(sent.single.body)['turns'], [
      {'question': 'Q1?', 'answer': 'I am work.'},
    ]);
  });

  test('the last answer ends the interview', () async {
    final (:api, sent: _) = apiWith((_) async =>
        jsonResponse(200, {'mistakes': [], 'nextQuestion': null, 'done': true}));
    final result = await api.next(
      interviewId: id,
      positionId: 'flutter_dev',
      level: 'B1',
      turns: const [QaPair(question: 'Q?', answer: 'A.')],
    );
    expect(result.done, isTrue);
    expect(result.nextQuestion, isNull);
  });

  test('server errors map to clear reasons', () async {
    final cases = {
      429: InterviewApiError.dailyLimit,
      502: InterviewApiError.aiUnavailable,
      503: InterviewApiError.aiUnavailable,
      409: InterviewApiError.notAllowed,
      // A token that expired a moment ago: Retry should work after it refreshes.
      401: InterviewApiError.unknown,
      400: InterviewApiError.unknown,
      500: InterviewApiError.unknown,
    };
    for (final MapEntry(key: status, value: expected) in cases.entries) {
      final (:api, sent: _) =
          apiWith((_) async => jsonResponse(status, {'error': 'x'}));
      expect(
        await errorOf(api.start(interviewId: id, positionId: 'p', level: 'B1')),
        expected,
        reason: 'status $status',
      );
    }
  });

  test('no connection is a network error', () async {
    final (:api, sent: _) =
        apiWith((_) async => throw const SocketException('offline'));
    expect(
      await errorOf(api.start(interviewId: id, positionId: 'p', level: 'B1')),
      InterviewApiError.network,
    );
  });

  test('an unexpected reply shape is unknown, not a crash', () async {
    final (:api, sent: _) =
        apiWith((_) async => jsonResponse(200, {'question': 42}));
    expect(
      await errorOf(api.start(interviewId: id, positionId: 'p', level: 'B1')),
      InterviewApiError.unknown,
    );
  });

  test('mapInterviewError handles errors raised outside the client', () {
    expect(mapInterviewError(TimeoutException('slow')), InterviewApiError.network);
    expect(mapInterviewError(const SocketException('x')), InterviewApiError.network);
    expect(mapInterviewError(StateError('x')), InterviewApiError.unknown);
  });
}
