import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// Firebase configuration for TG NEXUS.
///
/// Run `flutterfire configure --platforms=windows` after creating the dedicated
/// TG NEXUS Firebase project to populate these values with your project's
/// actual Firebase credentials.
class DefaultFirebaseOptions {
  static bool get isConfigured {
    final opts = currentPlatform;
    return opts.apiKey.isNotEmpty &&
        !opts.apiKey.startsWith('YOUR_') &&
        opts.projectId.isNotEmpty &&
        !opts.projectId.startsWith('YOUR_');
  }

  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return windows;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.windows:
        return windows;
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are configured only for Windows desktop.',
        );
    }
  }

  static const FirebaseOptions windows = FirebaseOptions(
    apiKey: 'AIzaSyAvRQjh8vIYqDXNN8AkwexEZQ6bNsRI81Q',
    appId: '1:710776734107:android:0dd5129443052cd4b2613e',
    messagingSenderId: '710776734107',
    projectId: 'tg-nexus-f11dd',
    authDomain: 'tg-nexus-f11dd.firebaseapp.com',
    storageBucket: 'tg-nexus-f11dd.firebasestorage.app',
  );
}
