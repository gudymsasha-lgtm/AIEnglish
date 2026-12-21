import 'package:flutter/material.dart';

import '../../l10n/gen/app_localizations.dart';

/// One practice card: first only [front] (the user tries on their own),
/// then, after "Показати відповідь", [back] and [note] with "Знаю" and
/// "Ще повторю". Give each card its own key so the answer hides again.
class PracticeCard extends StatefulWidget {
  const PracticeCard({
    super.key,
    required this.hint,
    required this.front,
    required this.back,
    this.note,
    required this.counter,
    required this.onKnow,
    required this.onAgain,
  });

  final String hint;
  final String front;
  final String back;
  final String? note;
  final String counter;
  final VoidCallback onKnow;
  final VoidCallback onAgain;

  @override
  State<PracticeCard> createState() => _PracticeCardState();
}

class _PracticeCardState extends State<PracticeCard> {
  bool _revealed = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(widget.counter, textAlign: TextAlign.end, style: theme.textTheme.bodySmall),
        const SizedBox(height: 16),
        Text(widget.hint, style: theme.textTheme.bodySmall),
        const SizedBox(height: 8),
        Text(widget.front, style: theme.textTheme.headlineSmall),
        const SizedBox(height: 32),
        if (!_revealed)
          FilledButton(
            onPressed: () => setState(() => _revealed = true),
            child: Text(l10n.practiceShowAnswer),
          )
        else ...[
          Text(widget.back, style: theme.textTheme.headlineSmall?.copyWith(color: theme.colorScheme.primary)),
          if (widget.note != null) ...[
            const SizedBox(height: 8),
            Text(widget.note!),
          ],
          const SizedBox(height: 32),
          Row(
            children: [
              Expanded(child: OutlinedButton(onPressed: widget.onAgain, child: Text(l10n.practiceAgain))),
              const SizedBox(width: 12),
              Expanded(child: FilledButton(onPressed: widget.onKnow, child: Text(l10n.practiceKnow))),
            ],
          ),
        ],
      ],
    );
  }
}
