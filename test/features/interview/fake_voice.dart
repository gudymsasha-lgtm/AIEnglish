import 'package:ai_english/features/interview/voice/speech_recognizer.dart';

/// Recognizer that "hears" [nextAnswer] while the mic is held.
class FakeSpeechRecognizer implements SpeechRecognizer {
  bool ready = true;
  String nextAnswer = '';
  bool listening = false;

  @override
  Future<bool> ensureReady() async => ready;

  @override
  Future<void> start({required void Function(String partial) onPartial}) async {
    listening = true;
    onPartial(nextAnswer);
  }

  @override
  Future<String> stop() async {
    listening = false;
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
