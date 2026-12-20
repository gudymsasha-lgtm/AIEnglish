import 'dart:async';

import 'package:ai_english/features/interview/voice/speech_recognizer.dart';

/// Recognizer that "hears" [nextAnswer] while the mic is held.
class FakeSpeechRecognizer implements SpeechRecognizer {
  bool ready = true;
  String nextAnswer = '';
  bool listening = false;
  int startCalls = 0;
  int stopCalls = 0;

  /// When set, `ensureReady` waits for it (like the Android permission dialog).
  Completer<void>? readyGate;

  /// The partial-text callback of the current session.
  void Function(String partial)? onPartial;

  @override
  Future<bool> ensureReady() async {
    final gate = readyGate;
    readyGate = null;
    if (gate != null) await gate.future;
    return ready;
  }

  @override
  Future<void> start({required void Function(String partial) onPartial}) async {
    startCalls++;
    listening = true;
    this.onPartial = onPartial;
    onPartial(nextAnswer);
  }

  @override
  Future<String> stop() async {
    stopCalls++;
    listening = false;
    // Stopping is asynchronous on a real phone too.
    await Future<void>.value();
    return nextAnswer;
  }
}

/// Speaker that only records what it was asked to say.
class FakeSpeaker implements Speaker {
  final List<String> spoken = [];

  @override
  Future<void> speak(String text) async => spoken.add(text);

  @override
  Future<void> stop() async {}
}
