import AVFoundation
import Flutter
import UIKit
import Vision

/// The camera of the position check (lib/ui2/screens/buddy_poses.dart). Vision
/// finds the joints on the phone and only their places are sent to Dart. No
/// picture is kept, written or sent.
final class PoseCameraFactory: NSObject, FlutterPlatformViewFactory {
  static let viewType = "pulseband/pose_camera"
  private let messenger: FlutterBinaryMessenger

  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
    super.init()
  }

  static func register(with registrar: FlutterPluginRegistrar) {
    registrar.register(
      PoseCameraFactory(messenger: registrar.messenger()), withId: viewType)
  }

  func create(withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?)
    -> FlutterPlatformView
  {
    PoseCameraView(
      frame: frame,
      channel: FlutterMethodChannel(
        name: "\(Self.viewType)_\(viewId)", binaryMessenger: messenger))
  }
}

private final class PreviewView: UIView {
  override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
  var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
}

private final class PoseCameraView: NSObject, FlutterPlatformView,
  AVCaptureVideoDataOutputSampleBufferDelegate
{
  /// Pictures looked at per second. Enough to follow a jump; a phone that cannot
  /// keep up skips pictures rather than falling behind.
  private static let rate = 20.0

  private static let joints: [(String, VNHumanBodyPoseObservation.JointName)] = [
    ("shoulderL", .leftShoulder), ("shoulderR", .rightShoulder),
    ("elbowL", .leftElbow), ("elbowR", .rightElbow),
    ("wristL", .leftWrist), ("wristR", .rightWrist),
    ("hipL", .leftHip), ("hipR", .rightHip),
    ("kneeL", .leftKnee), ("kneeR", .rightKnee),
    ("ankleL", .leftAnkle), ("ankleR", .rightAnkle),
  ]

  private let holder: PreviewView
  private let channel: FlutterMethodChannel
  private let session = AVCaptureSession()
  private let output = AVCaptureVideoDataOutput()
  /// The session is only touched on this queue, and pictures arrive on it.
  private let queue = DispatchQueue(label: "pulseband.pose", qos: .userInitiated)
  private let request = VNDetectHumanBodyPoseRequest()
  private var last = 0.0
  /// Where the person being followed was last seen, and when.
  private var follow: (at: CGPoint, time: Double)?
  // Main thread only.
  /// The `RotationCoordinator`, kept alive here; its type needs iOS 17.
  private var level: AnyObject?
  private var watching: NSKeyValueObservation?
  private var closed = false

  init(frame: CGRect, channel: FlutterMethodChannel) {
    holder = PreviewView(frame: frame)
    self.channel = channel
    super.init()
    holder.preview.session = session
    holder.preview.videoGravity = .resizeAspectFill
    output.alwaysDiscardsLateVideoFrames = true
    output.setSampleBufferDelegate(self, queue: queue)
    channel.setMethodCallHandler { [weak self] call, result in
      let front = (call.arguments as? [String: Any])?["front"] as? Bool ?? true
      switch call.method {
      case "start":
        self?.askThenStart(front)
        result(nil)
      case "flip":
        self?.start(front)
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    NotificationCenter.default.addObserver(
      self, selector: #selector(broke),
      name: AVCaptureSession.runtimeErrorNotification, object: session)
    if #unavailable(iOS 17) {
      NotificationCenter.default.addObserver(
        self, selector: #selector(turned),
        name: UIDevice.orientationDidChangeNotification, object: nil)
    }
  }

  deinit {
    closed = true
    watching?.invalidate()
    channel.setMethodCallHandler(nil)
    NotificationCenter.default.removeObserver(self)
    let session = session
    queue.async { session.stopRunning() }
  }

  func view() -> UIView { holder }

  @objc private func broke() { problem("failed") }

  private func problem(_ code: String) {
    DispatchQueue.main.async { [weak self] in
      self?.channel.invokeMethod("problem", arguments: code)
    }
  }

  private func askThenStart(_ front: Bool) {
    AVCaptureDevice.requestAccess(for: .video) { [weak self] allowed in
      DispatchQueue.main.async {
        guard let self else { return }
        allowed ? self.start(front) : self.problem("denied")
      }
    }
  }

  private func start(_ front: Bool) {
    guard
      let device = AVCaptureDevice.default(
        .builtInWideAngleCamera, for: .video, position: front ? .front : .back),
      let input = try? AVCaptureDeviceInput(device: device)
    else {
      problem("failed")
      return
    }
    queue.async { [weak self] in
      guard let self else { return }
      self.follow = nil
      self.session.beginConfiguration()
      self.session.inputs.forEach { self.session.removeInput($0) }
      if self.session.canSetSessionPreset(.hd1280x720) {
        self.session.sessionPreset = .hd1280x720
      }
      var ready = self.session.canAddInput(input)
      if ready { self.session.addInput(input) }
      if self.session.outputs.isEmpty {
        ready = ready && self.session.canAddOutput(self.output)
        if ready { self.session.addOutput(self.output) }
      }
      self.session.commitConfiguration()
      guard ready else {
        self.problem("failed")
        return
      }
      if !self.session.isRunning { self.session.startRunning() }
      DispatchQueue.main.async { [weak self] in self?.keepLevel(device) }
    }
  }

  /// Turns the picture with the phone, on screen and for Vision alike.
  private func keepLevel(_ device: AVCaptureDevice) {
    guard #available(iOS 17, *) else {
      turned()
      return
    }
    let level = AVCaptureDevice.RotationCoordinator(
      device: device, previewLayer: holder.preview)
    self.level = level
    watching = level.observe(
      \.videoRotationAngleForHorizonLevelPreview, options: [.initial, .new]
    ) { [weak self] level, _ in
      let angle = level.videoRotationAngleForHorizonLevelPreview
      DispatchQueue.main.async {
        guard let self else { return }
        if let shown = self.holder.preview.connection,
          shown.isVideoRotationAngleSupported(angle)
        {
          shown.videoRotationAngle = angle
        }
        self.queue.async { [weak self] in
          guard let seen = self?.output.connection(with: .video),
            seen.isVideoRotationAngleSupported(angle)
          else { return }
          seen.videoRotationAngle = angle
        }
      }
    }
  }

  /// The same before iOS 17: turned with the screen.
  @objc private func turned() {
    let way: AVCaptureVideoOrientation
    switch holder.window?.windowScene?.interfaceOrientation {
    case .landscapeLeft: way = .landscapeLeft
    case .landscapeRight: way = .landscapeRight
    case .portraitUpsideDown: way = .portraitUpsideDown
    default: way = .portrait
    }
    if let shown = holder.preview.connection, shown.isVideoOrientationSupported {
      shown.videoOrientation = way
    }
    queue.async { [weak self] in
      guard let seen = self?.output.connection(with: .video),
        seen.isVideoOrientationSupported
      else { return }
      seen.videoOrientation = way
    }
  }

  func captureOutput(
    _ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
    from connection: AVCaptureConnection
  ) {
    let now = CACurrentMediaTime()
    guard now - last >= 1 / Self.rate,
      let picture = CMSampleBufferGetImageBuffer(sampleBuffer)
    else { return }
    last = now
    let shape =
      Double(CVPixelBufferGetWidth(picture)) / Double(CVPixelBufferGetHeight(picture))
    try? VNImageRequestHandler(cvPixelBuffer: picture, orientation: .up)
      .perform([request])

    // With more than one person: the one followed so far, else the nearest.
    if let seen = follow, now - seen.time > 1 { follow = nil }
    var people: [(joints: [String: [Double]], centre: CGPoint, size: Double)] = []
    for person in request.results ?? [] {
      guard let points = try? person.recognizedPoints(.all) else { continue }
      var found: [String: [Double]] = [:]
      var spots: [CGPoint] = []
      for (name, joint) in Self.joints {
        guard let p = points[joint], p.confidence > 0.1 else { continue }
        // Vision counts up from the bottom; Dart expects y down, both in units
        // of the picture's height.
        found[name] = [p.location.x * shape, 1 - p.location.y, Double(p.confidence)]
        spots.append(CGPoint(x: p.location.x * shape, y: p.location.y))
      }
      guard let left = spots.map(\.x).min(), let right = spots.map(\.x).max(),
        let low = spots.map(\.y).min(), let high = spots.map(\.y).max()
      else { continue }
      people.append(
        (
          found, CGPoint(x: (left + right) / 2, y: (low + high) / 2),
          Double(hypot(right - left, high - low))
        ))
    }
    var chosen = people.max { $0.size < $1.size }
    if let seen = follow?.at {
      func away(_ p: CGPoint) -> Double { Double(hypot(p.x - seen.x, p.y - seen.y)) }
      if let same = people.min(by: { away($0.centre) < away($1.centre) }),
        away(same.centre) < 0.25
      {
        chosen = same
      } else {
        // Somebody else, and the one followed may be back in a moment.
        chosen = nil
      }
    }
    if let chosen { follow = (chosen.centre, now) }
    let body = chosen?.joints
    // The picture's shape goes along, so the joints can be drawn over it.
    let sent: [String: Any]? = body.map { joints in
      var all: [String: Any] = joints
      all["shape"] = Double(shape)
      return all
    }
    DispatchQueue.main.async { [weak self] in
      guard let self, !self.closed else { return }
      self.channel.invokeMethod("body", arguments: sent)
    }
  }
}
