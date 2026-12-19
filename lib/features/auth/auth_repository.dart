/// The signed-in user, as the app needs it.
class AuthUser {
  const AuthUser({required this.id, this.email});

  final String id;
  final String? email;
}

/// Why signing in failed, in terms the UI can explain in Ukrainian.
enum AuthFailureCode {
  invalidCredentials,
  emailInUse,
  weakPassword,
  network,
  cancelled,
  unknown,
}

class AuthFailure implements Exception {
  const AuthFailure(this.code);

  final AuthFailureCode code;

  @override
  String toString() => 'AuthFailure($code)';
}

/// Sign-in for the app. Implementations throw only [AuthFailure].
abstract interface class AuthRepository {
  AuthUser? get currentUser;

  /// Emits the current user right away, then on every sign-in and sign-out.
  Stream<AuthUser?> authStateChanges();

  Future<void> signInWithEmail({
    required String email,
    required String password,
  });

  Future<void> signUpWithEmail({
    required String email,
    required String password,
  });

  Future<void> signInWithGoogle();

  Future<void> signOut();
}
