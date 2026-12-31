// POSITIONS: the buddy shows one, and the phone's camera says how yours looks.
//
// The camera (pose_camera.dart) finds the joints on the phone and sends only
// their places here; `lib/pose/pose_check.dart` turns them
// into one short correction. Nothing of it is kept.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../l10n/app_localizations.dart';
import '../../pose/pose_check.dart';
import '../../state/prefs.dart';
import '../../theme/theme_switcher.dart' show themedRoute;
import '../../voice/buddy_voice.dart';
import '../ui2.dart';
import 'body_tests.dart' show BodyTestsScreen;
import 'buddy.dart' show buddyTone;
import 'buddy_stance.dart';
import 'coach.dart' show kCoachAccent;
import 'home_screen.dart' show pad;
import 'pose_camera.dart';

String stanceName(Stance s, AppLocalizations? l) => switch (s) {
      Stance.squat => l?.stanceSquat ?? 'Squat',
      Stance.lunge => l?.stanceLunge ?? 'Lunge',
      Stance.pushUp => l?.stancePushUp ?? 'Push-up',
      Stance.plank => l?.stancePlank ?? 'Plank',
      Stance.armsUp => l?.stanceArmsUp ?? 'Overhead press',
      Stance.tree => l?.stanceTree ?? 'Tree pose',
      Stance.forwardBend => l?.stanceForwardBend ?? 'Forward bend',
    };

String stanceHow(Stance s, AppLocalizations? l) => switch (s) {
      Stance.squat => l?.stanceSquatHow ??
          'Sit back as if onto a chair, chest up, heels on the floor.',
      Stance.lunge => l?.stanceLungeHow ??
          'Take a long step, then drop straight down until both knees bend.',
      Stance.pushUp => l?.stancePushUpHow ??
          'Keep one straight line from shoulders to heels as you go down.',
      Stance.plank => l?.stancePlankHow ??
          'Elbows under your shoulders, hips level, and hold.',
      Stance.armsUp => l?.stanceArmsUpHow ??
          'Push up from your shoulders until your arms are straight.',
      Stance.tree => l?.stanceTreeHow ??
          'Rest one foot against the other leg, stand tall, and hold.',
      Stance.forwardBend => l?.stanceForwardBendHow ??
          'Knees straight, then bend slowly from the hips towards your toes, and hold.',
    };

String poseCueText(PoseCue cue, AppLocalizations? l) => switch (cue) {
      PoseCue.noBody => l?.poseNoBody ?? 'I can’t see you yet',
      PoseCue.notAllSeen =>
        l?.poseNotAllSeen ?? 'Step back so I can see all of you',
      PoseCue.ready => l?.poseReady ?? 'Ready when you are',
      PoseCue.good => l?.poseGood ?? 'That’s it',
      PoseCue.goLower => l?.poseGoLower ?? 'Go a little lower',
      PoseCue.chestUp => l?.poseChestUp ?? 'Lift your chest',
      PoseCue.backUpright => l?.poseBackUpright ?? 'Keep your back upright',
      PoseCue.hipsUp => l?.poseHipsUp ?? 'Lift your hips',
      PoseCue.hipsDown => l?.poseHipsDown ?? 'Lower your hips',
      PoseCue.getDown => l?.poseGetDown ?? 'Get down into position',
      PoseCue.armsUp => l?.poseArmsUp ?? 'Raise both hands',
      PoseCue.armsStraight => l?.poseArmsStraight ?? 'Straighten your arms',
      PoseCue.liftFoot => l?.poseLiftFoot ?? 'Lift one foot',
      PoseCue.standTall => l?.poseStandTall ?? 'Stand up tall',
      PoseCue.kneesStraight => l?.poseKneesStraight ?? 'Straighten your knees',
      PoseCue.otherLeg => l?.poseOtherLeg ?? 'Stand on the other leg',
      PoseCue.sitDown => l?.poseSitDown ?? 'Sit down to begin',
      PoseCue.keepGoing => l?.poseKeepGoing ?? 'Keep going',
      PoseCue.feetHidden =>
        l?.poseFeetHidden ?? 'Step back so I can see your feet',
      PoseCue.turnSide => l?.poseTurnSide ?? 'Turn side-on to the phone',
    };

class BuddyPosesScreen extends StatefulWidget {
  const BuddyPosesScreen({super.key});

  @override
  State<BuddyPosesScreen> createState() => _BuddyPosesScreenState();
}

class _BuddyPosesScreenState extends State<BuddyPosesScreen> {
  Stance _stance = Stance.squat;

  Widget _choice(BuildContext c, Stance s) {
    final p = P.of(c);
    final l = AppLocalizations.of(c);
    final on = s == _stance;
    return Semantics(
      selected: on,
      child: Pressable(
        onTap: () => setState(() => _stance = s),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: S.x4, vertical: S.x2),
          decoration: BoxDecoration(
            color: on ? p.fill(kCoachAccent) : p.card,
            borderRadius: R.rPill,
          ),
          child: Text(stanceName(s, l),
              style: F.cap.copyWith(color: on ? p.inkOnFill : p.ink2)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext c) {
    final p = P.of(c);
    final l = AppLocalizations.of(c);
    final how = stanceHow(_stance, l);
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: S.x4),
            child: NavBar(l?.buddyPoses ?? 'Poses'),
          ),
          Expanded(
            child: ListView(padding: underHomeBar(c, pad), children: [
              const SizedBox(height: S.x4),
              Center(
                child: BuddyStance(
                  size: 260,
                  stance: _stance,
                  tone: buddyTone(),
                  semanticLabel: stanceName(_stance, l),
                ),
              ),
              const SizedBox(height: S.x4),
              Text(how,
                  textAlign: TextAlign.center,
                  style: F.body.copyWith(color: p.ink2, height: 1.45)),
              const SizedBox(height: S.x5),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: S.x2,
                children: [for (final s in Stance.values) _choice(c, s)],
              ),
              if (poseCameraSupported) ...[
                const SizedBox(height: S.x5),
                BigButton(
                  l?.poseCheck ?? 'Check my position',
                  icon: LucideIcons.camera,
                  color: kCoachAccent,
                  onTap: () => Navigator.of(c).push(themedRoute(
                      (_) => PoseCameraScreen(stance: _stance),
                      name: 'PoseCameraScreen')),
                ),
                const SizedBox(height: S.x2),
                BigButton(
                  l?.bodyTests ?? 'Body tests',
                  soft: true,
                  color: kCoachAccent,
                  onTap: () => Navigator.of(c).push(themedRoute(
                      (_) => const BodyTestsScreen(),
                      name: 'BodyTestsScreen')),
                ),
                const SizedBox(height: S.x3),
                Text(
                  l?.poseNote ??
                      'The picture stays on your phone and is never saved. This is a rough guide, not medical advice. Stop if anything hurts.',
                  textAlign: TextAlign.center,
                  style: F.cap.copyWith(color: p.ink3, height: 1.45),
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

class PoseCameraScreen extends StatefulWidget {
  final Stance stance;
  const PoseCameraScreen({super.key, required this.stance});

  @override
  State<PoseCameraScreen> createState() => _PoseCameraScreenState();
}

class _PoseCameraScreenState extends State<PoseCameraScreen> {
  /// The same correction is said again only after this long.
  static const int _sayAgainMs = 6000;

  late final _coach = PoseCoach(widget.stance);
  final _voice = BuddyVoice();
  bool _aloud = Prefs.getBool(Prefs.poseVoice, true);
  PoseCue? _said;
  int _saidAt = 0;

  @override
  void dispose() {
    _voice.dispose();
    super.dispose();
  }

  void _onBody(Body? body, int atMs) {
    final (cue, reps, held) = (_coach.cue, _coach.reps, _coach.heldMs ~/ 1000);
    _coach.add(body, atMs);
    if (_coach.reps > reps) _sayCount();
    _say(atMs);
    if (cue != _coach.cue ||
        reps != _coach.reps ||
        held != _coach.heldMs ~/ 1000) {
      setState(() {});
    }
  }

  void _sayCount() {
    if (!_aloud) return;
    unawaited(_voice.speak('${_coach.reps}',
        AppLocalizations.of(context)?.localeName ?? 'en'));
  }

  void _say(int now) {
    if (!_aloud || _voice.state != VoiceState.idle) return;
    final cue = _coach.cue;
    // Nobody in the picture, or simply between two repetitions: say nothing.
    if (cue == PoseCue.noBody || cue == PoseCue.ready) return;
    // "That's it" once each time they get there; a correction again if it
    // still holds.
    if (cue == _said && (cue == PoseCue.good || now - _saidAt < _sayAgainMs)) {
      return;
    }
    _said = cue;
    _saidAt = now;
    final l = AppLocalizations.of(context);
    unawaited(_voice.speak(poseCueText(cue, l), l?.localeName ?? 'en'));
  }

  @override
  Widget build(BuildContext c) {
    final p = P.of(c);
    final l = AppLocalizations.of(c);
    final cue = _coach.cue;
    final held = widget.stance.held;
    final count = held ? _coach.heldMs ~/ 1000 : _coach.reps;
    final right = cue == PoseCue.good;
    return PoseCameraFrame(
      onBody: _onBody,
      onAloud: (on) {
        _aloud = on;
        if (!on) _voice.stop();
      },
      right: right,
      bottom: Container(
        padding: const EdgeInsets.all(S.x4),
        decoration: BoxDecoration(color: p.card, borderRadius: R.rXl),
        child: Row(children: [
          BuddyStance(size: 72, stance: widget.stance, tone: buddyTone()),
          const SizedBox(width: S.x3),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  liveRegion: true,
                  child: Text(poseCueText(cue, l),
                      style: F.t2
                          .copyWith(color: right ? p.on(C.green) : p.ink)),
                ),
                if (cue.unseen)
                  Text(
                    widget.stance.sideOn
                        ? (l?.poseSideOn ??
                            'Stand the phone up and turn side-on to it')
                        : (l?.poseFacing ?? 'Stand the phone up and face it'),
                    style: F.cap.copyWith(color: p.ink3),
                  ),
              ],
            ),
          ),
          if (count > 0) ...[
            const SizedBox(width: S.x3),
            Column(mainAxisSize: MainAxisSize.min, children: [
              Text('$count', style: F.t1.copyWith(color: p.ink)),
              Text(
                  held
                      ? (l?.poseSeconds ?? 'seconds')
                      : (l?.poseReps ?? 'reps'),
                  style: F.cap.copyWith(color: p.ink3)),
            ]),
          ],
        ]),
      ),
    );
  }
}
