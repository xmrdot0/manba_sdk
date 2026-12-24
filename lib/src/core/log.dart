import 'package:flutter/foundation.dart';

/// How much the SDK prints. Release builds never print, whatever the level.
enum ManbaLogLevel {
  /// Nothing.
  off,

  /// Problems, such as an event that was dropped. The default.
  info,

  /// Also one line for everything that is recorded (names only).
  debug,
}

ManbaLogLevel manbaLogLevel = ManbaLogLevel.info;

/// Debug-only logging. Never pass personal data to this.
void manbaLog(String message) {
  if (kDebugMode && manbaLogLevel != ManbaLogLevel.off) {
    debugPrint('[Manba] $message');
  }
}

/// Like [manbaLog], for the [ManbaLogLevel.debug] level only.
void manbaDebug(String message) {
  if (kDebugMode && manbaLogLevel == ManbaLogLevel.debug) {
    debugPrint('[Manba] $message');
  }
}
