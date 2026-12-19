import 'dart:io';

import 'package:ai_english/features/auth/auth_repository.dart';
import 'package:ai_english/features/auth/supabase_auth_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('wrong email or password', () {
    expect(mapAuthError(const AuthApiException('x', code: 'invalid_credentials')),
        AuthFailureCode.invalidCredentials);
  });

  test('email already registered', () {
    expect(mapAuthError(const AuthApiException('x', code: 'user_already_exists')),
        AuthFailureCode.emailInUse);
    expect(mapAuthError(const AuthApiException('x', code: 'email_exists')),
        AuthFailureCode.emailInUse);
  });

  test('weak password', () {
    expect(mapAuthError(const AuthApiException('x', code: 'weak_password')),
        AuthFailureCode.weakPassword);
  });

  test('no connection', () {
    expect(mapAuthError(AuthRetryableFetchException()), AuthFailureCode.network);
    expect(mapAuthError(const SocketException('offline')),
        AuthFailureCode.network);
  });

  test('Google window closed by the user', () {
    expect(
        mapAuthError(const GoogleSignInException(
            code: GoogleSignInExceptionCode.canceled)),
        AuthFailureCode.cancelled);
  });

  test('anything else', () {
    expect(mapAuthError(Exception('?')), AuthFailureCode.unknown);
    expect(mapAuthError(const AuthApiException('x', code: 'something_new')),
        AuthFailureCode.unknown);
  });
}
