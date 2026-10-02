// Generated from Firebase project lani-center for the supplier apps.
// ignore_for_file: type=lint
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      throw UnsupportedError(
        'DefaultFirebaseOptions have not been configured for web.',
      );
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyBfJzE5ONTtVJoDs39kJsrPNctWkvar0Tw',
    appId: '1:810942201147:android:d96ec947233c0d876c8b1e',
    messagingSenderId: '810942201147',
    projectId: 'lani-center',
    storageBucket: 'lani-center.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyDIGUoY4wr0Bd1bogHnxShbYqIXF6v9EMs',
    appId: '1:810942201147:ios:ff2da748dff1f4f26c8b1e',
    messagingSenderId: '810942201147',
    projectId: 'lani-center',
    storageBucket: 'lani-center.firebasestorage.app',
    iosBundleId: 'com.lanicenter.lanicenterSupplier',
  );
}
