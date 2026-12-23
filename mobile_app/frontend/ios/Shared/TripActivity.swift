import ActivityKit
import AppIntents
import Foundation

// Part of both the app and the widget extension.

/// What the Live Activity of a running trip shows.
@available(iOS 16.1, *)
struct TripActivityAttributes: ActivityAttributes {
  struct ContentState: Codable, Hashable {
    var distanceKm: Double
    /// Nil until the first location arrives.
    var speedKmh: Double?
    /// Set once the trip is over.
    var endedAt: Date?
  }

  var startedAt: Date
}

extension Notification.Name {
  static let vehnwayEndTrip = Notification.Name("com.vehnway.app.endTrip")
}

/// "End trip" on the Live Activity. iOS runs it inside the app.
@available(iOS 17.0, *)
struct EndTripIntent: LiveActivityIntent {
  static var title: LocalizedStringResource = "End trip"
  static var description = IntentDescription("End and save the trip")
  static var isDiscoverable: Bool = false

  func perform() async throws -> some IntentResult {
    await MainActor.run {
      NotificationCenter.default.post(name: .vehnwayEndTrip, object: nil)
    }
    return .result()
  }
}
