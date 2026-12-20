import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../l10n/gen/app_localizations.dart';
import 'interview_api.dart';
import 'interview_controller.dart';
import 'positions_repository.dart';

/// The interview itself: questions on the left, answers on the right, a
/// warning mark next to an answer with mistakes, and a hold-to-talk mic.
/// Opens either a new interview ([positionId] and [level]) or an unfinished
/// one ([resumeId]).
class InterviewScreen extends ConsumerStatefulWidget {
  const InterviewScreen.start({super.key, required String this.positionId, required String this.level})
      : resumeId = null;

  const InterviewScreen.resume({super.key, required String this.resumeId})
      : positionId = null,
        level = null;

  final String? positionId;
  final String? level;
  final String? resumeId;

  @override
  ConsumerState<InterviewScreen> createState() => _InterviewScreenState();
}

class _InterviewScreenState extends ConsumerState<InterviewScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final controller = ref.read(interviewControllerProvider.notifier);
      final resumeId = widget.resumeId;
      if (resumeId != null) {
        controller.resume(resumeId);
      } else {
        controller.begin(positionId: widget.positionId!, level: widget.level!);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(interviewControllerProvider);
    final controller = ref.read(interviewControllerProvider.notifier);

    final bubbles = <Widget>[
      for (final turn in state.turns) ...[
        _Bubble(text: turn.question, fromUser: false),
        if (turn.answer != null) _Bubble(text: turn.answer!, fromUser: true, mistakes: turn.mistakes),
      ],
      if (state.phase == InterviewPhase.listening && state.partialAnswer.isNotEmpty)
        _Bubble(text: state.partialAnswer, fromUser: true, draft: true),
    ];

    return Scaffold(
      appBar: AppBar(title: Text(l10n.interviewTitle)),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              reverse: true,
              padding: const EdgeInsets.all(16),
              children: bubbles.reversed.toList(),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: _BottomPanel(state: state, controller: controller),
            ),
          ),
        ],
      ),
    );
  }
}

class _BottomPanel extends StatelessWidget {
  const _BottomPanel({required this.state, required this.controller});

  final InterviewState state;
  final InterviewController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    switch (state.phase) {
      case InterviewPhase.finished:
        return Column(mainAxisSize: MainAxisSize.min, children: [
          Text(l10n.interviewFinished, style: theme.textTheme.titleMedium),
          const SizedBox(height: 12),
          FilledButton(onPressed: () => context.go('/history'), child: Text(l10n.toHistoryButton)),
        ]);
      case InterviewPhase.failed:
        final error = state.error ?? InterviewApiError.unknown;
        final canRetry = error != InterviewApiError.dailyLimit && error != InterviewApiError.notAllowed;
        return Column(mainAxisSize: MainAxisSize.min, children: [
          Text(_errorText(l10n, error), textAlign: TextAlign.center, style: TextStyle(color: theme.colorScheme.error)),
          if (canRetry) ...[
            const SizedBox(height: 12),
            FilledButton(onPressed: controller.retry, child: Text(l10n.retryButton)),
          ],
        ]);
      case _:
        final canTalk = state.phase == InterviewPhase.waitingForAnswer || state.phase == InterviewPhase.listening;
        final listening = state.phase == InterviewPhase.listening;
        final hint = switch (state.phase) {
          InterviewPhase.idle || InterviewPhase.starting => l10n.startingInterview,
          InterviewPhase.speaking => l10n.interviewerSpeaking,
          InterviewPhase.listening => l10n.listening,
          InterviewPhase.sending => l10n.checkingAnswer,
          _ when state.micUnavailable => l10n.micUnavailable,
          _ when state.emptyAnswer => l10n.emptyAnswer,
          _ => l10n.holdToTalk,
        };
        return Column(mainAxisSize: MainAxisSize.min, children: [
          Text(hint, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          Listener(
            key: const Key('mic'),
            onPointerDown: canTalk ? (_) => controller.holdMicDown() : null,
            onPointerUp: canTalk ? (_) => controller.holdMicUp() : null,
            onPointerCancel: canTalk ? (_) => controller.holdMicUp() : null,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: listening ? 96 : 80,
              height: listening ? 96 : 80,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: canTalk ? (listening ? theme.colorScheme.error : theme.colorScheme.primary) : theme.disabledColor,
              ),
              child: Icon(Icons.mic, size: 40, color: theme.colorScheme.onPrimary),
            ),
          ),
        ]);
    }
  }

  static String _errorText(AppLocalizations l10n, InterviewApiError error) => switch (error) {
        InterviewApiError.dailyLimit => l10n.dailyLimitReached(dailyInterviewLimit),
        InterviewApiError.network => l10n.errorNetwork,
        InterviewApiError.aiUnavailable => l10n.aiUnavailable,
        InterviewApiError.notAllowed => l10n.interviewNotAllowed,
        InterviewApiError.unknown => l10n.errorUnknown,
      };
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.text, required this.fromUser, this.mistakes = const [], this.draft = false});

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
