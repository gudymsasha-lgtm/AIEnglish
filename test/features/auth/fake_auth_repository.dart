import 'dart:async';

import 'package:ai_english/features/auth/auth_repository.dart';

/// In-memory [AuthRepository] for widget tests.
class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({AuthUser? signedIn}) : _user = signedIn;

  static const testUser = AuthUser(id: 'user-1', email: 'alex@test.local');

  final _changes = StreamController<AuthUser?>.broadcast();
  AuthUser? _user;

  /// Thrown (once) by the next sign-in call.
  AuthFailure? nextFailure;

  /// The Google window is closed by the user.
  bool googleCancels = false;

  int calls = 0;

  void _set(AuthUser? user) {
    _user = user;
    _changes.add(user);
  }

  @override
  AuthUser? get currentUser => _user;

  @override
  Stream<AuthUser?> authStateChanges() async* {
    yield _user;
    yield* _changes.stream;
  }

  @override
  Future<void> signInWithGoogle() async {
    calls++;
    if (googleCancels) throw const AuthFailure(AuthFailureCode.cancelled);
    final failure = nextFailure;
    if (failure != null) {
      nextFailure = null;
      throw failure;
    }
    _set(testUser);
  }

  @override
  Future<void> signOut() async => _set(null);

  /// Thrown (once) by the next deleteAccount call.
  AuthFailure? nextDeleteFailure;
  int deleteCalls = 0;

  @override
  Future<void> deleteAccount() async {
    deleteCalls++;
    final failure = nextDeleteFailure;
    if (failure != null) {
      nextDeleteFailure = null;
      throw failure;
    }
    _set(null);
  }
}
