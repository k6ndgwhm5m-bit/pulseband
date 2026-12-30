// YOUR AI BUDDY: the coach, with a name and a tone the person picks.
//
// It is the same coach underneath: same model, same read-only data access, same
// confirmation before anything is written. The name and tone are two saved
// settings that go into its prompt (`buddyPersona`), and nothing else changes.

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../coach/coach_prompt.dart'
    show BuddyTone, buddyNameClean, kBuddyNameMaxChars;
import '../../l10n/app_localizations.dart';
import '../../state/prefs.dart';
import '../../theme/theme_switcher.dart' show themedRoute;
import '../../voice/buddy_voice.dart';
import '../ui2.dart';
import 'buddy_mascot.dart';
import 'buddy_play.dart';
import 'buddy_poses.dart' show BuddyPosesScreen;
import 'coach.dart' show coachReady, kCoachAccent, openCoach;
import 'home_screen.dart' show pad;
import 'journal_compose.dart' show OsTextField;

/// The personality saved last, or null while none is chosen.
BuddyTone? buddyTone() =>
    BuddyTone.of(Prefs.getString(Prefs.coachBuddyTone, ''));

String _name() => buddyNameClean(Prefs.getString(Prefs.coachBuddyName, ''));

/// The buddy on Home, with the ways to use it: chat, talk, and positions.
///
/// Its name opens the buddy's own screen until it has one, then the chat (or
/// the choice of a model, when there is none yet).
class BuddyCard extends StatefulWidget {
  const BuddyCard({super.key});

  @override
  State<BuddyCard> createState() => _BuddyCardState();
}

class _BuddyCardState extends State<BuddyCard> {
  @override
  Widget build(BuildContext c) {
    final l = AppLocalizations.of(c);
    final name = _name();
    final ready = name.isNotEmpty && coachReady(c);
    final p = P.of(c);

    Future<void> open(Future<void> Function() to) async {
      await to();
      // The chat's menu can rename it too, so every way back rereads it.
      if (mounted) setState(() {});
    }

    Future<void> screen(Widget w, String route) =>
        Navigator.of(c).push(themedRoute((_) => w, name: route));

    Future<void> chat() => open(() => name.isNotEmpty
        ? openCoach(c)
        : screen(const BuddyScreen(), 'BuddyScreen'));

    return Column(children: [
      BuddyMascot(
        size: 132,
        tone: buddyTone(),
        semanticLabel: l?.buddyMascotLabel ?? 'Your buddy. Tap to play.',
      ),
      Pressable(
        onTap: chat,
        child: Column(children: [
          Text(name.isEmpty ? (l?.buddyTitle ?? 'Your AI buddy') : name,
              textAlign: TextAlign.center,
              style: F.t2.copyWith(color: p.ink)),
          Text(
            ready
                ? (l?.buddyCardAsk ??
                    'Ask about your sleep, recovery or training')
                : name.isEmpty
                    ? (l?.buddyCardSetUp ?? 'Give it a name and a personality')
                    : (l?.coachChooseModelFix ?? 'Choose a model'),
            textAlign: TextAlign.center,
            style: F.cap.copyWith(color: p.ink3),
          ),
        ]),
      ),
      const SizedBox(height: S.x2),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _way(c, LucideIcons.messageCircle, l?.buddyChat ?? 'Chat', chat),
          if (BuddyVoice.supported)
            _way(c, LucideIcons.mic, l?.buddyTalk ?? 'Talk',
                () => open(() => openCoach(c, talk: true))),
          _way(c, LucideIcons.personStanding, l?.buddyPoses ?? 'Poses',
              () => open(() => screen(
                  const BuddyPosesScreen(), 'BuddyPosesScreen'))),
          _way(c, LucideIcons.gamepad2, l?.buddyPlay ?? 'Play',
              () => open(() => screen(
                  const BuddyPlayScreen(), 'BuddyPlayScreen'))),
        ],
      ),
    ]);
  }

  /// One of the things to do with him.
  Widget _way(BuildContext c, IconData icon, String label, VoidCallback tap) {
    final p = P.of(c);
    return Expanded(
      child: Pressable(
        onTap: tap,
        child: Column(children: [
          Container(
            padding: const EdgeInsets.all(S.x3),
            decoration: BoxDecoration(color: p.card, shape: BoxShape.circle),
            child: Icon(icon, size: 20, color: p.on(kCoachAccent)),
          ),
          const SizedBox(height: S.x1),
          Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: F.cap.copyWith(color: p.ink)),
        ]),
      ),
    );
  }
}

class BuddyScreen extends StatefulWidget {
  /// Opened from the chat's own menu, so there is no "Start chatting" button.
  final bool fromChat;
  const BuddyScreen({super.key, this.fromChat = false});

  static const nameKey = ValueKey('buddy-name');

  @override
  State<BuddyScreen> createState() => _BuddyScreenState();
}

class _BuddyScreenState extends State<BuddyScreen> {
  late final TextEditingController _field =
      TextEditingController(text: Prefs.getString(Prefs.coachBuddyName, ''));
  BuddyTone? _tone = buddyTone();

  /// Settings whose newest write was refused, and each one's write count.
  final Set<String> _refused = {};
  final Map<String, int> _seq = {};

  @override
  void initState() {
    super.initState();
    _field.addListener(_onName);
  }

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  void _onName() {
    final text = _field.text;
    if (!_refused.contains(Prefs.coachBuddyName) &&
        text == Prefs.getString(Prefs.coachBuddyName, '')) {
      return;
    }
    _save(Prefs.coachBuddyName, text);
  }

  Future<void> _save(String key, String value) async {
    final seq = _seq[key] = (_seq[key] ?? 0) + 1;
    final ok = await Prefs.setStringAcked(key, value);
    if (!mounted || seq != _seq[key] || _refused.contains(key) == !ok) return;
    setState(() => ok ? _refused.remove(key) : _refused.add(key));
  }

  Widget _toneRow(BuildContext c, BuddyTone tone, String title, String sub) {
    final p = P.of(c);
    final on = _tone == tone;
    return Semantics(
      selected: on,
      child: Pressable(
        semanticLabel: '$title: $sub',
        onTap: () {
          setState(() => _tone = tone);
          _save(Prefs.coachBuddyTone, tone.name);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: S.x4, vertical: S.x3),
          child: Row(children: [
            Icon(on ? LucideIcons.circleCheck : LucideIcons.circle,
                size: 20, color: on ? p.on(kCoachAccent) : p.ink3),
            const SizedBox(width: S.x3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: F.body.copyWith(
                          color: p.ink, fontWeight: FontWeight.w600)),
                  Text(sub, style: F.cap.copyWith(color: p.ink3)),
                ],
              ),
            ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext c) {
    final p = P.of(c);
    final l = AppLocalizations.of(c);
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: S.x4),
            child: NavBar(l?.buddyTitle ?? 'Your AI buddy'),
          ),
          Expanded(
            child: ListView(padding: underHomeBar(c, pad), children: [
              const SizedBox(height: S.x4),
              Center(
                child: BuddyMascot(
                  size: 168,
                  tone: _tone,
                  semanticLabel:
                      l?.buddyMascotLabel ?? 'Your buddy. Tap to play.',
                ),
              ),
              const SizedBox(height: S.x4),
              OsTextField(
                fieldKey: BuddyScreen.nameKey,
                controller: _field,
                label: l?.buddyNameLabel ?? 'Name',
                hint: l?.buddyNameHint ?? 'e.g. Max',
                maxLength: kBuddyNameMaxChars,
              ),
              Section(
                l?.buddyToneTitle ?? 'Personality',
                Surface(
                  pad: const EdgeInsets.symmetric(vertical: S.x1),
                  child: Column(children: [
                    _toneRow(
                        c,
                        BuddyTone.friendly,
                        l?.buddyToneFriendly ?? 'Friendly',
                        l?.buddyToneFriendlySub ?? 'Warm and upbeat'),
                    _toneRow(c, BuddyTone.calm, l?.buddyToneCalm ?? 'Calm',
                        l?.buddyToneCalmSub ?? 'Gentle, no pressure'),
                    _toneRow(
                        c,
                        BuddyTone.tough,
                        l?.buddyToneTough ?? 'Tough trainer',
                        l?.buddyToneToughSub ?? 'Direct, pushes you'),
                  ]),
                ),
              ),
              const SizedBox(height: S.x3),
              Text(
                l?.buddyHelp ??
                    'Your buddy answers from your own numbers. The name and personality change how it talks, never the numbers. They are sent with each question to the model you chose.',
                style: F.cap.copyWith(color: p.ink3, height: 1.5),
              ),
              if (_refused.isNotEmpty) ...[
                const SizedBox(height: S.x3),
                StatusCard(
                  l?.aiBriefingFailedTitle ?? 'That did not go through',
                  l?.buddySaveFailed ??
                      'The change wasn’t saved. Make it again to retry.',
                  icon: LucideIcons.triangleAlert,
                ),
              ],
              if (!widget.fromChat) ...[
                const SizedBox(height: S.x4),
                BigButton(
                  coachReady(c)
                      ? (l?.buddyStart ?? 'Start chatting')
                      : (l?.coachChooseModelFix ?? 'Choose a model'),
                  icon: LucideIcons.sparkles,
                  color: kCoachAccent,
                  onTap: () => openCoach(c),
                ),
              ],
              const SizedBox(height: S.x5),
            ]),
          ),
        ]),
      ),
    );
  }
}
