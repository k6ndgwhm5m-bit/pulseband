// OpenStrap App Intents — Siri / Shortcuts / Spotlight / Ultra Action Button.
//
// Add to the Runner (iOS app) target. These read the phone's App Group snapshot
// (the same keys WidgetService writes) and answer spoken/dialog queries. Because
// they're AppShortcuts, they work with zero user setup: "Hey Siri, OpenStrap
// recovery". The Apple Watch Ultra's Action Button can be bound to any of these
// via Settings ▸ Action Button ▸ Shortcut.

import AppIntents
import Foundation
import Security

// MARK: - Shared reader

enum OpenStrapShared {
  /// The App Group shared with the widgets, as this copy was signed. Same steps
  /// as `AppGroup` in ios/OpenStrapWidget/AppGroup.swift; keep the two alike.
  static let appGroup: String = resolve()

  private static func resolve() -> String {
    let configured = Bundle.main.object(forInfoDictionaryKey: "OpenStrapAppGroupIdentifier")
      as? String ?? "group.com.example.openstrap"
    let signed = (Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String] ?? [])
      + profileGroups()
    // One derived from our own id first; sorted, so both sides pick the same.
    let own = signed.filter { $0.contains(configured) }.sorted()
    let candidates = [configured] + own + signed.sorted()
    return candidates.first {
      FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) != nil
    } ?? configured
  }

  /// The groups in the provisioning profile this bundle was signed with.
  private static func profileGroups(_ bundle: Bundle = .main) -> [String] {
    profileRights(bundle)["com.apple.security.application-groups"] as? [String] ?? []
  }

  private static func profileRights(_ bundle: Bundle = .main) -> [String: Any] {
    guard let url = bundle.url(forResource: "embedded", withExtension: "mobileprovision"),
          let data = try? Data(contentsOf: url),
          let start = data.range(of: Data("<?xml".utf8)),
          let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex),
          let plist = try? PropertyListSerialization.propertyList(
            from: data.subdata(in: start.lowerBound..<end.upperBound), options: [], format: nil),
          let root = plist as? [String: Any],
          let rights = root["Entitlements"] as? [String: Any]
    else { return [:] }
    return rights
  }

  static func defaults() -> UserDefaults? { UserDefaults(suiteName: appGroup) }

  /// Whether the widgets came with this install, and whether they can read what
  /// the app writes. A sideloading tool can drop the extension, or sign the two
  /// sides without a shared App Group; both leave the widgets missing or empty
  /// with nothing on screen to say why.
  static func widgetStatus() -> (installed: Bool, shared: Bool) {
    let s = groupStatus()
    return (s.installed, s.shared || (s.installed && widgetsReadKeychain()))
  }

  /// [widgetStatus] by the App Group alone.
  private static func groupStatus() -> (installed: Bool, shared: Bool) {
    let files = Bundle.main.builtInPlugInsURL.flatMap {
      try? FileManager.default.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil)
    } ?? []
    let widget = files.filter { $0.pathExtension == "appex" }
      .compactMap { Bundle(url: $0) }
      .first {
        ($0.object(forInfoDictionaryKey: "NSExtension") as? [String: Any])?[
          "NSExtensionPointIdentifier"] as? String == "com.apple.widgetkit-extension"
      }
    guard let widget else { return (false, false) }
    guard FileManager.default.containerURL(
      forSecurityApplicationGroupIdentifier: appGroup) != nil else { return (true, false) }
    // No profile inside the widget says nothing either way.
    let profile = widget.url(forResource: "embedded", withExtension: "mobileprovision")
    return (true, profile == nil || profileGroups(widget).contains(appGroup))
  }

  // MARK: - The keychain copy

  /// What the widgets show, kept in the keychain for the installs where the
  /// App Group does not reach them. A free Apple ID signs every one of its apps
  /// into the same keychain group, so the two sides still meet there.
  /// Kept only while it is needed: a phone whose App Group works has none.
  /// Read by `AppGroup.defaults` in ios/OpenStrapWidget/AppGroup.swift.
  static func share(_ values: [String: Any]) {
    let status = groupStatus()
    guard status.installed, !status.shared else {
      for group in keychainGroups() {
        for account in ["values", "read-by"] {
          SecItemDelete(keychainQuery(account, group) as CFDictionary)
        }
      }
      return
    }
    // Battery, theme and today's numbers are written at different times.
    let old = keychainRead("values").flatMap {
      (try? PropertyListSerialization.propertyList(from: $0, options: [], format: nil))
        as? [String: Any]
    } ?? [:]
    let all = old.merging(values.filter { !($0.value is NSNull) }) { $1 }
    guard let data = try? PropertyListSerialization.data(
      fromPropertyList: all, format: .binary, options: 0) else { return }
    keychainWrite("values", data)
  }

  /// Whether a widget of this very install has read that copy.
  private static func widgetsReadKeychain() -> Bool {
    let install = Bundle.main.bundleURL.deletingLastPathComponent().lastPathComponent
    return keychainRead("read-by") == Data(install.utf8)
  }

  private static let keychainService = "pulseband.widgets"

  /// Every keychain group this copy might share with the other side: the one
  /// iOS uses when none is named (nil), then those its profile lists.
  private static func keychainGroups() -> [String?] {
    let listed = profileRights()["keychain-access-groups"] as? [String] ?? []
    return [nil] + listed.map { Optional($0) }
  }

  private static func keychainQuery(_ account: String, _ group: String?) -> [String: Any] {
    var q: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: keychainService,
      kSecAttrAccount as String: account,
    ]
    if let group { q[kSecAttrAccessGroup as String] = group }
    return q
  }

  private static func keychainRead(_ account: String) -> Data? {
    for group in keychainGroups() {
      var q = keychainQuery(account, group)
      q[kSecReturnData as String] = true
      q[kSecMatchLimit as String] = kSecMatchLimitOne
      var found: CFTypeRef?
      if SecItemCopyMatching(q as CFDictionary, &found) == errSecSuccess,
         let data = found as? Data { return data }
    }
    return nil
  }

  /// Best effort in each group: one this copy may not use refuses the write.
  private static func keychainWrite(_ account: String, _ data: Data) {
    for group in keychainGroups() {
      let q = keychainQuery(account, group)
      let new: [String: Any] = [
        kSecValueData as String: data,
        // Widgets redraw while the phone is locked. Never leaves this phone.
        kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
      ]
      if SecItemUpdate(q as CFDictionary, new as CFDictionary) == errSecItemNotFound {
        SecItemAdd(q.merging(new) { $1 } as CFDictionary, nil)
      }
    }
  }

  /// `has_data` is the phone saying the snapshot is non-empty and describes a
  /// recent day — but it is a bool frozen when the phone last pushed, so on a
  /// phone that stopped syncing it stays true forever. Siri answers in the
  /// present tense, so it ages `updated_at` here, at answer time.
  ///
  /// Same 26 h and same reasoning as `kStaleAfter` in
  /// ios/OpenStrapWidget/OpenStrapWidget.swift and WatchMetrics.swift —
  /// separate build targets, so it cannot be one declaration.
  static let staleAfter: TimeInterval = 26 * 3600

  static var hasData: Bool {
    guard defaults()?.bool(forKey: "has_data") ?? false else { return false }
    let at = defaults()?.object(forKey: "updated_at") as? Int ?? 0
    // An unknown timestamp is not a claim of staleness.
    return at <= 0 || Date().timeIntervalSince1970 - Double(at) < staleAfter
  }
  static var readiness: Int { defaults()?.object(forKey: "readiness") as? Int ?? -1 }
  /// The phone's own band label, published as `readiness_band` (thresholds:
  /// `readinessBand` in lib/ui2/screens/home_screen.dart). Siri used to carry a
  /// fourth private copy of the cut-offs, so it called 65 "moderate" while the
  /// phone said "Steady" and the widget drew orange.
  static var readinessBand: String { defaults()?.string(forKey: "readiness_band") ?? "" }
  /// Strain is a per-day total, so it gets none of the 26 h grace: a snapshot
  /// written before local midnight holds yesterday's.
  static var strainIsToday: Bool {
    let at = defaults()?.object(forKey: "updated_at") as? Int ?? 0
    return at <= 0 || Calendar.current.isDateInToday(Date(timeIntervalSince1970: Double(at)))
  }
  static var strain: Double {
    strainIsToday ? defaults()?.object(forKey: "strain") as? Double ?? -1 : -1
  }
  /// Settings › Vitals only on the phone: it publishes no score, and the
  /// Recovery and Strain questions say so rather than "not scored yet".
  static var vitalsOnly: Bool { defaults()?.object(forKey: "vitals_only") as? Bool ?? false }
  static var scoresHidden: String {
    String(localized: "Vitals only is on, so Pulseband isn't showing scores.")
  }
  static var hrv: Int { defaults()?.object(forKey: "hrv") as? Int ?? -1 }
  static var rhr: Int { defaults()?.object(forKey: "rhr") as? Int ?? -1 }
  static var sleepMin: Int { defaults()?.object(forKey: "sleep_min") as? Int ?? -1 }

  /// Spoken, so it is words rather than the phone's "7h 05m" — but a 45-minute
  /// nap is not "0 hours 45 minutes".
  static var sleepText: String { sleepText(sleepMin) }
  static func sleepText(_ sleepMin: Int) -> String {
    guard sleepMin > 0 else { return String(localized: "no sleep data yet") }
    // Spelled out by the system in the user's language ("7 hours, 12 minutes").
    let f = DateComponentsFormatter()
    f.unitsStyle = .full
    f.allowedUnits = [.hour, .minute]
    return f.string(from: TimeInterval(sleepMin * 60)) ?? "\(sleepMin)"
  }
  static var noData: String {
    String(localized: "I don't have today's numbers yet. Open Pulseband and sync your band.")
  }

  /// What to say when the phone has today's snapshot but is holding one number
  /// back, or nil when the number is simply missing and [noData] is right.
  ///
  /// The bare ints are -1 for a baseline still calibrating, a provisional score
  /// still finishing and a night still being worked out, and none of those is
  /// cleared by a sync — telling someone on night 2 of 4 to sync their band
  /// sends them round in a circle for days. WidgetService already resolves the
  /// reason into `overnight_why` and the `ring_<key>_*` strings the widget
  /// draws, so Siri says the same thing rather than inventing a fourth answer.
  /// A provisional number is still not spoken: Siri only reads final scores.
  static func pendingLine(ring key: String, noun: String, heldOver: Bool,
                          in d: UserDefaults? = defaults()) -> String? {
    guard let d else { return nil }
    if heldOver, let why = d.string(forKey: "overnight_why"), !why.isEmpty {
      return why
    }
    guard let state = d.object(forKey: "ring_\(key)_state") as? Int else { return nil }
    let value = d.string(forKey: "ring_\(key)_value") ?? ""
    let sub = d.string(forKey: "ring_\(key)_sub") ?? ""
    let why = d.string(forKey: "ring_\(key)_why") ?? ""
    switch state {
    case 1:
      // State 1 carries either a provisional number or the word for a
      // baseline still filling, with "2 of 4 nights" under it.
      if Int(value) != nil {
        return String(localized: "\(noun) is still finishing up. Ask again a little later.")
      }
      return sub.isEmpty
        ? String(localized: "\(noun) is still calibrating.")
        : String(localized: "\(noun) is still calibrating, \(sub) so far.")
    case 2:
      return why.isEmpty ? nil : String(localized: "\(noun) isn't scored yet. \(why)")
    default:
      return nil
    }
  }

  /// [pendingLine] when there is one, otherwise [noData].
  static func notReady(ring key: String, noun: String, heldOver: Bool) -> String {
    guard hasData else { return noData }
    return pendingLine(ring: key, noun: noun, heldOver: heldOver) ?? noData
  }

  /// The snapshot as JSON for [GetNumbersIntent]. Every number is null unless
  /// [hasData]; a -1 sentinel is null too. `date` is the local day of `updated_at`.
  static func numbersJSON() -> String {
    let d = defaults()
    let at = d?.object(forKey: "updated_at") as? Int ?? 0
    let fresh = hasData
    func int(_ key: String) -> Any {
      guard fresh, let v = d?.object(forKey: key) as? Int, v >= 0 else { return NSNull() }
      // zero sleep minutes is "no sleep yet", not a measured zero
      if key == "sleep_min" && v == 0 { return NSNull() }
      return v
    }
    var out: [String: Any] = [
      "source": "Pulseband",
      "has_data": fresh,
      "readiness": int("readiness"),
      "hrv_ms": int("hrv"),
      "hrv_baseline_ms": int("hrv_baseline"),
      "resting_hr": int("rhr"),
      "sleep_min": int("sleep_min"),
      "sleep_need_min": int("sleep_need_min"),
      "sleep_efficiency": int("sleep_efficiency"),
    ]
    let band = d?.string(forKey: "readiness_band") ?? ""
    out["readiness_band"] = fresh && !band.isEmpty ? band : NSNull()
    if fresh, strainIsToday, let s = d?.object(forKey: "strain") as? Double, s >= 0 {
      // Decimal so JSON says 8.4, not 8.4000000000000004.
      out["strain"] = NSDecimalNumber(string: String(format: "%.1f", s))
    } else {
      out["strain"] = NSNull()
    }
    if at > 0 {
      let written = Date(timeIntervalSince1970: TimeInterval(at))
      let iso = ISO8601DateFormatter()
      iso.timeZone = .current
      out["updated_at"] = iso.string(from: written)
      let day = DateFormatter()
      day.locale = Locale(identifier: "en_US_POSIX")
      day.dateFormat = "yyyy-MM-dd"
      out["date"] = day.string(from: written)
    } else {
      out["updated_at"] = NSNull()
      out["date"] = NSNull()
    }
    let data = (try? JSONSerialization.data(withJSONObject: out, options: [.sortedKeys])) ?? Data("{}".utf8)
    return String(data: data, encoding: .utf8) ?? "{}"
  }
}

// MARK: - Intents

@available(iOS 16.0, *)
struct RecoveryIntent: AppIntent {
  static var title: LocalizedStringResource = "Check Recovery"
  static var description = IntentDescription("Ask Pulseband for today's recovery.")
  static var openAppWhenRun = false

  func perform() async throws -> some IntentResult & ProvidesDialog {
    if OpenStrapShared.vitalsOnly {
      return .result(dialog: IntentDialog(stringLiteral: OpenStrapShared.scoresHidden))
    }
    guard OpenStrapShared.hasData, OpenStrapShared.readiness >= 0 else {
      return .result(dialog: IntentDialog(stringLiteral: OpenStrapShared.notReady(
        ring: "recovery", noun: String(localized: "Recovery"), heldOver: true)))
    }
    // "Recovery, out of 100": the app's own name and unit, not a percentage.
    let band = OpenStrapShared.readinessBand
    let line = String(localized: "Your recovery is \(OpenStrapShared.readiness) out of 100.")
    return .result(dialog: IntentDialog(
      stringLiteral: band.isEmpty ? line : "\(line) \(band)."))
  }
}

@available(iOS 16.0, *)
struct StrainIntent: AppIntent {
  static var title: LocalizedStringResource = "Check Strain"
  static var description = IntentDescription("Ask Pulseband for today's strain.")
  static var openAppWhenRun = false

  func perform() async throws -> some IntentResult & ProvidesDialog {
    if OpenStrapShared.vitalsOnly {
      return .result(dialog: IntentDialog(stringLiteral: OpenStrapShared.scoresHidden))
    }
    // Yesterday's ring state says nothing about today either.
    guard OpenStrapShared.strainIsToday else {
      return .result(dialog: IntentDialog(stringLiteral: OpenStrapShared.noData))
    }
    guard OpenStrapShared.hasData, OpenStrapShared.strain >= 0 else {
      return .result(dialog: IntentDialog(stringLiteral: OpenStrapShared.notReady(
        ring: "strain", noun: String(localized: "Strain"), heldOver: false)))
    }
    let s = String(format: "%.1f", OpenStrapShared.strain)
    return .result(dialog: "Today's strain so far is \(s) out of twenty-one.")
  }
}

@available(iOS 16.0, *)
struct SleepIntent: AppIntent {
  static var title: LocalizedStringResource = "Check Sleep"
  static var description = IntentDescription("Ask Pulseband how you slept.")
  static var openAppWhenRun = false

  func perform() async throws -> some IntentResult & ProvidesDialog {
    let sleepMin = OpenStrapShared.sleepMin
    guard OpenStrapShared.hasData, sleepMin > 0 else {
      return .result(dialog: IntentDialog(stringLiteral: OpenStrapShared.notReady(
        ring: "sleep", noun: String(localized: "Sleep"), heldOver: true)))
    }
    return .result(dialog: "You slept \(OpenStrapShared.sleepText(sleepMin)) last night.")
  }
}

/// "Get Today's Numbers": the widget snapshot as one JSON text value, so a
/// shortcut can pass it to another app ("Get Dictionary from Input" picks keys).
@available(iOS 16.0, *)
struct GetNumbersIntent: AppIntent {
  static var title: LocalizedStringResource = "Get Today's Numbers"
  static var description = IntentDescription(
    "Recovery, HRV, resting heart rate, sleep and strain from Pulseband's latest sync, as JSON for your own Shortcuts. A number that isn't there is null.")
  static var openAppWhenRun = false

  func perform() async throws -> some IntentResult & ReturnsValue<String> {
    .result(value: OpenStrapShared.numbersJSON())
  }
}

// MARK: - Action intents (these actually DO something, not just answer)

@available(iOS 16.0, *)
struct SyncDataIntent: AppIntent {
  static var title: LocalizedStringResource = "Sync Data"
  static var description = IntentDescription(
    "Sync your paired band into Pulseband without opening the app. Large backlogs may need more than one run.")
  static var openAppWhenRun = false
  static var authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

  @Parameter(title: "Ignore Connectivity Errors", description:
    "Skip quietly when Bluetooth is unavailable or the band cannot be reached. Pairing, permission, and other errors are still reported.", default: false)
  var ignoreConnectivityErrors: Bool

  static var parameterSummary: some ParameterSummary {
    Summary("Sync band data") { \.$ignoreConnectivityErrors }
  }

  @MainActor
  func perform() async throws -> some IntentResult & ReturnsValue<String> {
    .result(value: try await syncMessage(using: .shared))
  }

  @MainActor
  func syncMessage(using bridge: ShortcutSyncBridge) async throws -> String {
    do {
      return try await bridge.sync().message
    } catch let error as ShortcutSyncFailure where ignoreConnectivityErrors && error.canIgnore {
      return "Skipped: \(error.localizedDescription)"
    }
  }
}

@available(iOS 16.0, *)
struct OpenEdgeAndSyncIntent: AppIntent {
  static var title: LocalizedStringResource = "Open Pulseband and Sync"
  static var description = IntentDescription(
    "Open Pulseband and sync your paired band. Use this interactive action for catch-up that needs the app in front.")
  static var openAppWhenRun = true

  @MainActor
  func perform() async throws -> some IntentResult & ReturnsValue<String> {
    let reply = try await ShortcutSyncBridge.shared.sync()
    return .result(value: reply.message)
  }
}

/// Buzzes the band once, e.g. at the end of a rest timer in another app.
/// Runs in the app process without opening it and only uses a connection the
/// app already has; it never throws, so a missed buzz doesn't stop the
/// calling shortcut.
@available(iOS 16.0, *)
struct BuzzBandIntent: AppIntent {
  static var title: LocalizedStringResource = "Buzz Band"
  static var description = IntentDescription(
    "Buzz your band once over Pulseband's existing connection. Nothing happens if Pulseband isn't connected to the band at that moment.")
  static var openAppWhenRun = false
  static var authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

  @MainActor
  func perform() async throws -> some IntentResult & ReturnsValue<String> {
    .result(value: await ShortcutSyncBridge.shared.buzz().message)
  }
}

/// Flutter consumes the breathing route on launch and resume because opening
/// the app does not guarantee a fresh process.
@available(iOS 16.0, *)
struct StartBreathingIntent: AppIntent {
  static var title: LocalizedStringResource = "Start Breathing Session"
  static var description = IntentDescription(
    "Start a guided resonance-breathing session in Pulseband.")
  static var openAppWhenRun = true

  func perform() async throws -> some IntentResult & ProvidesDialog {
    OpenStrapShared.defaults()?.set("/breathing", forKey: "pending_route")
    return .result(dialog: "Starting your breathing session.")
  }
}

/// "Enable tomorrow's alarm" — the other action intent. It does not carry a
/// time: it turns on whatever hour/minute tomorrow's weekday already has in
/// the app's weekly schedule (same toggle as the Alarm screen), so there is
/// nothing to ask Siri to parse and nothing that can silently pick the wrong
/// time. Setting the actual band alarm needs a live BLE connection the
/// widget process doesn't have, so — same as [StartBreathingIntent] — this
/// just latches a flag and opens the app; AppState.checkPendingSiriRoute
/// consumes it and does the real write (setScheduleDay → engine.setAlarm) on
/// launch/resume.
@available(iOS 16.0, *)
struct EnableTomorrowAlarmIntent: AppIntent {
  static var title: LocalizedStringResource = "Enable Tomorrow's Alarm"
  static var description = IntentDescription(
    "Turn on tomorrow's alarm at whatever time you already set for that weekday in Pulseband.")
  static var openAppWhenRun = true

  func perform() async throws -> some IntentResult & ProvidesDialog {
    // Latch WHEN the request was made, not a weekday. Which slot "tomorrow"
    // means depends on the schedule: asked at 00:40 on a Tuesday with a
    // 07:00 Tuesday alarm, it is that morning's; asked at 09:00 after that
    // alarm has passed, it is Wednesday's. Only the Dart side has the
    // schedule, so it resolves the weekday (siriTomorrowDateForAlarms in
    // lib/state/alarm_schedule.dart) against this instant — not against
    // whenever the app happens to launch/resume, which may be after midnight.
    let requestedAt = Int(Date().timeIntervalSince1970)
    OpenStrapShared.defaults()?.set(requestedAt, forKey: "enable_tomorrow_alarm_requested_at")
    // Same App Group route latch StartBreathingIntent uses, so the user lands
    // on the Alarm screen and can see the toggle actually flipped rather than
    // wondering whether Siri did anything.
    OpenStrapShared.defaults()?.set("/alarm", forKey: "pending_route")
    return .result(dialog: "Turning on tomorrow's alarm.")
  }
}

// MARK: - Shortcuts provider (zero-setup Siri phrases)

@available(iOS 16.0, *)
struct OpenStrapShortcuts: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: SyncDataIntent(),
      phrases: ["Sync data in \(.applicationName)", "Sync my band with \(.applicationName)"],
      shortTitle: "Sync Data",
      systemImageName: "arrow.triangle.2.circlepath")

    AppShortcut(
      intent: RecoveryIntent(),
      phrases: [
        "\(.applicationName) recovery",
        "How recovered am I in \(.applicationName)",
        "\(.applicationName) readiness",
        "What's my readiness in \(.applicationName)",
      ],
      shortTitle: "Recovery",
      systemImageName: "bolt.heart")

    AppShortcut(
      intent: StrainIntent(),
      phrases: [
        "\(.applicationName) strain",
        "What's my strain in \(.applicationName)",
      ],
      shortTitle: "Strain",
      systemImageName: "flame")

    AppShortcut(
      intent: SleepIntent(),
      phrases: [
        "\(.applicationName) sleep",
        "How did I sleep in \(.applicationName)",
      ],
      shortTitle: "Sleep",
      systemImageName: "moon.zzz")

    AppShortcut(
      intent: StartBreathingIntent(),
      phrases: [
        "Start breathing in \(.applicationName)",
        "\(.applicationName) breathe",
        "Start a breathing session in \(.applicationName)",
        "Breathe with \(.applicationName)",
      ],
      shortTitle: "Breathe",
      systemImageName: "wind")

    AppShortcut(
      intent: EnableTomorrowAlarmIntent(),
      phrases: [
        "Enable tomorrow's alarm in \(.applicationName)",
        "Turn on tomorrow's alarm in \(.applicationName)",
        "\(.applicationName) enable tomorrow's alarm",
      ],
      shortTitle: "Tomorrow's Alarm",
      systemImageName: "alarm")

    AppShortcut(
      intent: BuzzBandIntent(),
      phrases: [
        "Buzz my band with \(.applicationName)",
        "\(.applicationName) buzz",
      ],
      shortTitle: "Buzz Band",
      systemImageName: "waveform")
  }
}
