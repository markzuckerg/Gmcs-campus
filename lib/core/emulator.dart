import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';

/// Local screenshot and emulator runs pass `--dart-define=USE_FIREBASE_EMULATOR=true`.
const bool kUseFirebaseEmulator = bool.fromEnvironment('USE_FIREBASE_EMULATOR');

const String _emulatorHost = String.fromEnvironment(
  'FIREBASE_EMULATOR_HOST',
  defaultValue: 'localhost',
);

/// Points Auth, Firestore, Storage, and Functions at the local emulators.
/// No-op unless [kUseFirebaseEmulator] is set. Call immediately after Firebase init.
Future<void> connectFirebaseEmulatorsIfRequested() async {
  if (!kUseFirebaseEmulator) return;
  await FirebaseAuth.instance.useAuthEmulator(_emulatorHost, 9099);
  FirebaseFirestore.instance.useFirestoreEmulator(_emulatorHost, 8080);
  await FirebaseStorage.instance.useStorageEmulator(_emulatorHost, 9199);
  FirebaseFunctions.instanceFor(region: 'asia-south1')
      .useFunctionsEmulator(_emulatorHost, 5001);
}
