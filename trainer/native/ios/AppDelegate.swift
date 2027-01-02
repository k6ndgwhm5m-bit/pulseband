import Flutter
import UIKit

// prepare.py puts Pab's PoseCamera.swift and VoiceBridge.swift below this, so
// the Xcode project needs no new files.

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    let registry = engineBridge.pluginRegistry
    GeneratedPluginRegistrant.register(with: registry)
    if let registrar = registry.registrar(forPlugin: "PoseCamera") {
      PoseCameraFactory.register(with: registrar)
    }
    if let registrar = registry.registrar(forPlugin: "VoiceBridge") {
      VoiceBridge.register(messenger: registrar.messenger())
    }
    if let registrar = registry.registrar(forPlugin: "KeepAwake") {
      // Dart side: lib/gps/screen_wake.dart.
      FlutterMethodChannel(name: "openstrap/ios_config", binaryMessenger: registrar.messenger())
        .setMethodCallHandler { call, result in
          guard call.method == "keepAwake" else { return result(FlutterMethodNotImplemented) }
          let on = (call.arguments as? [String: Any])?["on"] as? Bool ?? false
          UIApplication.shared.isIdleTimerDisabled = on
          result(true)
        }
    }
  }
}

