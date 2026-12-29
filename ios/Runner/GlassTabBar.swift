import Flutter
import UIKit

/// The system tab bar, hosted under Flutter's shell. From iOS 26 UIKit draws a
/// UITabBar as Liquid Glass by itself, including the sliding selection and the
/// Reduce Transparency fallback. Dart only asks for it there (GlassTabBar).
final class GlassTabBarFactory: NSObject, FlutterPlatformViewFactory {
  static let viewType = "pulseband/glass_tab_bar"
  private let messenger: FlutterBinaryMessenger

  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
    super.init()
  }

  static func register(with registrar: FlutterPluginRegistrar) {
    registrar.register(
      GlassTabBarFactory(messenger: registrar.messenger()), withId: viewType)
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }

  func create(withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?)
    -> FlutterPlatformView
  {
    GlassTabBarView(
      frame: frame,
      channel: FlutterMethodChannel(
        name: "\(Self.viewType)_\(viewId)", binaryMessenger: messenger),
      args: args as? [String: Any] ?? [:])
  }
}

private final class GlassTabBarView: NSObject, FlutterPlatformView, UITabBarDelegate {
  private let bar: UITabBar
  private let channel: FlutterMethodChannel

  init(frame: CGRect, channel: FlutterMethodChannel, args: [String: Any]) {
    bar = UITabBar(frame: frame)
    self.channel = channel
    super.init()
    bar.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    bar.delegate = self
    apply(args)
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "update", let args = call.arguments as? [String: Any] else {
        result(FlutterMethodNotImplemented)
        return
      }
      self?.apply(args)
      result(nil)
    }
  }

  deinit { channel.setMethodCallHandler(nil) }

  func view() -> UIView { bar }

  private func apply(_ args: [String: Any]) {
    let tabs = args["tabs"] as? [[String: Any]] ?? []
    if bar.items?.count != tabs.count {
      bar.items = tabs.indices.map { UITabBarItem(title: nil, image: nil, tag: $0) }
    }
    for (item, tab) in zip(bar.items ?? [], tabs) {
      let symbol = tab["symbol"] as? String ?? ""
      let label = tab["label"] as? String
      let waiting = tab["waiting"] as? String
      item.title = label
      item.image = UIImage(systemName: symbol)
      item.selectedImage = UIImage(systemName: "\(symbol).fill") ?? item.image
      item.badgeValue = waiting == nil ? nil : ""
      item.accessibilityLabel = [label, waiting].compactMap { $0 }.joined(separator: ", ")
    }
    // The app has its own light/dark setting, which can differ from the phone's.
    bar.overrideUserInterfaceStyle = args["dark"] as? Bool == true ? .dark : .light
    if let argb = (args["tint"] as? NSNumber)?.uint32Value {
      bar.tintColor = UIColor(
        red: CGFloat((argb >> 16) & 0xFF) / 255,
        green: CGFloat((argb >> 8) & 0xFF) / 255,
        blue: CGFloat(argb & 0xFF) / 255, alpha: 1)
    }
    if let i = args["selected"] as? Int, let items = bar.items, items.indices.contains(i),
      bar.selectedItem !== items[i]
    {
      bar.selectedItem = items[i]
    }
  }

  func tabBar(_ tabBar: UITabBar, didSelect item: UITabBarItem) {
    channel.invokeMethod("select", arguments: item.tag)
  }
}
