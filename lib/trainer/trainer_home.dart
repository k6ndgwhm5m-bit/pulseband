// The trainer app's first start and its one page: him, and what to do with him.

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../coach/coach_name.dart';
import '../coach/coach_prompt.dart' show kBuddyNameMaxChars;
import '../l10n/app_localizations.dart';
import '../state/prefs.dart';
import '../theme/theme_switcher.dart' show themedRoute;
import '../ui2/screens/buddy.dart' show BuddyScreen, buddyTone;
import '../ui2/screens/buddy_mascot.dart';
import '../ui2/screens/buddy_play.dart';
import '../ui2/screens/buddy_poses.dart' show BuddyPosesScreen;
import '../ui2/screens/coach.dart' show CoachSetup, coachReady, kCoachAccent;
import '../ui2/screens/home_screen.dart' show pad;
import '../ui2/screens/journal_compose.dart' show OsTextField;
import '../ui2/screens/muscles.dart';
import '../ui2/ui2.dart';
import '../voice/buddy_voice.dart';
import 'trainer_chat.dart';
import 'trainer_workout.dart';

/// The start page until a body is chosen, then his page.
class TrainerGate extends StatefulWidget {
  const TrainerGate({super.key});

  @override
  State<TrainerGate> createState() => _TrainerGateState();
}

class _TrainerGateState extends State<TrainerGate> {
  bool _ready = Prefs.getString(Prefs.muscleBody, '').isNotEmpty;

  @override
  Widget build(BuildContext c) => _ready
      ? const TrainerHome()
      : TrainerStart(onDone: () => setState(() => _ready = true));
}

class TrainerStart extends StatefulWidget {
  final VoidCallback onDone;
  const TrainerStart({super.key, required this.onDone});

  @override
  State<TrainerStart> createState() => _TrainerStartState();
}

class _TrainerStartState extends State<TrainerStart> {
  final _name =
      TextEditingController(text: Prefs.getString(Prefs.coachBuddyName, ''));
  bool? _woman;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _go() {
    Prefs.setString(Prefs.coachBuddyName, _name.text);
    Prefs.setString(Prefs.muscleBody, _woman! ? 'female' : 'male');
    coachNameChanged.value++;
    widget.onDone();
  }

  Widget _body(BuildContext c, bool woman, String label) {
    final p = P.of(c);
    final on = _woman == woman;
    return Expanded(
      child: Semantics(
        selected: on,
        child: Pressable(
          semanticLabel: label,
          onTap: () => setState(() => _woman = woman),
          child: Container(
            padding: const EdgeInsets.all(S.x4),
            decoration: BoxDecoration(
              color: p.card,
              borderRadius: R.rXl,
              border: Border.all(
                  width: 2, color: on ? p.fill(kCoachAccent) : p.card),
            ),
            child: Column(children: [
              SizedBox(height: 200, child: BodyFigure(woman: woman, back: false)),
              const SizedBox(height: S.x3),
              Text(label, style: F.body.copyWith(color: p.ink)),
            ]),
          ),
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
        child: ListView(padding: underHomeBar(c, pad), children: [
          const SizedBox(height: S.x5),
          Center(
            child: BuddyMascot(
              size: 140,
              semanticLabel: l?.buddyMascotLabel ?? 'Your buddy. Tap to play.',
            ),
          ),
          const SizedBox(height: S.x4),
          Text(l?.trainerHello ?? 'Meet your trainer',
              textAlign: TextAlign.center, style: F.t1.copyWith(color: p.ink)),
          const SizedBox(height: S.x5),
          OsTextField(
            controller: _name,
            label: l?.buddyNameLabel ?? 'Name',
            hint: l?.buddyNameHint ?? 'e.g. Max',
            maxLength: kBuddyNameMaxChars,
          ),
          const SizedBox(height: S.x4),
          Text(l?.muscleChoose ?? 'Choose a body',
              style: F.cap.copyWith(color: p.ink3)),
          const SizedBox(height: S.x2),
          Row(children: [
            _body(c, false, l?.muscleMan ?? 'Male'),
            const SizedBox(width: S.x3),
            _body(c, true, l?.muscleWoman ?? 'Female'),
          ]),
          const SizedBox(height: S.x5),
          BigButton(l?.actionContinue ?? 'Continue',
              color: kCoachAccent, onTap: _woman == null ? null : _go),
          const SizedBox(height: S.x5),
        ]),
      ),
    );
  }
}

class TrainerHome extends StatefulWidget {
  const TrainerHome({super.key});

  @override
  State<TrainerHome> createState() => _TrainerHomeState();
}

class _TrainerHomeState extends State<TrainerHome> {
  Future<void> _open(Widget w) async {
    await Navigator.of(context)
        .push(themedRoute((_) => w, name: w.runtimeType.toString()));
    // His name and looks can change on the way.
    if (mounted) setState(() {});
  }

  Future<void> _chat({bool talk = false}) async {
    await openTrainerChat(context, talk: talk);
    if (mounted) setState(() {});
  }

  Widget _way(BuildContext c, IconData icon, String label, VoidCallback tap) {
    final p = P.of(c);
    return Expanded(
      child: Pressable(
        onTap: tap,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: S.x3, vertical: S.x5),
          decoration: BoxDecoration(color: p.card, borderRadius: R.rLg),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, size: 24, color: p.on(kCoachAccent)),
            const SizedBox(height: S.x2),
            Text(label,
                textAlign: TextAlign.center,
                style: F.body.copyWith(color: p.ink)),
          ]),
        ),
      ),
    );
  }

  Widget _link(BuildContext c, String text, VoidCallback tap) => Center(
        child: Pressable(
          onTap: tap,
          child: Text(text, style: F.cap.copyWith(color: P.of(c).ink3)),
        ),
      );

  @override
  Widget build(BuildContext c) {
    final p = P.of(c);
    final l = AppLocalizations.of(c);
    final name = savedBuddyName();
    final ready = coachReady(c);
    final ways = [
      _way(c, LucideIcons.messageCircle, l?.buddyChat ?? 'Chat', _chat),
      if (BuddyVoice.supported)
        _way(c, LucideIcons.mic, l?.buddyTalk ?? 'Talk',
            () => _chat(talk: true)),
      _way(c, LucideIcons.personStanding, l?.buddyPoses ?? 'Poses',
          () => _open(const BuddyPosesScreen())),
      _way(c, LucideIcons.gamepad2, l?.buddyPlay ?? 'Play',
          () => _open(const BuddyPlayScreen())),
      _way(c, LucideIcons.dumbbell, l?.muscleTitle ?? 'Muscles',
          () => _open(const MusclesScreen())),
    ];
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        bottom: false,
        child: ListView(padding: underHomeBar(c, pad), children: [
          const SizedBox(height: S.x6),
          Center(
            child: BuddyMascot(
              size: 200,
              tone: buddyTone(),
              semanticLabel: l?.buddyMascotLabel ?? 'Your buddy. Tap to play.',
            ),
          ),
          const SizedBox(height: S.x4),
          Text(name.isEmpty ? 'Pip' : name,
              textAlign: TextAlign.center, style: F.t1.copyWith(color: p.ink)),
          const SizedBox(height: S.x1),
          Text(l?.trainerCardAsk ?? 'Ask about exercises, workouts or food',
              textAlign: TextAlign.center,
              style: F.cap.copyWith(color: p.ink3)),
          const SizedBox(height: S.x5),
          BigButton(l?.logWorkout ?? 'Workout',
              icon: LucideIcons.play,
              color: kCoachAccent,
              onTap: () => _open(const TrainerWorkoutScreen())),
          const SizedBox(height: S.x3),
          for (var i = 0; i < ways.length; i += 2)
            Padding(
              padding: const EdgeInsets.only(bottom: S.x3),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ways[i],
                    if (i + 1 < ways.length) ...[
                      const SizedBox(width: S.x3),
                      ways[i + 1],
                    ],
                  ],
                ),
              ),
            ),
          const SizedBox(height: S.x2),
          _link(c, l?.buddyMenuTitle ?? 'Name and personality',
              () => _open(const BuddyScreen(fromChat: true))),
          if (!ready)
            _link(c, l?.coachChooseModelFix ?? 'Choose a model',
                () => _open(const CoachSetup())),
          const SizedBox(height: S.x5),
        ]),
      ),
    );
  }
}
