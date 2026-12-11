import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) return web;
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      default:
        throw UnsupportedError(
          'The admin panel supports Android, iOS and web.',
        );
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyB8nUUbcbx7IbHL8hSWgi8dhd_JW_XP0J0',
    authDomain: 'farmriding-driver.firebaseapp.com',
    databaseURL: 'https://farmriding-driver-default-rtdb.firebaseio.com',
    projectId: 'farmriding-driver',
    storageBucket: 'farmriding-driver.firebasestorage.app',
    messagingSenderId: '785003350510',
    appId: '1:785003350510:web:a4bd3e81b79640527c26ff',
    measurementId: 'G-9SKDSZCDHM',
  );

  // Android: copy "current_key" from google-services.json into apiKey.
  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyB3_wiWx3xIMaVYgx4AipeEilFmwjy2HSA',
    appId: '1:785003350510:android:eec58626a4c7ff687c26ff',
    messagingSenderId: '785003350510',
    projectId: 'farmriding-driver',
    storageBucket: 'farmriding-driver.firebasestorage.app',
  );

  // iOS: copy API_KEY and GOOGLE_APP_ID from GoogleService-Info.plist.
  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'PASTE_IOS_API_KEY',
    appId: 'PASTE_IOS_APP_ID',
    messagingSenderId: '785003350510',
    projectId: 'farmriding-driver',
    storageBucket: 'farmriding-driver.firebasestorage.app',
    iosBundleId: 'com.wyl.appp.wylAdmin',
  );
}