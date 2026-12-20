import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/local/app_database.dart';
import '../../data/repositories/providers.dart';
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

/// The interview that was started but not finished, if any (local, works offline).
final unfinishedInterviewProvider = StreamProvider<Interview?>(
  (ref) => ref.watch(interviewRepositoryProvider).watchUnfinished(),
);

/// Interviews the user can still start today. Refresh with `ref.invalidate`.
final remainingTodayProvider = FutureProvider<int>(
  (ref) => ref.watch(positionsRepositoryProvider).remainingToday(),
);
