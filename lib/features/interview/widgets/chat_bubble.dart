import 'package:flutter/material.dart';

import '../../../l10n/gen/app_localizations.dart';
import '../interview_api.dart';

/// One message of an interview: the interviewer's on the left, the user's on
/// the right. A ⚠ next to an answer with mistakes opens "how to say it better".
class ChatBubble extends StatelessWidget {
  const ChatBubble({super.key, required this.text, required this.fromUser, this.mistakes = const [], this.draft = false});

  final String text;
  final bool fromUser;
  final List<MistakeDraft> mistakes;
  final bool draft;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final bubble = Flexible(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: fromUser ? theme.colorScheme.primaryContainer : theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(text, style: draft ? const TextStyle(fontStyle: FontStyle.italic) : null),
      ),
    );
    return Row(
      mainAxisAlignment: fromUser ? MainAxisAlignment.end : MainAxisAlignment.start,
      children: [
        if (fromUser) const SizedBox(width: 48),
        if (mistakes.isNotEmpty)
          IconButton(
            tooltip: l10n.mistakeTooltip,
            icon: Icon(Icons.warning_amber_rounded, color: theme.colorScheme.error),
            onPressed: () => _showMistakes(context),
          ),
        bubble,
        if (!fromUser) const SizedBox(width: 48),
      ],
    );
  }

  void _showMistakes(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        final theme = Theme.of(context);
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            children: [
              Text(l10n.betterWay, style: theme.textTheme.titleLarge),
              for (final m in mistakes) ...[
                const SizedBox(height: 16),
                Text(m.original, style: const TextStyle(decoration: TextDecoration.lineThrough)),
                const SizedBox(height: 4),
                Text(m.corrected, style: theme.textTheme.titleMedium?.copyWith(color: theme.colorScheme.primary)),
                const SizedBox(height: 4),
                Text(m.explanation),
              ],
            ],
          ),
        );
      },
    );
  }
}
