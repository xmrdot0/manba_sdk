import 'package:firebase_core/firebase_core.dart';

/// Web app config of the Manba project. Not secret: access is controlled by
/// ../firebase/firestore.rules. `web/link/config.js` needs two of the same values.
const manbaOptions = FirebaseOptions(
  apiKey: 'AIzaSyDOt-ft7HBPZxGHDN9xcuGpM7BKPwsQqgY',
  appId: '1:54822598984:web:1d9570856c524ee3881b7d',
  projectId: 'manba-phase0',
  messagingSenderId: '54822598984',
  authDomain: 'manba-phase0.firebaseapp.com',
);

/// Config for the local emulators (`--dart-define=USE_EMULATOR=true`).
const emulatorOptions = FirebaseOptions(
  apiKey: 'demo-key',
  appId: '1:1:web:1',
  projectId: 'demo-manba',
  messagingSenderId: '1',
);
