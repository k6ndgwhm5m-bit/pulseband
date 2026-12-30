import Foundation
import Security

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
    profileRights()["com.apple.security.application-groups"] as? [String] ?? []
  }

  private static func profileRights() -> [String: Any] {
    guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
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

  // MARK: - Reading what the app wrote

  /// The app's values. The App Group when it reaches us; otherwise the copy the
  /// app leaves in the keychain, which it keeps only while the group does not
  /// work. See `OpenStrapShared.share` in ios/OpenStrapIntents.swift.
  static var defaults: UserDefaults? {
    guard let data = keychainRead("values"),
          let values = (try? PropertyListSerialization.propertyList(
            from: data, options: [], format: nil)) as? [String: Any]
    else { return UserDefaults(suiteName: identifier) }
    let own = UserDefaults.standard
    for (key, value) in values { own.set(value, forKey: key) }
    acknowledge()
    return own
  }

  /// Tells the app this install's widgets can read it, so Settings says so only
  /// when it has happened. The install's own folder name, new on each install.
  private static func acknowledge() {
    let install = Data(Bundle.main.bundleURL.deletingLastPathComponent()
      .deletingLastPathComponent().deletingLastPathComponent().lastPathComponent.utf8)
    if keychainRead("read-by") != install { keychainWrite("read-by", install) }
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
}
