/// Turns the user's spoken English into text. A swappable part: today it is the
/// phone's own recognizer; a cloud recognizer can replace it without other changes.
abstract interface class SpeechRecognizer {
  /// Asks for the microphone permission if needed. False when there is no
  /// permission or no speech recognition on this phone.
  Future<bool> ensureReady();

  /// Starts listening (English). [onPartial] gets the text recognized so far.
  Future<void> start({required void Function(String partial) onPartial});

  /// Stops listening and returns the final text (may be empty).
  Future<String> stop();
}

/// Reads the interviewer's questions aloud. A swappable part, like [SpeechRecognizer].
abstract interface class Speaker {
  /// Speaks [text] in English; completes when it has been read out.
  Future<void> speak(String text);

  Future<void> stop();
}
