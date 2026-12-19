import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../local/database_provider.dart';
import 'interview_repository.dart';
import 'practice_repository.dart';

final interviewRepositoryProvider = Provider<InterviewRepository>(
  (ref) => InterviewRepository(ref.watch(appDatabaseProvider)),
);

final practiceRepositoryProvider = Provider<PracticeRepository>(
  (ref) => PracticeRepository(ref.watch(appDatabaseProvider)),
);
