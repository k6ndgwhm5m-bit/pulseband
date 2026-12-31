// TALKING WITH THE BUDDY: the phone's own speech recognition and voice, over
// one channel (ios/Runner/VoiceBridge.swift, and on Android
// android/app/src/buddy/…/VoiceBridge.kt).
//
// What is said is turned into text on the phone. Where the phone can only do
// that by sending the sound to a server, it is refused ([VoiceProblem.language]).

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum VoiceState { idle, listening, speaking }

enum VoiceProblem {
  /// The microphone or speech recognition is not allowed.
  denied,

  /// This phone cannot understand the language without a server.
  language,

  /// Anything else: the microphone would not start, another app holds it.
  failed,
}

/// One screen's use of the microphone and the voice. Its [dispose] silences
/// both.
class BuddyVoice extends ChangeNotifier {
  BuddyVoice() {
    _owner = this;
    channel.setMethodCallHandler(_onCall);
  }

  static const channel = MethodChannel('pulseband/buddy_voice');

  /// The screen the native side is working for: the newest one.
  static BuddyVoice? _owner;

  /// Null asks the platform; tests set it.
  @visibleForTesting
  static bool? debugSupported;

  static bool get supported =>
      debugSupported ??
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android);

  VoiceState _state = VoiceState.idle;
  VoiceState get state => _state;

  /// What has been understood so far of the sentence being said.
  String heard = '';
  VoiceProblem? problem;

  /// The sentence, once the person stopped talking. Empty when nothing was
  /// said.
  void Function(String text)? onHeard;

  /// The voice reached the end of what it was given.
  VoidCallback? onSpoken;

  bool _gone = false;
  int _turn = 0;

  Future<void> listen(String language) =>
      _start(VoiceState.listening, 'listen', {'language': language});

  Future<void> speak(String text, String language) async {
    final say = speakable(text);
    if (say.isEmpty) return onSpoken?.call();
    await _start(
        VoiceState.speaking, 'speak', {'text': say, 'language': language});
  }

  Future<void> _start(
      VoiceState next, String method, Map<String, Object?> args) async {
    if (_gone || !supported) return;
    final turn = ++_turn;
    heard = '';
    problem = null;
    _set(next);
    try {
      await channel.invokeMethod<void>(method, {...args, 'turn': turn});
    } catch (e) {
      debugPrint('[voice] $method failed: $e');
      if (turn == _turn) _fail(VoiceProblem.failed);
    }
  }

  /// Stops listening and talking. What was half said is dropped.
  Future<void> stop() async {
    _turn++;
    _set(VoiceState.idle);
    await _quiet();
  }

  static Future<void> _quiet() async {
    try {
      await channel.invokeMethod<void>('stop');
    } catch (e) {
      debugPrint('[voice] stop failed: $e');
    }
  }

  Future<Object?> _onCall(MethodCall call) async {
    final args = (call.arguments as Map?) ?? const {};
    // A late event of a turn that was already stopped or replaced.
    if (_gone || args['turn'] != _turn) return null;
    switch (call.method) {
      case 'partial':
        heard = '${args['text'] ?? ''}';
        notifyListeners();
      case 'heard':
        heard = '${args['text'] ?? ''}'.trim();
        _set(VoiceState.idle);
        onHeard?.call(heard);
      case 'spoken':
        _set(VoiceState.idle);
        onSpoken?.call();
      case 'problem':
        _fail(VoiceProblem.values.asNameMap()['${args['code']}'] ??
            VoiceProblem.failed);
    }
    return null;
  }

  void _fail(VoiceProblem p) {
    problem = p;
    _set(VoiceState.idle);
  }

  void _set(VoiceState s) {
    _state = s;
    if (!_gone) notifyListeners();
  }

  @override
  void dispose() {
    _gone = true;
    if (identical(_owner, this)) {
      _owner = null;
      channel.setMethodCallHandler(null);
      if (supported) _quiet();
    }
    super.dispose();
  }
}

/// [markdown] as something to say: no marks, links read by their words, a table
/// left out (it cannot be followed by ear).
String speakable(String markdown) {
  final out = <String>[];
  var code = false;
  for (var line in markdown.split('\n')) {
    final t = line.trim();
    if (t.startsWith('```')) {
      code = !code;
      continue;
    }
    if (code || t.startsWith('|') || RegExp(r'^[-*_]{3,}$').hasMatch(t)) {
      continue;
    }
    line = t
        .replaceFirst(RegExp(r'^(#{1,6}|[-*+>]|\d+[.)])\s+'), '')
        .replaceAllMapped(RegExp(r'!?\[([^\]]*)\]\([^)]*\)'), (m) => m[1]!)
        .replaceAll(RegExp(r'\*\*|__|`'), '')
        .replaceAllMapped(
            RegExp(r'(^|[\s(])[*_](\S(?:[^*_]*\S)?)[*_](?=$|[\s).,!?;:])'),
            (m) => '${m[1]}${m[2]}')
        .trim();
    if (line.isEmpty) continue;
    // A heading or list item without a full stop would run into the next one.
    out.add(RegExp(r'[.!?:;,।。！？]$').hasMatch(line) ? line : '$line.');
  }
  return out.join(' ');
}
