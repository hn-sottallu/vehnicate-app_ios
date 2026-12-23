import CoreLocation
import CoreMotion
import Flutter
import UIKit

/// Records motion and location for a trip and streams them to Flutter.
///
/// The iPhone counterpart of Android's VehnicateSensorManager. It sends the
/// same two kinds of records, in the same units and directions, so the server
/// can treat trips from both phones alike:
///   - "imu", 50 a second
///   - "gps", at most one a second
///
/// While a trip records, location updates are what keep the app running with
/// the screen off or another app open. They need the "location" background
/// mode in Info.plist.
final class TripSensorRecorder: NSObject, CLLocationManagerDelegate {
  private static let imuInterval = 1.0 / 50.0
  private static let gpsInterval = 1.0
  /// Fixes less sure than this (metres) are skipped...
  private static let maxFixError = 30.0
  /// ...but never for more than this many seconds in a row.
  private static let maxSkip = 3.0
  private static let chipFixFresh = 3.0
  /// iOS first hands over the last place it knew, which can be hours old.
  private static let maxFirstFixAge = 5.0
  private static let gravity = 9.80665
  private static let degreesPerRadian = 180.0 / Double.pi

  private let motionManager = CMMotionManager()
  private let locationManager = CLLocationManager()
  private let motionQueue: OperationQueue = {
    let queue = OperationQueue()
    queue.name = "com.vehnway.app.motion"
    queue.maxConcurrentOperationCount = 1
    queue.qualityOfService = .userInitiated
    return queue
  }()

  /// Called on the main thread.
  private let onData: ([String: Any]) -> Void

  private var gpsTimer: Timer?
  private var isRunning = false
  private var startedAt = Date()

  // Location state; main thread only.
  private var latest: CLLocation?
  private var lastSent: CLLocation?
  private var lastSentUptime = 0.0

  init(onData: @escaping ([String: Any]) -> Void) {
    self.onData = onData
    super.init()
  }

  var isMotionAvailable: Bool { motionManager.isDeviceMotionAvailable }

  func start() {
    guard !isRunning else { return }
    isRunning = true
    startedAt = Date()
    startMotion()
    startLocation()
  }

  func stop() {
    guard isRunning else { return }
    isRunning = false
    motionManager.stopDeviceMotionUpdates()
    gpsTimer?.invalidate()
    gpsTimer = nil
    locationManager.stopUpdatingLocation()
    locationManager.delegate = nil
    latest = nil
    lastSent = nil
    lastSentUptime = 0
  }

  // MARK: - Motion

  private func startMotion() {
    guard motionManager.isDeviceMotionAvailable else { return }
    motionManager.deviceMotionUpdateInterval = Self.imuInterval
    motionManager.startDeviceMotionUpdates(to: motionQueue) { [weak self] motion, _ in
      guard let self = self, let motion = motion else { return }
      // iOS measures in g and points the opposite way to Android: flat on a
      // table, iOS reads z = -1 and Android z = +9.8. Hence the minus signs.
      let g = -Self.gravity
      // The reading's own time, not when it was handed over: iOS can deliver
      // several at once.
      let age = ProcessInfo.processInfo.systemUptime - motion.timestamp
      let time = Date().timeIntervalSince1970 - age
      let user = motion.userAcceleration
      let down = motion.gravity
      let turn = motion.rotationRate
      let record: [String: Any] = [
        "type": "imu",
        "timestamp": Int(time * 1000),
        "ax": (down.x + user.x) * g,
        "ay": (down.y + user.y) * g,
        "az": (down.z + user.z) * g,
        "gx": turn.x * Self.degreesPerRadian,
        "gy": turn.y * Self.degreesPerRadian,
        "gz": turn.z * Self.degreesPerRadian,
        "Ax": user.x * g,
        "Ay": user.y * g,
        "Az": user.z * g,
        "sensor_timestamp_ns": Int(motion.timestamp * 1_000_000_000),
      ]
      DispatchQueue.main.async { [weak self] in
        guard let self = self, self.isRunning else { return }
        self.onData(record)
      }
    }
  }

  // MARK: - Location

  private func startLocation() {
    locationManager.delegate = self
    locationManager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
    locationManager.distanceFilter = kCLDistanceFilterNone
    locationManager.activityType = .automotiveNavigation
    // iOS would otherwise stop at a long red light and not start again.
    locationManager.pausesLocationUpdatesAutomatically = false
    locationManager.allowsBackgroundLocationUpdates = true
    locationManager.showsBackgroundLocationIndicator = true
    locationManager.startUpdatingLocation()

    let timer = Timer(timeInterval: Self.gpsInterval, repeats: true) { [weak self] _ in
      self?.emitLatestLocation()
    }
    // .common: keeps firing while the driver scrolls.
    RunLoop.main.add(timer, forMode: .common)
    gpsTimer = timer
  }

  func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    locations.forEach(offer)
  }

  func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
    // iOS keeps trying by itself; a moment without signal is normal.
    NSLog("vehnWay location: \(error.localizedDescription)")
  }

  private func offer(_ location: CLLocation) {
    guard location.horizontalAccuracy >= 0,
      location.timestamp.timeIntervalSince(startedAt) > -Self.maxFirstFixAge
    else { return }
    if let current = latest {
      let newer = location.timestamp.timeIntervalSince(current.timestamp)
      if newer <= 0 { return }
      // A rough fix without speed must not push out a good one that is only a
      // moment old.
      if current.speed >= 0, location.speed < 0, newer < Self.chipFixFresh { return }
    }
    latest = location
  }

  private func emitLatestLocation() {
    guard let location = latest else { return }
    // Sending the same fix again would put the car in one spot at two times.
    if let sent = lastSent, sent.timestamp == location.timestamp { return }

    let uptime = ProcessInfo.processInfo.systemUptime
    if location.horizontalAccuracy > Self.maxFixError,
      uptime - lastSentUptime < Self.maxSkip
    {
      return
    }

    // A negative speed or course means iOS doesn't know it. Work it out from
    // the last fix sent instead of reporting 0 km/h while moving.
    var speed = max(location.speed, 0)
    var bearing = max(location.course, 0)
    if location.speed < 0, let previous = lastSent {
      let seconds = location.timestamp.timeIntervalSince(previous.timestamp)
      if seconds >= 0.5 {
        let metres = location.distance(from: previous)
        let estimate = metres / seconds
        // Faster than ~200 km/h is a rough fix jumping, not driving.
        speed = estimate < 55 ? estimate : 0
        if metres > 5, speed > 0 {
          bearing = Self.bearing(from: previous.coordinate, to: location.coordinate)
        }
      }
    }

    lastSent = location
    lastSentUptime = uptime
    onData([
      "type": "gps",
      "timestamp": Int(Date().timeIntervalSince1970 * 1000),
      "latitude": location.coordinate.latitude,
      "longitude": location.coordinate.longitude,
      "speed": speed,
      "bearing": bearing,
    ])
  }

  static func bearing(
    from start: CLLocationCoordinate2D, to end: CLLocationCoordinate2D
  ) -> Double {
    let lat1 = start.latitude * .pi / 180
    let lat2 = end.latitude * .pi / 180
    let dLon = (end.longitude - start.longitude) * .pi / 180
    let y = sin(dLon) * cos(lat2)
    let x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(dLon)
    let degrees = atan2(y, x) * 180 / .pi
    return (degrees + 360).truncatingRemainder(dividingBy: 360)
  }
}

/// The "vehnway/sensors" channel: a trip records while Flutter listens.
final class SensorStreamHandler: NSObject, FlutterStreamHandler {
  static let channelName = "vehnway/sensors"

  private var recorder: TripSensorRecorder?
  private var finishTask: UIBackgroundTaskIdentifier = .invalid

  func onListen(
    withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink
  ) -> FlutterError? {
    let recorder = TripSensorRecorder { events($0) }
    #if !targetEnvironment(simulator)
      // The simulator has no motion sensors, but can still play back a drive's
      // locations, so only a real phone reports this.
      guard recorder.isMotionAvailable else {
        return FlutterError(
          code: "SENSOR_NOT_AVAILABLE",
          message: "Required sensors are not available on this device",
          details: nil)
      }
    #endif
    self.recorder?.stop()
    self.recorder = recorder
    recorder.start()
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    // Without location updates iOS pauses a background app within seconds. Ask
    // for the extra time it gives, so the last readings are still uploaded.
    beginFinishing()
    recorder?.stop()
    recorder = nil
    return nil
  }

  private func beginFinishing() {
    endFinishing()
    finishTask = UIApplication.shared.beginBackgroundTask(withName: "Save trip") { [weak self] in
      self?.endFinishing()
    }
    let task = finishTask
    DispatchQueue.main.asyncAfter(deadline: .now() + 25) { [weak self] in
      if self?.finishTask == task { self?.endFinishing() }
    }
  }

  private func endFinishing() {
    guard finishTask != .invalid else { return }
    UIApplication.shared.endBackgroundTask(finishTask)
    finishTask = .invalid
  }
}
