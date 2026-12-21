import 'dart:async';
import 'dart:io';

import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthUser;

import 'auth_repository.dart';

/// Turns any error from Supabase Auth or Google sign-in into an [AuthFailureCode].
AuthFailureCode mapAuthError(Object error) {
  if (error is GoogleSignInException) {
    return error.code == GoogleSignInExceptionCode.canceled
        ? AuthFailureCode.cancelled
        : AuthFailureCode.unknown;
  }
  if (error is AuthRetryableFetchException ||
      error is FunctionsFetchException ||
      error is SocketException ||
      error is TimeoutException) {
    return AuthFailureCode.network;
  }
  return AuthFailureCode.unknown;
}

/// [AuthRepository] backed by Supabase Auth; Google via native Android sign-in.
class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._auth, this._functions, {required this.googleServerClientId});

  final GoTrueClient _auth;
  final FunctionsClient _functions;

  /// Google OAuth "Web application" client id.
  final String? googleServerClientId;
  bool _googleReady = false;

  static AuthUser? _toUser(User? user) =>
      user == null ? null : AuthUser(id: user.id, email: user.email);

  @override
  AuthUser? get currentUser => _toUser(_auth.currentUser);

  @override
  Stream<AuthUser?> authStateChanges() async* {
    yield currentUser;
    yield* _auth.onAuthStateChange.map((state) => _toUser(state.session?.user));
  }

  Future<void> _guard(Future<void> Function() action) async {
    try {
      await action();
    } on AuthFailure {
      rethrow;
    } catch (error) {
      throw AuthFailure(mapAuthError(error));
    }
  }

  @override
  Future<void> signInWithGoogle() => _guard(() async {
        final google = GoogleSignIn.instance;
        if (!_googleReady) {
          await google.initialize(serverClientId: googleServerClientId);
          _googleReady = true;
        }
        final account = await google.authenticate();
        final idToken = account.authentication.idToken;
        if (idToken == null) throw const AuthFailure(AuthFailureCode.unknown);
        await _auth.signInWithIdToken(
          provider: OAuthProvider.google,
          idToken: idToken,
        );
      });

  @override
  Future<void> signOut() => _guard(() async {
        await _auth.signOut();
        if (_googleReady) await GoogleSignIn.instance.signOut();
      });

  @override
  Future<void> deleteAccount() => _guard(() async {
        await _functions
            .invoke('delete-account', method: HttpMethod.post)
            .timeout(const Duration(seconds: 30));
        // The user no longer exists on the server: forget the session here only.
        await _auth.signOut(scope: SignOutScope.local);
        if (_googleReady) await GoogleSignIn.instance.signOut();
      });
}
