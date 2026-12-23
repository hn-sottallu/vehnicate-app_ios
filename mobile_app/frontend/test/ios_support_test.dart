import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vehnway/services/app_update_service.dart';
import 'package:vehnway/services/firebase_env.dart';
import 'package:vehnway/services/foreground_collection_service.dart';
import 'package:vehnway/services/pip_service.dart';
import 'package:vehnway/services/start_drive_widget.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() => debugDefaultTargetPlatformOverride = null);

  setUpAll(() {
    dotenv.testLoad(
      fileInput: '''
FIREBASE_API_KEY=android-key
FIREBASE_APP_ID=1:1:android:1
FIREBASE_IOS_API_KEY=ios-key
FIREBASE_IOS_APP_ID=1:1:ios:1
FIREBASE_IOS_CLIENT_ID=ios-client
FIREBASE_MESSAGING_SENDER_ID=1
FIREBASE_PROJECT_ID=project
''',
    );
  });

  test('each phone gets its own Firebase app', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(FirebaseEnv.options.appId, '1:1:ios:1');
    expect(FirebaseEnv.options.apiKey, 'ios-key');
    expect(FirebaseEnv.googleClientId, 'ios-client');

    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(FirebaseEnv.options.appId, '1:1:android:1');
    expect(FirebaseEnv.options.apiKey, 'android-key');
    expect(FirebaseEnv.googleClientId, isNull);
    expect(FirebaseEnv.requiredKeys, isNot(contains('FIREBASE_IOS_APP_ID')));
  });

  test('a trip on iPhone needs no Android service', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(await ForegroundCollectionService.start(), isTrue);
    await ForegroundCollectionService.stop();
  });

  test('the Live Activity gets the trip, and End trip comes back', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    const channel = MethodChannel('vehnway/pip');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });

    await PipService.setTripActive(true);
    await PipService.updateTrip(km: 1.5, kmh: 40);
    await PipService.updateTrip(km: 1.6, kmh: 41); // too soon
    expect(calls.map((c) => c.method), ['setTripActive', 'updateTrip']);
    expect(calls.last.arguments, {'km': 1.5, 'kmh': 40.0});

    var ended = false;
    PipService.onEndTrip = () => ended = true;
    await messenger.handlePlatformMessage(
      channel.name,
      const StandardMethodCodec().encodeMethodCall(const MethodCall('endTrip')),
      (_) {},
    );
    expect(ended, isTrue);
    PipService.onEndTrip = null;
    messenger.setMockMethodCallHandler(channel, null);
  });

  test('the widget is offered on iPhone, with its own steps', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(StartDriveWidget.isSupported, isTrue);
    expect(StartDriveWidget.manualSteps, contains('Add Widget'));
  });

  test('versions compare by number', () {
    expect(AppUpdateService.isNewer('1.10.0', '1.9.9'), isTrue);
    expect(AppUpdateService.isNewer('1.1', '1.1.0'), isFalse);
    expect(AppUpdateService.isNewer('1.0.9', '1.1.0'), isFalse);
    expect(AppUpdateService.isNewer('2', '1.9'), isTrue);
  });
}
