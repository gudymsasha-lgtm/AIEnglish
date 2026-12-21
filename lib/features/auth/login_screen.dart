import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../l10n/gen/app_localizations.dart';
import 'auth_providers.dart';
import 'auth_repository.dart';

/// Sign in with Google (the only way to sign in).
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  bool _busy = false;
  AuthFailureCode? _failure;

  Future<void> _signIn() async {
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      await ref.read(authRepositoryProvider).signInWithGoogle();
    } on AuthFailure catch (failure) {
      if (failure.code != AuthFailureCode.cancelled && mounted) {
        setState(() => _failure = failure.code);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _message(AppLocalizations l10n, AuthFailureCode code) => switch (code) {
        AuthFailureCode.network => l10n.errorNetwork,
        AuthFailureCode.cancelled || AuthFailureCode.unknown => l10n.errorUnknown,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(l10n.appTitle, style: theme.textTheme.displaySmall),
                const SizedBox(height: 8),
                Text(l10n.loginTagline, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
                const SizedBox(height: 48),
                if (_failure != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      _message(l10n, _failure!),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
                GoogleSignInButton(label: l10n.googleButton, onPressed: _busy ? null : _signIn),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The standard "Sign in with Google" button (Google's branding guidelines,
/// light theme): white, thin grey outline, the colored G, rounded ends.
class GoogleSignInButton extends StatelessWidget {
  const GoogleSignInButton({super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF1F1F1F),
        disabledForegroundColor: const Color(0x611F1F1F),
        side: const BorderSide(color: Color(0xFF747775)),
        shape: const StadiumBorder(),
        minimumSize: const Size(0, 40),
        padding: const EdgeInsets.only(left: 12, right: 12),
        textStyle: const TextStyle(fontFamily: 'Roboto', fontWeight: FontWeight.w500, fontSize: 14, letterSpacing: 0.25),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SvgPicture.asset('assets/images/google_g.svg', key: const Key('google-logo'), width: 20, height: 20),
          const SizedBox(width: 10),
          Text(label),
        ],
      ),
    );
  }
}
