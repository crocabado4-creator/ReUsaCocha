import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import 'firebase_options.dart';

const firebaseEmulatorHost = String.fromEnvironment('FIREBASE_EMULATOR_HOST');

late final FirebaseAuth auth;
late final FirebaseFirestore firestore;
bool _initialized = false;

bool get isFirebaseInitialized => _initialized;
FirebaseAuth? get maybeAuth => _initialized ? auth : null;
FirebaseFirestore? get maybeFirestore => _initialized ? firestore : null;

Future<void> initializeFirebase() async {
  if (_initialized) return;
  final options = DefaultFirebaseOptions.currentPlatform;
  final app = firebaseEmulatorHost.isEmpty
      ? await Firebase.initializeApp(options: options)
      : await Firebase.initializeApp(
          name: 'reusa-cocha-emulator',
          options: options.copyWith(projectId: 'demo-reusa-cocha'),
        );
  auth = FirebaseAuth.instanceFor(app: app);
  firestore = FirebaseFirestore.instanceFor(app: app);
  if (firebaseEmulatorHost.isNotEmpty) {
    firestore.useFirestoreEmulator(firebaseEmulatorHost, 8080);
    await auth.useAuthEmulator(firebaseEmulatorHost, 9099);
  }
  _initialized = true;
}
