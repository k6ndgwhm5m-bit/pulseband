import AVFoundation
import Flutter
import Speech
import UIKit

/// Talking with the buddy (lib/voice/buddy_voice.dart). Speech is recognised on
/// the phone or not at all: `requiresOnDeviceRecognition` is always set, so the
/// sound never goes to Apple. Nothing is recorded to a file.
///
/// Every call carries a `turn`, sent back with each event, so Dart can drop what
/// belongs to a turn it already ended. Everything here runs on the main thread
/// except the microphone tap.
final class VoiceBridge: NSObject, AVSpeechSynthesizerDelegate {
  private static var shared: VoiceBridge?

  /// How long a pause ends the sentence, and how long to wait for one to start.
  private static let pause: TimeInterval = 1.6
  private static let patience: TimeInterval = 8

  private let channel: FlutterMethodChannel
  private let synthesizer = AVSpeechSynthesizer()
  private var engine: AVAudioEngine?
  private var request: SFSpeechAudioBufferRecognitionRequest?
  private var task: SFSpeechRecognitionTask?
  private var recognizer: SFSpeechRecognizer?
  private var silence: Timer?
  private var turn = 0
  private var heard = ""
  private var listening = false
  private var speaking: AVSpeechUtterance?

  static func register(messenger: FlutterBinaryMessenger) {
    shared = VoiceBridge(messenger: messenger)
  }

  private init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(
      name: "pulseband/buddy_voice", binaryMessenger: messenger)
    super.init()
    synthesizer.delegate = self
    channel.setMethodCallHandler { [weak self] call, result in
      let args = call.arguments as? [String: Any] ?? [:]
      let language = args["language"] as? String ?? "en"
      switch call.method {
      case "listen":
        self?.quiet()
        self?.turn = args["turn"] as? Int ?? 0
        self?.askThenListen(language)
        result(nil)
      case "speak":
        self?.quiet()
        self?.turn = args["turn"] as? Int ?? 0
        self?.speak(args["text"] as? String ?? "", language)
        result(nil)
      case "stop":
        self?.turn = -1
        self?.quiet()
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    let center = NotificationCenter.default
    // The microphone never stays open behind another app or a phone call.
    center.addObserver(
      self, selector: #selector(leave),
      name: UIApplication.didEnterBackgroundNotification, object: nil)
    center.addObserver(
      self, selector: #selector(interrupted(_:)),
      name: AVAudioSession.interruptionNotification, object: nil)
  }

  private func send(_ event: String, _ more: [String: Any] = [:]) {
    channel.invokeMethod(event, arguments: more.merging(["turn": turn]) { a, _ in a })
  }

  // MARK: Listening

  private func askThenListen(_ language: String) {
    let asked = turn
    SFSpeechRecognizer.requestAuthorization { status in
      Self.askForMicrophone { microphone in
        DispatchQueue.main.async { [weak self] in
          guard let self, self.turn == asked else { return }
          guard status == .authorized, microphone else {
            self.send("problem", ["code": "denied"])
            return
          }
          self.listen(language)
        }
      }
    }
  }

  private static func askForMicrophone(_ answer: @escaping (Bool) -> Void) {
    if #available(iOS 17, *) {
      AVAudioApplication.requestRecordPermission(completionHandler: answer)
    } else {
      AVAudioSession.sharedInstance().requestRecordPermission(answer)
    }
  }

  /// The person's own variant of the app's language ("en-IN" for "en").
  private static func locale(_ language: String) -> String {
    let base = language.prefix { $0 != "_" && $0 != "-" }
    return Locale.preferredLanguages.first { $0.hasPrefix(base) } ?? String(base)
  }

  private static func recognizer(_ language: String) -> SFSpeechRecognizer? {
    let base = String(language.prefix { $0 != "_" && $0 != "-" })
    let own = locale(language)
    // Their own variant may have no offline model where another one does.
    let others = SFSpeechRecognizer.supportedLocales()
      .map { $0.identifier }.filter { $0.hasPrefix(base) }.sorted()
    let first = [own, base == "en" ? "en-US" : base]
    for id in first + others {
      if let found = SFSpeechRecognizer(locale: Locale(identifier: id)),
        found.supportsOnDeviceRecognition
      {
        return found
      }
    }
    return nil
  }

  private func listen(_ language: String) {
    guard let recognizer = Self.recognizer(language) else {
      send("problem", ["code": "language"])
      return
    }
    let session = AVAudioSession.sharedInstance()
    let engine = AVAudioEngine()
    let request = SFSpeechAudioBufferRecognitionRequest()
    request.requiresOnDeviceRecognition = true
    request.shouldReportPartialResults = true
    if #available(iOS 16, *) { request.addsPunctuation = true }
    do {
      try session.setCategory(
        .playAndRecord, mode: .measurement, options: [.duckOthers, .defaultToSpeaker])
      try session.setActive(true, options: .notifyOthersOnDeactivation)
      let input = engine.inputNode
      let format = input.outputFormat(forBus: 0)
      // No microphone right now (a call has it): installing the tap would crash.
      guard format.sampleRate > 0, format.channelCount > 0 else {
        throw NSError(domain: "voice", code: 1)
      }
      input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
        request.append(buffer)
      }
      engine.prepare()
      self.engine = engine
      try engine.start()
    } catch {
      quiet()
      send("problem", ["code": "failed"])
      return
    }
    self.request = request
    self.recognizer = recognizer
    heard = ""
    listening = true
    let mine = turn
    task = recognizer.recognitionTask(with: request) { [weak self] result, error in
      DispatchQueue.main.async {
        guard let self, self.listening, self.turn == mine else { return }
        if let result {
          let text = result.bestTranscription.formattedString
          if text != self.heard, !text.isEmpty {
            self.heard = text
            self.send("partial", ["text": text])
            self.wait(Self.pause)
          }
          if result.isFinal { self.finish() }
        } else if error != nil {
          // Also how it says "nothing was said".
          self.finish()
        }
      }
    }
    wait(Self.patience)
  }

  private func wait(_ seconds: TimeInterval) {
    silence?.invalidate()
    silence = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) {
      [weak self] _ in self?.finish()
    }
  }

  private func finish() {
    guard listening else { return }
    let text = heard
    quiet()
    send("heard", ["text": text])
  }

  // MARK: Speaking

  private func speak(_ text: String, _ language: String) {
    let session = AVAudioSession.sharedInstance()
    do {
      try session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
      try session.setActive(true)
    } catch {
      send("problem", ["code": "failed"])
      return
    }
    let utterance = AVSpeechUtterance(string: text)
    let own = Self.locale(language)
    let base = language.prefix { $0 != "_" && $0 != "-" }
    // The best voice on the phone for their variant, then for the language.
    let voices = AVSpeechSynthesisVoice.speechVoices()
      .filter {
        if #available(iOS 17, *) { return !$0.voiceTraits.contains(.isNoveltyVoice) }
        return true
      }
    let near = voices.filter { $0.language == own }
    let any = voices.filter { $0.language.hasPrefix(base) }
    utterance.voice =
      (near.isEmpty ? any : near).max { $0.quality.rawValue < $1.quality.rawValue }
      ?? AVSpeechSynthesisVoice(language: own)
    speaking = utterance
    synthesizer.speak(utterance)
  }

  func speechSynthesizer(
    _ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance
  ) {
    DispatchQueue.main.async { [weak self] in
      guard let self, self.speaking === utterance else { return }
      self.quiet()
      self.send("spoken")
    }
  }

  // MARK: Stopping

  private func quiet() {
    let busy = engine != nil || speaking != nil
    silence?.invalidate()
    silence = nil
    listening = false
    speaking = nil
    synthesizer.stopSpeaking(at: .immediate)
    if let engine {
      engine.inputNode.removeTap(onBus: 0)
      engine.stop()
    }
    engine = nil
    request?.endAudio()
    request = nil
    task?.cancel()
    task = nil
    recognizer = nil
    if busy {
      try? AVAudioSession.sharedInstance().setActive(
        false, options: .notifyOthersOnDeactivation)
    }
  }

  @objc private func leave() {
    guard listening || speaking != nil else { return }
    quiet()
    // Nothing was said: the conversation ends rather than going on unseen.
    send("heard", ["text": ""])
  }

  @objc private func interrupted(_ note: Notification) {
    let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
    guard raw == AVAudioSession.InterruptionType.began.rawValue else { return }
    DispatchQueue.main.async { [weak self] in self?.leave() }
  }
}
