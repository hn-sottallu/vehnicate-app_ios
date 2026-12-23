import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Firebase settings from the loaded .env file.
///
/// Firebase knows the Android and the iPhone app as two apps with their own
/// ID and key, and the iPhone one refuses to start with Android's.
class FirebaseEnv {
  static bool get _ios =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  static String get _apiKey =>
      _ios ? 'FIREBASE_IOS_API_KEY' : 'FIREBASE_API_KEY';
  static String get _appId => _ios ? 'FIREBASE_IOS_APP_ID' : 'FIREBASE_APP_ID';
  static const _clientId = 'FIREBASE_IOS_CLIENT_ID';

  /// Keys that must be in the .env file on this phone.
  static List<String> get requiredKeys => [
    _apiKey,
    _appId,
    'FIREBASE_MESSAGING_SENDER_ID',
    'FIREBASE_PROJECT_ID',
    if (_ios) _clientId,
  ];

  static FirebaseOptions get options => FirebaseOptions(
    apiKey: dotenv.get(_apiKey),
    appId: dotenv.get(_appId),
    messagingSenderId: dotenv.get('FIREBASE_MESSAGING_SENDER_ID'),
    projectId: dotenv.get('FIREBASE_PROJECT_ID'),
    iosClientId: googleClientId,
    iosBundleId: _ios ? 'com.vehnway.app' : null,
  );

  /// Google sign-in's client ID. Android finds its own in
  /// google-services.json.
  static String? get googleClientId => _ios ? dotenv.maybeGet(_clientId) : null;
}
