// File cấu hình Firebase đa nền tảng (Firebase Options)
// Được thiết kế chuẩn FlutterFire cho Web, Android, iOS.

import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'constants/api_constants.dart';

/// Cung cấp cấu hình Firebase phù hợp cho từng nền tảng (Web, Android, iOS)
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
      default:
        return web;
    }
  }

  // ==========================================================================
  // 1. CẤU HÌNH FIREBASE BẢN WEB
  // ==========================================================================
  static const FirebaseOptions web = FirebaseOptions(
    apiKey: ApiConstants.firebaseApiKey,
    appId: '1:101207973057:android:5e73cebea2dda1c3514840',
    messagingSenderId: '101207973057',
    projectId: 'smarthealth-3c5d9',
    authDomain: 'smarthealth-3c5d9.firebaseapp.com',
    storageBucket: 'smarthealth-3c5d9.firebasestorage.app',
  );

  // ==========================================================================
  // 2. CẤU HÌNH FIREBASE ANDROID
  // ==========================================================================
  static const FirebaseOptions android = FirebaseOptions(
    apiKey: ApiConstants.firebaseApiKey,
    appId: '1:101207973057:android:5e73cebea2dda1c3514840',
    messagingSenderId: '101207973057',
    projectId: 'smarthealth-3c5d9',
    storageBucket: 'smarthealth-3c5d9.firebasestorage.app',
  );

  // ==========================================================================
  // 3. CẤU HÌNH FIREBASE IOS
  // ==========================================================================
  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: ApiConstants.firebaseApiKey,
    appId: '1:101207973057:ios:smarthealth',
    messagingSenderId: '101207973057',
    projectId: 'smarthealth-3c5d9',
    storageBucket: 'smarthealth-3c5d9.firebasestorage.app',
    iosBundleId: 'com.example.smartHealth',
  );
}

