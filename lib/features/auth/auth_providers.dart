import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthUser;

import '../../config/supabase_config.dart';
import 'auth_repository.dart';
import 'supabase_auth_repository.dart';

/// Sign-in service. Tests override it with a fake.
final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => SupabaseAuthRepository(
    Supabase.instance.client.auth,
    Supabase.instance.client.functions,
    googleServerClientId: googleWebClientId,
  ),
);

/// The signed-in user, or null.
final authStateProvider = StreamProvider<AuthUser?>(
  (ref) => ref.watch(authRepositoryProvider).authStateChanges(),
);
