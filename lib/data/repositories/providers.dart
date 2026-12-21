import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../local/database_provider.dart';
import 'interview_repository.dart';
import 'position_titles_repository.dart';
import 'practice_repository.dart';

final interviewRepositoryProvider = Provider<InterviewRepository>(
  (ref) => InterviewRepository(ref.watch(appDatabaseProvider)),
);

final practiceRepositoryProvider = Provider<PracticeRepository>(
  (ref) => PracticeRepository(ref.watch(appDatabaseProvider)),
);

final positionTitlesRepositoryProvider = Provider<PositionTitlesRepository>(
  (ref) => PositionTitlesRepository(ref.watch(appDatabaseProvider)),
);
