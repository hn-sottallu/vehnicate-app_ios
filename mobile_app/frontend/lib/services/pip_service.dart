import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:vehnway/utils/app_logger.dart';

/// The small floating window shown while a trip (without camera) records and
/// the user leaves the app. Android draws the window; [inPip] tells the app to
/// show its compact trip view inside it.
///
/// iPhones don't allow such a window. There the same calls run a Live Activity
/// on the lock screen and in the Dynamic Island, and [inPip] stays false.
class PipService {
  static const _channel = MethodChannel('vehnway/pip');
  static final ValueNotifier<bool> inPip = ValueNotifier(false);

  /// Called when End trip is pressed on the floating window.
  static VoidCallback? onEndTrip;

  static bool _ready = false;

  static bool get _supported =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  static const _updateEvery = Duration(seconds: 5);
  static DateTime _lastUpdate = DateTime.fromMillisecondsSinceEpoch(0);

  static void _init() {
    if (_ready) return;
    _ready = true;
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'pipChanged':
          inPip.value = call.arguments == true;
        case 'endTrip':
          onEndTrip?.call();
      }
    });
  }

  /// Lets leaving the app shrink it into the floating window, or stops that.
  static Future<void> setTripActive(bool active) async {
    if (!_supported) return;
    _init();
    try {
      await _channel.invokeMethod('setTripActive', active);
    } catch (e) {
      AppLogger.warning('Floating window not available: $e');
    }
  }

  /// Sends the trip's numbers to the Live Activity, at most every 5 seconds.
  /// Android's window draws them itself.
  static Future<void> updateTrip({required double km, double? kmh}) async {
    if (defaultTargetPlatform != TargetPlatform.iOS) return;
    final now = DateTime.now();
    if (now.difference(_lastUpdate) < _updateEvery) return;
    _lastUpdate = now;
    try {
      await _channel.invokeMethod('updateTrip', {'km': km, 'kmh': kmh});
    } catch (e) {
      AppLogger.warning('Live Activity not updated: $e');
    }
  }

  /// Listens for the window changing size from the start.
  static void ensureListening() {
    if (_supported) _init();
  }
}
