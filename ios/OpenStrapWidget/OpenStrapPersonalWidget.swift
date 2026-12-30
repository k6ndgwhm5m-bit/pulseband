//
//  OpenStrapPersonalWidget.swift
//  OpenStrapWidget
//
//  "My numbers": the widget the person sets up themself. Hold it, Edit Widget,
//  then pick the numbers, the colour and a title. Every number arrives resolved
//  from Dart (`WidgetService.push`), the same rings the other widgets read;
//  nothing here decides what a reading means.
//

import AppIntents
import SwiftUI
import WidgetKit

// MARK: - What can be chosen

enum PersonalMetric: String, AppEnum {
  case steps, recovery, strain, sleep, restingHR, hrv

  static var typeDisplayRepresentation: TypeDisplayRepresentation = "Number"
  static var caseDisplayRepresentations: [PersonalMetric: DisplayRepresentation] = [
    .steps: "Steps",
    .recovery: "Recovery",
    .strain: "Strain",
    .sleep: "Sleep",
    .restingHR: "Resting HR",
    .hrv: "HRV",
  ]

  var label: String {
    switch self {
    case .steps: return String(localized: "Steps")
    case .recovery: return String(localized: "Recovery")
    case .strain: return String(localized: "Strain")
    case .sleep: return String(localized: "Sleep")
    case .restingHR: return String(localized: "Resting HR")
    case .hrv: return "HRV"
    }
  }

  var symbol: String {
    switch self {
    case .steps: return "figure.walk"
    case .recovery: return "bolt.heart"
    case .strain: return "flame"
    case .sleep: return "moon.fill"
    case .restingHR: return "heart"
    case .hrv: return "waveform.path.ecg"
    }
  }
}

enum PersonalColor: String, AppEnum {
  case automatic, red, orange, green, blue, purple, pink

  static var typeDisplayRepresentation: TypeDisplayRepresentation = "Color"
  static var caseDisplayRepresentations: [PersonalColor: DisplayRepresentation] = [
    .automatic: "Automatic",
    .red: "Red",
    .orange: "Orange",
    .green: "Green",
    .blue: "Blue",
    .purple: "Purple",
    .pink: "Pink",
  ]

  /// nil = each number keeps the colour it has in the app.
  var color: Color? {
    switch self {
    case .automatic: return nil
    case .red: return .red
    case .orange: return .orange
    case .green: return .green
    case .blue: return .blue
    case .purple: return .purple
    case .pink: return .pink
    }
  }
}

struct PersonalWidgetIntent: WidgetConfigurationIntent {
  static var title: LocalizedStringResource = "My numbers"
  static var description = IntentDescription("Pick the numbers, the color and a title.")

  @Parameter(title: "First number", default: .steps)
  var first: PersonalMetric

  @Parameter(title: "Second number", default: .recovery)
  var second: PersonalMetric

  @Parameter(title: "Third number", default: .sleep)
  var third: PersonalMetric

  @Parameter(title: "Color", default: .automatic)
  var color: PersonalColor

  @Parameter(title: "Title")
  var heading: String?

  init() {}
}

// MARK: - Entry

struct PersonalEntry: TimelineEntry {
  let date: Date
  let snap: SW.Snapshot
  let vitals: SW.Vitals
  let steps: SW.RingData
  let buddy: String
  let coachLine: String
  let config: PersonalWidgetIntent

  var fresh: Bool { SW.fresh(snap, at: date) }

  /// The numbers chosen, each once.
  var metrics: [PersonalMetric] {
    var out: [PersonalMetric] = []
    for m in [config.first, config.second, config.third] where !out.contains(m) {
      out.append(m)
    }
    return out
  }

  var title: String {
    (config.heading ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
  }

  /// False once the day the snapshot was written on is over.
  private var sameDay: Bool {
    snap.updatedAt <= 0 || Calendar.current.isDate(
      Date(timeIntervalSince1970: Double(snap.updatedAt)), inSameDayAs: date)
  }

  /// The buddy's line for today, or "" when there is none.
  var line: String {
    guard sameDay, !coachLine.isEmpty else { return "" }
    return buddy.isEmpty ? coachLine : "\(buddy): \(coachLine)"
  }

  func data(_ m: PersonalMetric) -> SW.RingData {
    let r: SW.RingData
    switch m {
    case .steps: r = steps
    case .recovery: r = snap.recovery
    case .strain: r = snap.strain
    case .sleep: r = snap.sleep
    case .restingHR: r = vitals.rhr
    case .hrv: r = vitals.hrv
    }
    // Steps and strain are the day's own totals: yesterday's end at midnight.
    let over = !sameDay && (m == .steps || m == .strain)
    guard over || r.value.isEmpty else { return r }
    return SW.RingData(state: 2, value: String(localized: "No data yet"),
                       sub: "", why: "", frac: -1)
  }

  func accent(_ m: PersonalMetric) -> Color {
    if let c = config.color.color { return c }
    let p = SW.pal
    switch m {
    case .steps: return p.good
    case .recovery: return SW.tierColor(snap.tier, p)
    case .strain: return p.move
    case .sleep: return p.sleep
    case .restingHR: return p.bad
    case .hrv: return p.good
    }
  }

  static func read(_ config: PersonalWidgetIntent) -> PersonalEntry {
    let d = UserDefaults(suiteName: SW.appGroup)
    return PersonalEntry(
      date: Date(), snap: SW.read(), vitals: SW.readVitals(), steps: SW.ring(d, "steps"),
      buddy: d?.string(forKey: "buddy_name") ?? "",
      coachLine: d?.string(forKey: "coach_line") ?? "", config: config)
  }

  func at(_ date: Date) -> PersonalEntry {
    PersonalEntry(date: date, snap: snap, vitals: vitals, steps: steps, buddy: buddy,
                  coachLine: coachLine, config: config)
  }

  /// Sample numbers, for the widget gallery only.
  static func sample(_ config: PersonalWidgetIntent) -> PersonalEntry {
    PersonalEntry(
      date: Date(), snap: .placeholder, vitals: .placeholder,
      steps: SW.RingData(state: 0, value: "6,240", sub: "of 10,000", why: "", frac: 0.624),
      buddy: "", coachLine: "", config: config)
  }
}

// MARK: - Provider

struct PersonalProvider: AppIntentTimelineProvider {
  func placeholder(in context: Context) -> PersonalEntry { .sample(PersonalWidgetIntent()) }

  func snapshot(for configuration: PersonalWidgetIntent, in context: Context) async
    -> PersonalEntry {
    context.isPreview ? .sample(configuration) : .read(configuration)
  }

  func timeline(for configuration: PersonalWidgetIntent, in context: Context) async
    -> Timeline<PersonalEntry> {
    let now = PersonalEntry.read(configuration)
    return SW.timeline(now.snap, now.date) { now.at($0) }
  }
}

// MARK: - Views

private struct PersonalTitle: View {
  let text: String
  var body: some View {
    if !text.isEmpty {
      Text(text).font(.system(size: 13, weight: .bold)).foregroundStyle(SW.pal.ink)
        .lineLimit(1)
    }
  }
}

/// The first number large; the other two under it.
private struct PersonalSmall: View {
  let entry: PersonalEntry

  var body: some View {
    let shown = entry.metrics
    let main = shown[0]
    VStack(alignment: .leading, spacing: 8) {
      PersonalTitle(text: entry.title)
      HStack(spacing: 10) {
        SW.Dial(r: entry.data(main), symbol: main.symbol, accent: entry.accent(main),
                size: 44, line: 6)
        SW.RingText(label: main.label, r: entry.data(main), accent: entry.accent(main),
                    align: .leading, valueSize: 20)
      }
      ForEach(Array(shown.dropFirst()), id: \.self) { m in
        HStack(spacing: 6) {
          Image(systemName: m.symbol).font(.system(size: 11)).foregroundStyle(entry.accent(m))
          Text(entry.data(m).value).font(.system(size: 13, weight: .semibold))
            .foregroundStyle(SW.pal.ink)
          Spacer(minLength: 0)
        }
        .lineLimit(1).minimumScaleFactor(0.7)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(m.label) \(entry.data(m).value)"))
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    .padding(12)
  }
}

private struct PersonalMedium: View {
  let entry: PersonalEntry

  var body: some View {
    VStack(spacing: 6) {
      PersonalTitle(text: entry.title).frame(maxWidth: .infinity, alignment: .leading)
      HStack(alignment: .top, spacing: 4) {
        ForEach(entry.metrics, id: \.self) { m in
          VStack(spacing: 4) {
            SW.Dial(r: entry.data(m), symbol: m.symbol, accent: entry.accent(m),
                    size: 44, line: 6)
            SW.RingText(label: m.label, r: entry.data(m), accent: entry.accent(m),
                        valueSize: 18)
          }
          .frame(maxWidth: .infinity)
        }
      }
      if !entry.line.isEmpty {
        Text(entry.line).font(.system(size: 11)).foregroundStyle(SW.pal.ink2)
          .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
      }
    }
    .padding(12)
  }
}

private struct PersonalCircular: View {
  let entry: PersonalEntry

  var body: some View {
    let m = entry.metrics[0]
    let r = entry.data(m)
    ZStack {
      if r.frac > 0 {
        Circle().stroke(.secondary.opacity(0.3), lineWidth: 4).padding(2)
        Circle().trim(from: 0, to: min(r.frac, 1))
          .stroke(.primary, style: StrokeStyle(lineWidth: 4, lineCap: .round))
          .rotationEffect(.degrees(-90)).padding(2)
      }
      VStack(spacing: 0) {
        Image(systemName: m.symbol).font(.system(size: 12)).widgetAccentable()
        if r.measured {
          Text(r.value).font(.system(size: 12, weight: .semibold))
            .minimumScaleFactor(0.5).lineLimit(1).padding(.horizontal, 7)
        }
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text(verbatim: "\(m.label) \(r.value)"))
  }
}

private struct PersonalRectangular: View {
  let entry: PersonalEntry

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      ForEach(entry.metrics, id: \.self) { m in
        Label {
          Text(verbatim: "\(m.label) \(entry.data(m).value)")
        } icon: {
          Image(systemName: m.symbol)
        }
        .font(.system(size: 13, weight: .semibold))
        .lineLimit(1).minimumScaleFactor(0.7)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

struct PersonalWidgetView: View {
  @Environment(\.widgetFamily) var family
  let entry: PersonalEntry

  var body: some View { content.strapBackground(family) }

  @ViewBuilder private var content: some View {
    if !entry.fresh {
      SW.NoData()
    } else {
      switch family {
      case .systemMedium: PersonalMedium(entry: entry)
      case .accessoryCircular: PersonalCircular(entry: entry)
      case .accessoryRectangular: PersonalRectangular(entry: entry)
      case .accessoryInline:
        Text(verbatim: "\(entry.metrics[0].label) \(entry.data(entry.metrics[0]).value)")
      default: PersonalSmall(entry: entry)
      }
    }
  }
}

// MARK: - Widget

struct OpenStrapPersonalWidget: Widget {
  let kind: String = "OpenStrapPersonalWidget"

  var body: some WidgetConfiguration {
    AppIntentConfiguration(kind: kind, intent: PersonalWidgetIntent.self,
                           provider: PersonalProvider()) { entry in
      PersonalWidgetView(entry: entry)
    }
    .configurationDisplayName(String(localized: "My numbers"))
    .description(String(localized: "Pick your own numbers, color and title."))
    .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular,
                        .accessoryRectangular, .accessoryInline])
  }
}
