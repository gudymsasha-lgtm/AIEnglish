/// The signed-in user, as the app needs it.
class AuthUser {
  const AuthUser({required this.id, this.email});

  final String id;
  final String? email;
}

/// Why signing in failed, in terms the UI can explain in Ukrainian.
enum AuthFailureCode {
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

/// Sign-in for the app: Google only. Implementations throw only [AuthFailure].
abstract interface class AuthRepository {
  AuthUser? get currentUser;

  /// Emits the current user right away, then on every sign-in and sign-out.
  Stream<AuthUser?> authStateChanges();

  Future<void> signInWithGoogle();

  Future<void> signOut();

  /// Deletes the account and everything stored for it on the server, then
  /// signs out on this phone. Throws [AuthFailure] (e.g. no internet) and then
  /// nothing is deleted.
  Future<void> deleteAccount();
}
