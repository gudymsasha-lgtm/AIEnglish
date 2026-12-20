import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'device_voice.dart';
import 'speech_recognizer.dart';

/// Tests replace these with fakes.
final speechRecognizerProvider = Provider<SpeechRecognizer>((ref) => DeviceSpeechRecognizer());

final speakerProvider = Provider<Speaker>((ref) {
  final speaker = DeviceSpeaker();
  ref.onDispose(speaker.stop);
  return speaker;
});
