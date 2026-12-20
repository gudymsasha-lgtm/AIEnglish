import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'interview_api.dart';
import 'positions_repository.dart';
import 'supabase_interview_api.dart';

final interviewApiProvider = Provider<InterviewApi>(
  (ref) => SupabaseInterviewApi(Supabase.instance.client.functions),
);

final positionsRepositoryProvider = Provider<PositionsRepository>(
  (ref) => PositionsRepository(Supabase.instance.client),
);

/// Positions for the start screen. Refresh with `ref.invalidate`.
final positionsProvider = FutureProvider<List<Position>>(
  (ref) => ref.watch(positionsRepositoryProvider).fetch(),
);

/// Interviews the user can still start today. Refresh with `ref.invalidate`.
final remainingTodayProvider = FutureProvider<int>(
  (ref) => ref.watch(positionsRepositoryProvider).remainingToday(),
);
