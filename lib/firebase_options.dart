import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// Default Firebase configuration options for different platforms
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      case TargetPlatform.macOS:
        return macos;
      case TargetPlatform.windows:
        return windows;
      case TargetPlatform.linux:
        return linux;
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  // Web configuration
  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyAVNyKaevzrvV_GVgLg6tF1D2peeaW9CwE',
    appId: '1:607530537417:web:718768bca02575820e1818',
    messagingSenderId: '607530537417',
    projectId: 'apt4us-d93c0',
    authDomain: 'apt4us-d93c0.firebaseapp.com',
    storageBucket: 'apt4us-d93c0.firebasestorage.app',
  );

  // Android configuration
  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyB-6IXaqtiO8DUWa3TqfGAb-uXi9vTRQY8',
    appId: '1:607530537417:android:a06202dd51af4a7d0e1818',
    messagingSenderId: '607530537417',
    projectId: 'apt4us-d93c0',
    storageBucket: 'apt4us-d93c0.firebasestorage.app',
  );

  // iOS configuration
  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyD3SfHJy0-5-TieG2UaRXkaySmL2Pm566g',
    appId: '1:607530537417:ios:aaca419c7be0b5050e1818',
    messagingSenderId: '607530537417',
    projectId: 'apt4us-d93c0',
    storageBucket: 'apt4us-d93c0.firebasestorage.app',
    iosBundleId: 'com.aptitude4us.app',
  );

  // macOS configuration (uses same as iOS)
  static const FirebaseOptions macos = FirebaseOptions(
    apiKey: 'AIzaSyD3SfHJy0-5-TieG2UaRXkaySmL2Pm566g',
    appId: '1:607530537417:ios:aaca419c7be0b5050e1818',
    messagingSenderId: '607530537417',
    projectId: 'apt4us-d93c0',
    storageBucket: 'apt4us-d93c0.firebasestorage.app',
    iosBundleId: 'com.aptitude4us.app',
  );

  // Windows configuration (uses web config as fallback)
  static const FirebaseOptions windows = FirebaseOptions(
    apiKey: 'AIzaSyAVNyKaevzrvV_GVgLg6tF1D2peeaW9CwE',
    appId: '1:607530537417:web:718768bca02575820e1818',
    messagingSenderId: '607530537417',
    projectId: 'apt4us-d93c0',
    storageBucket: 'apt4us-d93c0.firebasestorage.app',
  );

  // Linux configuration (uses web config as fallback)
  static const FirebaseOptions linux = FirebaseOptions(
    apiKey: 'AIzaSyAVNyKaevzrvV_GVgLg6tF1D2peeaW9CwE',
    appId: '1:607530537417:web:718768bca02575820e1818',
    messagingSenderId: '607530537417',
    projectId: 'apt4us-d93c0',
    storageBucket: 'apt4us-d93c0.firebasestorage.app',
  );
}
