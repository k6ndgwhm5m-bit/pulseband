// Talking to the trainer. A plain chat: it has no body data to read and nothing
// it can write, so unlike Pip's coach it needs no database behind it.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart' show Geolocator;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../coach/coach_config.dart';
import '../coach/coach_engine.dart' show CoachEngine, CoachException;
import '../coach/coach_name.dart';
import '../l10n/app_localizations.dart';
import '../state/prefs.dart';
import '../theme/theme_switcher.dart' show themedRoute;
import '../ui2/screens/buddy.dart' show buddyTone;
import '../ui2/screens/buddy_mascot.dart';
import '../ui2/screens/coach.dart'
    show CoachAnswerText, CoachSetup, coachReadyNow, kCoachAccent;
import '../ui2/screens/home_screen.dart' show pad;
import '../ui2/ui2.dart';
import '../voice/buddy_voice.dart';
import 'trainer_prompt.dart';

/// Opens the chat, or the choice of a model while there is none.
Future<void> openTrainerChat(BuildContext c, {bool talk = false}) =>
    Navigator.of(c).push(coachReadyNow(c)
        ? themedRoute((_) => TrainerChatScreen(talk: talk),
            name: 'TrainerChatScreen')
        : themedRoute((_) => const CoachSetup(), name: 'CoachSetup'));

typedef TrainerReply = Future<String> Function(
    CoachConfig config, List<Map<String, dynamic>> messages);

class TrainerChatScreen extends StatefulWidget {
  /// Starts by listening.
  final bool talk;

  /// Stands in for the model in tests.
  final TrainerReply? reply;
  const TrainerChatScreen({super.key, this.talk = false, this.reply});

  @override
  State<TrainerChatScreen> createState() => _TrainerChatScreenState();
}

class _TrainerChatScreenState extends State<TrainerChatScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  List<TrainerLine> _lines = TrainerChatStore.load();
  BuddyVoice? _voice;
  bool _talking = false;
  bool _busy = false;
  String? _error;

  /// Goes up when a new chat starts, so a late answer to the old one is dropped.
  int _chat = 0;

  @override
  void initState() {
    super.initState();
    _input.addListener(_redraw);
    if (BuddyVoice.supported) {
      _voice = BuddyVoice()
        ..addListener(_redraw)
        ..onHeard = _onHeard
        ..onSpoken = _listen;
      if (widget.talk) {
        _talking = true;
        WidgetsBinding.instance.addPostFrameCallback((_) => _listen());
      }
    }
    _toEnd();
  }

  @override
  void dispose() {
    _voice
      ?..removeListener(_redraw)
      ..dispose();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _redraw() {
    if (mounted) setState(() {});
  }

  void _toEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scroll.hasClients) {
          _scroll.jumpTo(_scroll.position.maxScrollExtent);
        }
      });

  String get _language => AppLocalizations.of(context)?.localeName ?? 'en';

  void _listen() {
    if (!mounted || !_talking || _busy) return;
    unawaited(_voice?.listen(_language));
  }

  void _stopTalking() {
    _talking = false;
    unawaited(_voice?.stop());
  }

  Future<void> _onHeard(String text) async {
    if (!mounted) return;
    if (text.isEmpty) {
      _talking = false;
      return;
    }
    final answer = await _send(text);
    if (!mounted || !_talking || answer == null) return;
    await _voice?.speak(answer, _language);
  }

  /// The answer, or what went wrong, for reading out. Null when it no longer
  /// matters.
  Future<String?> _send(String raw) async {
    final text = raw.trim();
    if (text.isEmpty || _busy) return null;
    _input.clear();
    setState(() => _lines = [..._lines, (mine: true, text: text)]);
    TrainerChatStore.save(_lines);
    return _ask();
  }

  Future<String?> _ask() async {
    final l = AppLocalizations.of(context);
    final config = context.read<CoachConfig>();
    final chat = _chat;
    setState(() {
      _busy = true;
      _error = null;
    });
    _toEnd();
    String? answer, error;
    try {
      final messages = TrainerChatStore.messages(
          trainerSystemPrompt(
            name: Prefs.getString(Prefs.coachBuddyName, ''),
            tone: Prefs.getString(Prefs.coachBuddyTone, ''),
            notes: Prefs.getString(Prefs.coachNotes, ''),
            languageCode: _language,
          ),
          _lines);
      answer = await (widget.reply?.call(config, messages) ??
          CoachEngine.chatOnce(config: config, messages: messages));
      if (answer.isEmpty) {
        error = l?.trainerNoAnswer ?? 'No answer came back. Try again.';
      }
    } on CoachException catch (e) {
      error = e.message;
    } catch (e) {
      debugPrint('[trainer] chat failed: $e');
      error = l?.trainerNoAnswer ?? 'No answer came back. Try again.';
    }
    if (!mounted || chat != _chat) return null;
    setState(() {
      _busy = false;
      _error = error;
      if (error == null) _lines = [..._lines, (mine: false, text: answer!)];
    });
    if (error == null) TrainerChatStore.save(_lines);
    _toEnd();
    return error ?? answer;
  }

  void _newChat() {
    _stopTalking();
    TrainerChatStore.save(const []);
    setState(() {
      _chat++;
      _lines = [];
      _busy = false;
      _error = null;
    });
  }

  Widget _icon(BuildContext c, IconData icon, String label, VoidCallback tap) =>
      Pressable(
        semanticLabel: label,
        onTap: tap,
        child: SizedBox(
          width: S.tap,
          height: S.tap,
          child: Icon(icon, size: 20, color: P.of(c).ink),
        ),
      );

  List<Widget> _empty(BuildContext c, AppLocalizations? l) {
    final p = P.of(c);
    return [
      const SizedBox(height: S.x5),
      Center(
        child: BuddyMascot(
          size: 140,
          tone: buddyTone(),
          semanticLabel: l?.buddyMascotLabel ?? 'Your buddy. Tap to play.',
        ),
      ),
      const SizedBox(height: S.x4),
      Text(
          l?.trainerCardAsk ?? 'Ask about exercises, workouts or food',
          textAlign: TextAlign.center,
          style: F.body.copyWith(color: p.ink2)),
      const SizedBox(height: S.x5),
      for (final s in [
        l?.trainerStarterPlan ?? 'Make me a simple 3-day workout plan',
        l?.trainerStarterHome ?? 'What can I do at home without equipment?',
        l?.trainerStarterWarmUp ?? 'How should I warm up?',
      ])
        Padding(
          padding: const EdgeInsets.only(bottom: S.x2),
          child: Pressable(
            onTap: () => unawaited(_send(s)),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(S.x4),
              decoration:
                  BoxDecoration(color: p.card, borderRadius: R.rLg),
              child: Text(s, style: F.body.copyWith(color: p.ink)),
            ),
          ),
        ),
      const SizedBox(height: S.x3),
      Text(
        l?.trainerSafety ??
            'General fitness advice, not medical advice. Stop if anything hurts.',
        textAlign: TextAlign.center,
        style: F.cap.copyWith(color: p.ink3, height: 1.45),
      ),
    ];
  }

  Widget _bubble(BuildContext c, TrainerLine line) {
    final p = P.of(c);
    if (!line.mine) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: S.x2),
        child: SelectionArea(
          child: CoachAnswerText(line.text,
              style: F.body.copyWith(color: p.ink, height: 1.5)),
        ),
      );
    }
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: Container(
        margin: const EdgeInsets.only(left: S.x6, top: S.x2, bottom: S.x2),
        padding: const EdgeInsets.symmetric(horizontal: S.x4, vertical: S.x3),
        decoration: BoxDecoration(
            color: p.wash(kCoachAccent), borderRadius: R.rXl),
        child: Text(line.text,
            style: F.body.copyWith(color: p.ink, height: 1.4)),
      ),
    );
  }

  /// What the microphone is doing, or why it can't.
  Widget _voiceLine(BuildContext c, BuddyVoice voice, AppLocalizations? l) {
    final p = P.of(c);
    final text = switch ((voice.state, voice.problem)) {
      (VoiceState.listening, _) => voice.heard.isEmpty
          ? (l?.voiceListening ?? 'Listening…')
          : voice.heard,
      (VoiceState.speaking, _) => l?.voiceSpeaking ?? 'Speaking…',
      (VoiceState.idle, null) => null,
      (VoiceState.idle, VoiceProblem.denied) => l?.voiceDenied ??
          'To talk, allow the microphone and speech recognition in Settings.',
      (VoiceState.idle, VoiceProblem.language) => l?.voiceLanguage ??
          'This phone can’t understand your language offline yet. You can still type.',
      (VoiceState.idle, VoiceProblem.failed) => l?.voiceFailed ??
          'The microphone didn’t start. Try again, or type instead.',
    };
    if (text == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(S.x5, S.x2, S.x5, 0),
      child: Row(children: [
        Expanded(
          child: Semantics(
            liveRegion: true,
            child: Text(text, style: F.cap.copyWith(color: p.ink2)),
          ),
        ),
        if (voice.state == VoiceState.idle &&
            voice.problem == VoiceProblem.denied)
          Pressable(
            onTap: Geolocator.openAppSettings,
            child: Text(l?.activityLiveOpenSettings ?? 'Open Settings',
                style: F.cap.copyWith(color: p.on(kCoachAccent))),
          ),
      ]),
    );
  }

  Widget _composer(BuildContext c, AppLocalizations? l) {
    final p = P.of(c);
    final voice = _voice;
    final on = voice != null && voice.state != VoiceState.idle;
    final mic = voice != null && !on && _input.text.trim().isEmpty;
    final off = _busy && !on;
    return Padding(
      padding: const EdgeInsets.fromLTRB(S.x4, S.x2, S.x4, S.x3),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(
          child: Container(
            padding:
                const EdgeInsets.symmetric(horizontal: S.x4, vertical: S.x2),
            decoration: BoxDecoration(
              color: p.card,
              borderRadius: R.rXl,
              border: Border.all(color: p.line),
            ),
            child: TextField(
              controller: _input,
              minLines: 1,
              maxLines: 4,
              style: F.body.copyWith(color: p.ink),
              cursorColor: p.on(kCoachAccent),
              textInputAction: TextInputAction.send,
              onSubmitted: (s) => unawaited(_send(s)),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                hintText: coachAskFieldText(l),
                hintStyle: F.body.copyWith(color: p.ink3),
              ),
            ),
          ),
        ),
        const SizedBox(width: S.x2),
        Pressable(
          semanticLabel: on
              ? (l?.stopwatchStop ?? 'Stop')
              : mic
                  ? (l?.buddyTalk ?? 'Talk')
                  : (l?.coachSendLabel ?? 'Send'),
          onTap: off
              ? null
              : on
                  ? _stopTalking
                  : mic
                      ? () {
                          _talking = true;
                          _listen();
                        }
                      : () => unawaited(_send(_input.text)),
          child: Container(
            width: S.tap,
            height: S.tap,
            decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: off ? p.card2 : p.fill(kCoachAccent)),
            child: Icon(
                on
                    ? LucideIcons.square
                    : mic
                        ? LucideIcons.mic
                        : LucideIcons.arrowUp,
                size: 20,
                color: off ? p.ink3 : p.inkOnFill),
          ),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext c) {
    final p = P.of(c);
    final l = AppLocalizations.of(c);
    final voice = _voice;
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: S.x4),
            child: NavBar(
              coachDisplayName(l),
              trailingWidth: S.tap * 2,
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                _icon(c, LucideIcons.squarePen, l?.coachNewChat ?? 'New chat',
                    _newChat),
                _icon(c, LucideIcons.settings2,
                    l?.settingsNavTitle ?? 'Settings', () async {
                  _stopTalking();
                  await Navigator.of(c).push(themedRoute(
                      (_) => const CoachSetup(),
                      name: 'CoachSetup'));
                }),
              ]),
            ),
          ),
          Expanded(
            child: ListView(controller: _scroll, padding: pad, children: [
              if (_lines.isEmpty) ..._empty(c, l),
              for (final x in _lines) _bubble(c, x),
              if (_busy)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: S.x3),
                    child: BuddyMascot(
                        size: 56, tone: buddyTone(), thinking: true),
                  ),
                ),
              if (_error case final error?)
                StatusCard(
                  l?.aiBriefingFailedTitle ?? 'That did not go through',
                  error,
                  fix: l?.coachTryAgainFix ?? 'Try again',
                  icon: LucideIcons.triangleAlert,
                  onFix: () => unawaited(_ask()),
                ),
            ]),
          ),
          if (voice != null) _voiceLine(c, voice, l),
          _composer(c, l),
        ]),
      ),
    );
  }
}
