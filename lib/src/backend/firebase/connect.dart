import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_firestore_platform_interface/cloud_firestore_platform_interface.dart';
// Not exported by the package, and needed for the workaround below.
// ignore: implementation_imports
import 'package:cloud_firestore_platform_interface/src/method_channel/method_channel_firestore.dart';
import 'package:firebase_core/firebase_core.dart';

import '../../core/log.dart';
import '../manba_backend.dart';
import 'firebase_config.dart';
import 'firestore_attribution_store.dart';
import 'firestore_backend.dart';

/// A named app, so the host app's own Firebase project is left alone.
const manbaFirebaseAppName = 'manba';

Future<ManbaConnection?> connectFirebase({required String accountId}) async {
  final options = manbaFirebaseOptions();
  if (options == null) {
    manbaLog('Firebase is not configured, so nothing will be recorded.');
    return null;
  }
  FirebaseApp? app;
  for (final existing in Firebase.apps) {
    if (existing.name == manbaFirebaseAppName) app = existing; // Hot restart.
  }
  app ??= await Firebase.initializeApp(
    name: manbaFirebaseAppName,
    options: options,
  );
  _supportHostWithoutFirebase(app);
  final firestore = FirebaseFirestore.instanceFor(app: app);
  if (manbaEmulatorHost.isNotEmpty) {
    try {
      firestore.useFirestoreEmulator(manbaEmulatorHost, manbaEmulatorPort);
    } catch (_) {} // Already set, after a hot restart.
  }
  return ManbaConnection(
    backend: FirestoreBackend(firestore, accountId: accountId),
    attribution: FirestoreAttributionStore(firestore, accountId: accountId),
  );
}

/// cloud_firestore creates its platform object from the host app's default
/// Firebase app, and throws when there is none, even though we pass our own.
/// Creating it from ours first avoids that. Found and fixed the same way in
/// Nabd.
void _supportHostWithoutFirebase(FirebaseApp app) {
  if (Firebase.apps.any((other) => other.name == defaultFirebaseAppName)) {
    return;
  }
  FirebaseFirestorePlatform.instance = MethodChannelFirebaseFirestore(
    app: app,
    databaseId: '(default)',
  );
}
