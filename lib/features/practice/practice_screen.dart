import 'package:flutter/material.dart';

import '../../l10n/gen/app_localizations.dart';

/// Offline practice of mistakes and words. Reads from the local database
/// from task 4 on.
class PracticeScreen extends StatelessWidget {
  const PracticeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.practiceTitle)),
      body: Center(child: Text(l10n.practiceEmpty)),
    );
  }
}
