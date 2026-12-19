import 'package:flutter/material.dart';

import '../../l10n/gen/app_localizations.dart';

/// List of past interviews. Reads from the local database from task 4 on.
class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.historyTitle)),
      body: Center(child: Text(l10n.historyEmpty)),
    );
  }
}
