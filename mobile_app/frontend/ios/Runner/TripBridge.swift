import ActivityKit
import Flutter
import UIKit

/// Connects Flutter to the parts of a trip that live outside the app's window:
/// the Live Activity (lock screen and Dynamic Island) and the home screen
/// widget. Uses the same channels as Android's MainActivity.
final class TripBridge: NSObject {
  static let startDriveURL = "vehnway://start-drive"

  private let widgetChannel: FlutterMethodChannel
  private let tripChannel: FlutterMethodChannel

  /// Set when the widget opened the app; Dart consumes it once.
  private var startDrivePending = false

  init(messenger: FlutterBinaryMessenger) {
    widgetChannel = FlutterMethodChannel(name: "vehnway/widget", binaryMessenger: messenger)
    tripChannel = FlutterMethodChannel(name: "vehnway/pip", binaryMessenger: messenger)
    super.init()

    widgetChannel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "consumeStartDrive":
        result(self?.startDrivePending ?? false)
        self?.startDrivePending = false
      case "requestPin":
        // iOS doesn't let an app add its own widget; the app explains how.
        result(false)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    tripChannel.setMethodCallHandler { call, result in
      switch call.method {
      case "setTripActive":
        if #available(iOS 16.2, *) {
          if call.arguments as? Bool == true {
            TripLiveActivity.shared.start()
          } else {
            TripLiveActivity.shared.end()
          }
        }
        result(nil)
      case "updateTrip":
        if #available(iOS 16.2, *), let trip = call.arguments as? [String: Any] {
          TripLiveActivity.shared.update(
            distanceKm: (trip["km"] as? NSNumber)?.doubleValue ?? 0,
            speedKmh: (trip["kmh"] as? NSNumber)?.doubleValue)
        }
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    NotificationCenter.default.addObserver(
      self, selector: #selector(endTrip), name: .vehnwayEndTrip, object: nil)

    // The recorder lives in the app. If the app was closed during a trip,
    // nothing records any more, so don't keep showing that it does.
    if #available(iOS 16.2, *) { TripLiveActivity.shared.removeLeftovers() }
  }

  /// Returns whether the link was the widget's.
  func open(_ url: URL) -> Bool {
    guard url.absoluteString == Self.startDriveURL else { return false }
    startDrivePending = true
    widgetChannel.invokeMethod("startDrive", arguments: nil)
    return true
  }

  @objc private func endTrip() {
    tripChannel.invokeMethod("endTrip", arguments: nil)
  }
}

@available(iOS 16.2, *)
final class TripLiveActivity {
  static let shared = TripLiveActivity()

  private var activity: Activity<TripActivityAttributes>?
  private var state = TripActivityAttributes.ContentState(distanceKm: 0, speedKmh: nil, endedAt: nil)

  func start() {
    // The driver can turn Live Activities off; the trip records all the same.
    guard ActivityAuthorizationInfo().areActivitiesEnabled, activity == nil else { return }
    state = .init(distanceKm: 0, speedKmh: nil, endedAt: nil)
    do {
      activity = try Activity.request(
        attributes: TripActivityAttributes(startedAt: Date()),
        content: .init(state: state, staleDate: nil))
    } catch {
      NSLog("vehnWay Live Activity not started: \(error.localizedDescription)")
    }
  }

  func update(distanceKm: Double, speedKmh: Double?) {
    guard let activity = activity else { return }
    state.distanceKm = distanceKm
    state.speedKmh = speedKmh
    let content = ActivityContent(state: state, staleDate: Date().addingTimeInterval(300))
    Task { await activity.update(content) }
  }

  func end() {
    guard let activity = activity else { return }
    self.activity = nil
    state.endedAt = Date()
    state.speedKmh = nil
    let content = ActivityContent(state: state, staleDate: nil)
    Task {
      await activity.end(content, dismissalPolicy: .after(Date().addingTimeInterval(60)))
    }
  }

  func removeLeftovers() {
    let leftovers = Activity<TripActivityAttributes>.activities
    Task {
      for old in leftovers { await old.end(nil, dismissalPolicy: .immediate) }
    }
  }
}
