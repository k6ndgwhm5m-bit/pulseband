import Foundation

/// The App Group the app and this extension share.
///
/// A sideloading tool signing with a free Apple ID cannot use the built-in id:
/// it registers its own and signs both sides with that. Reading only the
/// built-in id then leaves every widget empty, so the ids this copy was really
/// signed with are tried too. Same steps as `OpenStrapShared.appGroup` in
/// ios/OpenStrapIntents.swift (the app side); keep the two alike.
enum AppGroup {
  static let identifier: String = resolve()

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
  private static func profileGroups() -> [String] {
    guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
          let data = try? Data(contentsOf: url),
          let start = data.range(of: Data("<?xml".utf8)),
          let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex),
          let plist = try? PropertyListSerialization.propertyList(
            from: data.subdata(in: start.lowerBound..<end.upperBound), options: [], format: nil),
          let root = plist as? [String: Any],
          let rights = root["Entitlements"] as? [String: Any]
    else { return [] }
    return rights["com.apple.security.application-groups"] as? [String] ?? []
  }
}
