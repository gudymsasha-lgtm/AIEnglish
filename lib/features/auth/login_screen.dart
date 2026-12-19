import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/gen/app_localizations.dart';
import 'auth_providers.dart';
import 'auth_repository.dart';

/// Sign in or sign up with email and password, or with Google.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  AuthFailureCode? _failure;

  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function(AuthRepository auth) action,
      {bool validate = true}) async {
    if (validate && !_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      await action(ref.read(authRepositoryProvider));
    } on AuthFailure catch (failure) {
      if (failure.code != AuthFailureCode.cancelled && mounted) {
        setState(() => _failure = failure.code);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _message(AppLocalizations l10n, AuthFailureCode code) => switch (code) {
        AuthFailureCode.invalidCredentials => l10n.errorInvalidCredentials,
        AuthFailureCode.emailInUse => l10n.errorEmailInUse,
        AuthFailureCode.weakPassword => l10n.errorWeakPassword,
        AuthFailureCode.network => l10n.errorNetwork,
        AuthFailureCode.cancelled || AuthFailureCode.unknown => l10n.errorUnknown,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.loginTitle)),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              TextFormField(
                controller: _email,
                decoration: InputDecoration(labelText: l10n.emailLabel),
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                validator: (value) =>
                    _emailPattern.hasMatch((value ?? '').trim())
                        ? null
                        : l10n.errorEmailInvalid,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _password,
                decoration: InputDecoration(labelText: l10n.passwordLabel),
                obscureText: true,
                autofillHints: const [AutofillHints.password],
                validator: (value) =>
                    (value ?? '').length >= 8 ? null : l10n.errorPasswordShort,
              ),
              const SizedBox(height: 16),
              if (_failure != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    _message(l10n, _failure!),
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                ),
              FilledButton(
                onPressed: _busy
                    ? null
                    : () => _run((auth) => auth.signInWithEmail(
                        email: _email.text.trim(), password: _password.text)),
                child: Text(l10n.signInButton),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: _busy
                    ? null
                    : () => _run((auth) => auth.signUpWithEmail(
                        email: _email.text.trim(), password: _password.text)),
                child: Text(l10n.signUpButton),
              ),
              const SizedBox(height: 24),
              OutlinedButton.icon(
                onPressed: _busy
                    ? null
                    : () => _run((auth) => auth.signInWithGoogle(),
                        validate: false),
                icon: const Icon(Icons.login),
                label: Text(l10n.googleButton),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
