import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

@main
struct VehnwayWidgets: WidgetBundle {
  var body: some Widget {
    StartDriveWidget()
    TripLiveActivityWidget()
  }
}

private enum Brand {
  static let teal = Color(red: 42 / 255, green: 157 / 255, blue: 183 / 255)
  static let glow = Color(red: 10 / 255, green: 119 / 255, blue: 145 / 255)
  static let background = Color(red: 12 / 255, green: 11 / 255, blue: 16 / 255)
  static let live = Color(red: 116 / 255, green: 221 / 255, blue: 166 / 255)
  static let button = LinearGradient(
    colors: [
      Color(red: 27 / 255, green: 147 / 255, blue: 175 / 255),
      Color(red: 1 / 255, green: 89 / 255, blue: 115 / 255),
    ], startPoint: .topLeading, endPoint: .bottomTrailing)
}

// MARK: - Home screen widget

struct StartDriveEntry: TimelineEntry {
  let date: Date
}

/// The widget never changes, so one entry is enough.
struct StartDriveProvider: TimelineProvider {
  func placeholder(in context: Context) -> StartDriveEntry { StartDriveEntry(date: Date()) }

  func getSnapshot(in context: Context, completion: @escaping (StartDriveEntry) -> Void) {
    completion(StartDriveEntry(date: Date()))
  }

  func getTimeline(
    in context: Context, completion: @escaping (Timeline<StartDriveEntry>) -> Void
  ) {
    completion(Timeline(entries: [StartDriveEntry(date: Date())], policy: .never))
  }
}

/// One tap opens the app straight into "Start drive".
struct StartDriveWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "StartDriveWidget", provider: StartDriveProvider()) { _ in
      StartDriveView()
    }
    .configurationDisplayName("Start drive")
    .description("Start recording a drive from your home screen")
    .supportedFamilies([.systemSmall, .systemMedium])
  }
}

struct StartDriveView: View {
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Image("WidgetSymbol")
        .resizable()
        .scaledToFit()
        .frame(height: 34)
      Spacer(minLength: 0)
      HStack(alignment: .bottom) {
        Text("Start\ndrive")
          .font(.system(size: 24, design: .serif))
          .foregroundColor(.white)
          .minimumScaleFactor(0.7)
        Spacer(minLength: 4)
        Image(systemName: "play.fill")
          .font(.system(size: 22))
          .foregroundColor(.white)
          .frame(width: 54, height: 54)
          .background(Circle().fill(Brand.button))
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .widgetBackground()
    .widgetURL(URL(string: "vehnway://start-drive"))
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("Start drive")
  }
}

extension View {
  /// iOS 17 adds the margins itself and wants the background set apart.
  @ViewBuilder
  fileprivate func widgetBackground() -> some View {
    let background = ZStack {
      Brand.background
      RadialGradient(
        colors: [Brand.glow.opacity(0.4), Brand.glow.opacity(0)],
        center: .bottomTrailing, startRadius: 0, endRadius: 190)
    }
    if #available(iOS 17.0, *) {
      containerBackground(for: .widget) { background }
    } else {
      padding(16).background(background)
    }
  }
}

// MARK: - Live Activity

/// The running trip on the lock screen and in the Dynamic Island. Takes the
/// place of Android's floating window and "Trip is recording" notification.
struct TripLiveActivityWidget: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: TripActivityAttributes.self) { context in
      TripLockScreenView(startedAt: context.attributes.startedAt, state: context.state)
        .activityBackgroundTint(Brand.background)
        .activitySystemActionForegroundColor(.white)
    } dynamicIsland: { context in
      DynamicIsland {
        DynamicIslandExpandedRegion(.leading) {
          TripNumber(value: distance(context.state), unit: "km")
        }
        DynamicIslandExpandedRegion(.trailing) {
          TripNumber(value: speed(context.state), unit: "km/h")
        }
        DynamicIslandExpandedRegion(.center) {
          TripClock(startedAt: context.attributes.startedAt, state: context.state)
            .font(.title2.monospacedDigit())
            .multilineTextAlignment(.center)
        }
        DynamicIslandExpandedRegion(.bottom) {
          EndTripButton(state: context.state)
        }
      } compactLeading: {
        Image(systemName: "car.fill").foregroundColor(Brand.teal)
      } compactTrailing: {
        TripClock(startedAt: context.attributes.startedAt, state: context.state)
          .font(.caption.monospacedDigit())
          .multilineTextAlignment(.trailing)
          .frame(maxWidth: 56)
      } minimal: {
        Image(systemName: "car.fill").foregroundColor(Brand.teal)
      }
      .keylineTint(Brand.teal)
    }
  }
}

private func distance(_ state: TripActivityAttributes.ContentState) -> String {
  String(format: "%.1f", state.distanceKm)
}

private func speed(_ state: TripActivityAttributes.ContentState) -> String {
  state.speedKmh.map { String(format: "%.0f", $0) } ?? "–"
}

struct TripLockScreenView: View {
  let startedAt: Date
  let state: TripActivityAttributes.ContentState

  var body: some View {
    VStack(spacing: 12) {
      HStack {
        Circle()
          .fill(state.endedAt == nil ? Brand.live : Color.gray)
          .frame(width: 8, height: 8)
        Text(state.endedAt == nil ? "Trip is recording" : "Trip ended")
          .font(.subheadline.weight(.semibold))
        Spacer()
        TripClock(startedAt: startedAt, state: state)
          .font(.title3.monospacedDigit())
          .multilineTextAlignment(.trailing)
          .frame(maxWidth: 110, alignment: .trailing)
      }
      HStack(alignment: .center) {
        TripNumber(value: distance(state), unit: "km")
        if state.endedAt == nil {
          TripNumber(value: speed(state), unit: "km/h").padding(.leading, 16)
        }
        Spacer()
        EndTripButton(state: state)
      }
    }
    .foregroundColor(.white)
    .padding(16)
  }
}

/// Counts up by itself; no updates needed.
struct TripClock: View {
  let startedAt: Date
  let state: TripActivityAttributes.ContentState

  var body: some View {
    if let end = state.endedAt {
      let total = max(0, Int(end.timeIntervalSince(startedAt)))
      Text(
        total >= 3600
          ? String(format: "%d:%02d:%02d", total / 3600, total / 60 % 60, total % 60)
          : String(format: "%d:%02d", total / 60, total % 60))
    } else {
      Text(startedAt, style: .timer)
    }
  }
}

struct TripNumber: View {
  let value: String
  let unit: String

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 3) {
      Text(value).font(.title2.weight(.semibold).monospacedDigit())
      Text(unit).font(.caption).foregroundColor(.secondary)
    }
  }
}

/// Buttons work here from iOS 17. Before that, a tap opens the app, where the
/// trip can be ended.
struct EndTripButton: View {
  let state: TripActivityAttributes.ContentState

  var body: some View {
    if state.endedAt == nil {
      if #available(iOS 17.0, *) {
        Button(intent: EndTripIntent()) {
          Label("End trip", systemImage: "stop.fill")
            .font(.subheadline.weight(.semibold))
        }
        .tint(Brand.teal)
      } else {
        Text("Tap to open").font(.caption).foregroundColor(.secondary)
      }
    }
  }
}
