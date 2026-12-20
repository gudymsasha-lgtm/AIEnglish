import 'dart:async';

import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'speech_recognizer.dart';

/// The phone's built-in speech recognition (package speech_to_text).
class DeviceSpeechRecognizer implements SpeechRecognizer {
  final SpeechToText _stt = SpeechToText();
  String _text = '';
  Completer<String>? _final;

  @override
  Future<bool> ensureReady() async {
    try {
      return await _stt.initialize(
        onStatus: (status) {
          if (status == SpeechToText.doneStatus) _finish();
        },
        onError: (_) => _finish(),
      );
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> start({required void Function(String partial) onPartial}) async {
    _text = '';
    _final = Completer<String>();
    await _stt.listen(
      onResult: (result) {
        _text = result.recognizedWords;
        onPartial(_text);
        if (result.finalResult) _finish();
      },
      listenOptions: SpeechListenOptions(
        localeId: 'en_US',
        listenMode: ListenMode.dictation,
        partialResults: true,
        cancelOnError: true,
        listenFor: const Duration(minutes: 2),
        // Long enough for a thinking pause while the mic is held.
        pauseFor: const Duration(seconds: 30),
      ),
    );
  }

  @override
  Future<String> stop() async {
    final done = _final;
    if (done == null) return '';
    await _stt.stop();
    // The final result arrives shortly after stop; do not wait for it forever.
    return done.future.timeout(const Duration(seconds: 2), onTimeout: () => _text);
  }

  void _finish() {
    final done = _final;
    if (done != null && !done.isCompleted) done.complete(_text);
  }
}

/// The phone's built-in text-to-speech (package flutter_tts).
class DeviceSpeaker implements Speaker {
  final FlutterTts _tts = FlutterTts();
  bool _ready = false;

  @override
  Future<void> speak(String text) async {
    if (!_ready) {
      await _tts.setLanguage('en-US');
      await _tts.awaitSpeakCompletion(true);
      _ready = true;
    }
    await _tts.speak(text);
  }

  @override
  Future<void> stop() async {
    await _tts.stop();
  }
}
