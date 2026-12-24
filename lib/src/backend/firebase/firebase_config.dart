import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

// Phase 0 is hard-coded on purpose, like Nabd and Adasa. These values identify
// the Manba Firebase project (not the host app's). They are not secrets: access
// is controlled by firebase/firestore.rules.
const _projectId = 'manba-phase0';
const _messagingSenderId = '54822598984';
const _androidApiKey = 'AIzaSyDuTmCPZrg8ArvEJDE2O9nR25dDTpF0-NI';
const _androidAppId = '1:54822598984:android:79b8b13b45efe23c881b7d';
const _iosApiKey = 'AIzaSyDUjeytoD7Q3nPAxsKD2JJWWFN8t1tK_80';
const _iosAppId = '1:54822598984:ios:9bb871528c0a6648881b7d';

/// For working on the SDK without the project: the address of the emulators,
/// as the phone sees it. `--dart-define=MANBA_EMULATOR=10.0.2.2` on an Android
/// emulator, `localhost` on the iOS simulator. Ignored in release builds.
const _emulator = String.fromEnvironment('MANBA_EMULATOR');
const manbaEmulatorHost = kReleaseMode ? '' : _emulator;
const manbaEmulatorPort = 8089;

/// Null on platforms other than Android and iOS.
FirebaseOptions? manbaFirebaseOptions() {
  final mobile =
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);
  if (!mobile) return null;
  final android = defaultTargetPlatform == TargetPlatform.android;
  if (manbaEmulatorHost.isNotEmpty) {
    return FirebaseOptions(
      apiKey: 'AIzaSyDemoDemoDemoDemoDemoDemoDemoDemo0',
      appId: '1:1:${android ? 'android' : 'ios'}:1',
      projectId: 'demo-manba',
      messagingSenderId: '1',
    );
  }
  final apiKey = android ? _androidApiKey : _iosApiKey;
  final appId = android ? _androidAppId : _iosAppId;
  return FirebaseOptions(
    apiKey: apiKey,
    appId: appId,
    projectId: _projectId,
    messagingSenderId: _messagingSenderId,
  );
}
