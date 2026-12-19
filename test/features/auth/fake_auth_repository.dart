import 'dart:async';

import 'package:ai_english/features/auth/auth_repository.dart';

/// In-memory [AuthRepository] for widget tests.
class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({AuthUser? signedIn}) : _user = signedIn;

  static const testUser = AuthUser(id: 'user-1', email: 'alex@test.local');

  final _changes = StreamController<AuthUser?>.broadcast();
  AuthUser? _user;

  /// Thrown (once) by the next sign-in or sign-up call.
  AuthFailure? nextFailure;

  /// The Google window is closed by the user.
  bool googleCancels = false;

  int calls = 0;

  void _set(AuthUser? user) {
    _user = user;
    _changes.add(user);
  }

  Future<void> _attempt() async {
    calls++;
    final failure = nextFailure;
    if (failure != null) {
      nextFailure = null;
      throw failure;
    }
    _set(testUser);
  }

  @override
  AuthUser? get currentUser => _user;

  @override
  Stream<AuthUser?> authStateChanges() async* {
    yield _user;
    yield* _changes.stream;
  }

  @override
  Future<void> signInWithEmail({required String email, required String password}) =>
      _attempt();

  @override
  Future<void> signUpWithEmail({required String email, required String password}) =>
      _attempt();

  @override
  Future<void> signInWithGoogle() {
    if (googleCancels) {
      calls++;
      throw const AuthFailure(AuthFailureCode.cancelled);
    }
    return _attempt();
  }

  @override
  Future<void> signOut() async => _set(null);
}
