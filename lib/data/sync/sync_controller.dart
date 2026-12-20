import 'package:flutter/foundation.dart';

/// Starts sync and makes sure only one runs at a time.
///
/// A call while a sync is running gets the same result, and one more run
/// follows, so changes made during the first run are not left waiting.
class SyncController {
  SyncController({
    required this._sync,
    required this._currentUserId,
  });

  final Future<void> Function(String userId) _sync;
  final String? Function() _currentUserId;

  Future<bool>? _running;
  bool _runAgain = false;

  /// `true` if the last run succeeded; `false` when signed out or on an error
  /// (no network, server error). Never throws.
  Future<bool> syncNow() {
    final running = _running;
    if (running != null) {
      _runAgain = true;
      return running;
    }
    return _running = _runUntilQuiet();
  }

  Future<bool> _runUntilQuiet() async {
    var ok = false;
    try {
      do {
        _runAgain = false;
        final userId = _currentUserId();
        if (userId == null) {
          debugPrint('Sync skipped: nobody is signed in');
          return false;
        }
        try {
          await _sync(userId);
          ok = true;
          debugPrint('Sync done');
        } catch (error, stack) {
          debugPrint('Sync failed: $error\n$stack');
          ok = false;
        }
      } while (_runAgain);
      return ok;
    } finally {
      _running = null;
    }
  }
}
