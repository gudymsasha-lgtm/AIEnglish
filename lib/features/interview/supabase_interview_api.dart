import 'package:supabase_flutter/supabase_flutter.dart' show FunctionsClient;

import 'interview_api.dart';

/// Calls the Edge Function `interview` with the signed-in user's token.
class SupabaseInterviewApi implements InterviewApi {
  SupabaseInterviewApi(this._functions, {this.timeout = const Duration(seconds: 45)});

  final FunctionsClient _functions;
  final Duration timeout;

  @override
  Future<StartResult> start({
    required String interviewId,
    required String positionId,
    required String level,
  }) {
    return _call(
      {'action': 'start', 'interviewId': interviewId, 'positionId': positionId, 'level': level},
      StartResult.fromJson,
    );
  }

  @override
  Future<NextResult> next({
    required String interviewId,
    required String positionId,
    required String level,
    required List<QaPair> turns,
  }) {
    return _call(
      {
        'action': 'next',
        'interviewId': interviewId,
        'positionId': positionId,
        'level': level,
        'turns': [for (final turn in turns) turn.toJson()],
      },
      NextResult.fromJson,
    );
  }

  @override
  Future<SummaryResult> summary({
    required String interviewId,
    required String positionId,
    required String level,
    required List<QaPair> turns,
  }) {
    return _call(
      {
        'action': 'summary',
        'interviewId': interviewId,
        'positionId': positionId,
        'level': level,
        'turns': [for (final turn in turns) turn.toJson()],
      },
      SummaryResult.fromJson,
    );
  }

    Future<T> _call<T>(Map<String, Object> body, T Function(Object?) parse) async {
    try {
      final response = await _functions.invoke('interview', body: body).timeout(timeout);
      return parse(response.data);
    } catch (error) {
      throw InterviewApiException(mapInterviewError(error), error);
    }
  }
}
