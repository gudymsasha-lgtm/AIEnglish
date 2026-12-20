import 'dart:convert';

import 'package:ai_english/features/interview/positions_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

({PositionsRepository repo, List<Uri> urls}) repoWith(Object Function(Uri url) body,
    {DateTime? now}) {
  final urls = <Uri>[];
  final client = SupabaseClient(
    'https://example.supabase.co',
    'publishable-key',
    httpClient: MockClient((request) async {
      urls.add(request.url);
      return http.Response(jsonEncode(body(request.url)), 200,
          headers: {'content-type': 'application/json'}, request: request);
    }),
  );
  return (
    repo: PositionsRepository(client, now: () => now ?? DateTime.utc(2026, 12, 20, 23, 59)),
    urls: urls,
  );
}

void main() {
  test('fetch reads positions in their order', () async {
    final (:repo, :urls) = repoWith((_) => [
          {'id': 'flutter_dev', 'title_uk': 'Flutter-розробник', 'title_en': 'Flutter developer', 'sort_order': 1},
          {'id': 'qa_engineer', 'title_uk': 'Тестувальник', 'title_en': 'QA engineer', 'sort_order': 2},
        ]);

    final positions = await repo.fetch();

    expect(positions.map((p) => p.id), ['flutter_dev', 'qa_engineer']);
    expect(positions.first.titleUk, 'Flutter-розробник');
    expect(urls.single.path, '/rest/v1/positions');
    expect(urls.single.queryParameters['order'], startsWith('sort_order.asc'));
  });

  test('remainingToday is the limit minus today\'s UTC count', () async {
    final (:repo, :urls) = repoWith((_) => [
          {'interviews_started': 1},
        ]);

    expect(await repo.remainingToday(), dailyInterviewLimit - 1);
    expect(urls.single.path, '/rest/v1/usage_daily');
    expect(urls.single.queryParameters['day'], 'eq.2026-12-20');
  });

  test('the UTC day is used even when local time is already tomorrow', () async {
    final (:repo, :urls) = repoWith((_) => <Object>[],
        now: DateTime.parse('2026-12-21T01:30:00+02:00'));
    await repo.remainingToday();
    expect(urls.single.queryParameters['day'], 'eq.2026-12-20');
  });

  test('no counter row today means the full limit', () async {
    final (:repo, urls: _) = repoWith((_) => <Object>[]);
    expect(await repo.remainingToday(), dailyInterviewLimit);
  });

  test('the remaining count never goes below zero', () async {
    final (:repo, urls: _) = repoWith((_) => [
          {'interviews_started': 7},
        ]);
    expect(await repo.remainingToday(), 0);
  });
}
