import 'package:flutter/material.dart';

import '../../l10n/gen/app_localizations.dart';

/// Start of a new interview. Position and level pickers come in plan 4.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.homeTitle)),
      body: const SizedBox.shrink(),
    );
  }
}
