import Flutter
import UIKit
import workmanager_apple

@main
@objc class AppDelegate: FlutterAppDelegate {
  /// Same name as TripReadyService's task and Info.plist's permitted list.
  private static let tripReadyTask = "vehnway_trip_ready_check"

  private var tripBridge: TripBridge?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // The "your drive is ready" check runs in its own Flutter engine, which
    // needs the plugins too.
    WorkmanagerPlugin.setPluginRegistrantCallback { registry in
      GeneratedPluginRegistrant.register(with: registry)
    }
    // iOS only accepts this before launch finishes, so not from Dart.
    WorkmanagerPlugin.registerPeriodicTask(
      withIdentifier: Self.tripReadyTask,
      earliestBeginInSeconds: NSNumber(value: 15 * 60))

    GeneratedPluginRegistrant.register(with: self)

    if let messenger = registrar(forPlugin: "VehnwayTrip")?.messenger() {
      FlutterEventChannel(name: SensorStreamHandler.channelName, binaryMessenger: messenger)
        .setStreamHandler(SensorStreamHandler())
      tripBridge = TripBridge(messenger: messenger)
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  override func application(
    _ app: UIApplication,
    open url: URL,
    options: [UIApplication.OpenURLOptionsKey: Any] = [:]
  ) -> Bool {
    if tripBridge?.open(url) == true { return true }
    // Google sign-in comes back through here.
    return super.application(app, open: url, options: options)
  }
}
