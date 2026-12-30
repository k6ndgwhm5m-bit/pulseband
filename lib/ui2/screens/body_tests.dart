// BODY TESTS: balance, strength and flexibility in front of the phone's camera.
//
// `lib/pose/body_test.dart` does the measuring, `lib/pose/body_test_log.dart`
// keeps the numbers. A result is compared with the person's own earlier ones
// and with nothing else: there are no grades and no averages here.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../l10n/app_localizations.dart';
import '../../pose/body_test.dart';
import '../../pose/body_test_log.dart';
import '../../pose/pose_check.dart';
import '../../state/prefs.dart';
import '../../theme/theme_switcher.dart' show themedRoute;
import '../../voice/buddy_voice.dart';
import '../profile/profile.dart' show SetRow, settingsGroup;
import '../ui2.dart';
import 'buddy.dart' show buddyTone;
import 'buddy_poses.dart' show poseCueText, stanceHow, stanceName;
import 'buddy_stance.dart';
import 'coach.dart' show kCoachAccent;
import 'home_screen.dart' show pad;
import 'pose_camera.dart';

String bodyTestName(BodyTest t, AppLocalizations? l) => switch (t) {
      BodyTest.balanceLeft => l?.bodyTestBalanceLeft ?? 'Balance on left leg',
      BodyTest.balanceRight =>
        l?.bodyTestBalanceRight ?? 'Balance on right leg',
      BodyTest.chairStand => l?.bodyTestChair ?? '30-second chair stand',
      BodyTest.pushUps => l?.bodyTestPushUps ?? 'Push-ups',
      BodyTest.plank => stanceName(Stance.plank, l),
      BodyTest.wallSit => l?.bodyTestWallSit ?? 'Wall sit',
      BodyTest.overheadSquat => l?.bodyTestSquat ?? 'Overhead squat',
      BodyTest.shoulderRaise => l?.bodyTestShoulder ?? 'Shoulder raise',
      BodyTest.forwardBend => stanceName(Stance.forwardBend, l),
    };

String bodyTestHow(BodyTest t, AppLocalizations? l) => switch (t) {
      BodyTest.balanceLeft || BodyTest.balanceRight => l?.bodyTestBalanceHow ??
          'Stand near a wall, in case you need it. Lift the other foot and hold for up to 60 seconds.',
      BodyTest.chairStand => l?.bodyTestChairHow ??
          'Use a firm chair against a wall and cross your arms. Stand up fully and sit down again as often as you can in 30 seconds.',
      BodyTest.pushUps => l?.bodyTestPushUpsHow ??
          'Do as many as you can in good form. The test ends when you stop for a few seconds.',
      BodyTest.plank => stanceHow(Stance.plank, l),
      BodyTest.wallSit => l?.bodyTestWallSitHow ??
          'Lean your back on a wall, slide down until your knees are bent like on a chair, and hold.',
      BodyTest.overheadSquat => l?.bodyTestSquatHow ??
          'Hold both arms straight up and do three slow squats, as deep as is comfortable.',
      BodyTest.shoulderRaise => l?.bodyTestShoulderHow ??
          'Raise both straight arms in front of you and up as far as they go, and hold. Do not lean back.',
      BodyTest.forwardBend => stanceHow(Stance.forwardBend, l),
    };

String bodyTestTip(BodyTest t, AppLocalizations? l) => switch (t) {
      BodyTest.balanceLeft || BodyTest.balanceRight => l?.bodyTestBalanceTip ??
          'To get steadier, stand on one leg for a moment every day, for example while brushing your teeth.',
      BodyTest.chairStand => l?.bodyTestChairTip ??
          'To get stronger, stand up from chairs without using your hands.',
      BodyTest.pushUps => l?.bodyTestPushUpsTip ??
          'If full push-ups are hard, practise with your hands on a table or a wall.',
      BodyTest.plank => l?.bodyTestPlankTip ??
          'Several short holds in good form build up to one long one.',
      BodyTest.wallSit => l?.bodyTestWallSitTip ??
          'Add a few seconds each time. Stay a little higher if your knees complain.',
      BodyTest.overheadSquat => l?.bodyTestSquatTip ??
          'Good form. Keep it with slow squats a few times a week.',
      BodyTest.shoulderRaise => l?.bodyTestShoulderTip ??
          'To move more freely, slide your arms up a wall slowly, ten times.',
      BodyTest.forwardBend => l?.bodyTestBendTip ??
          'To get looser, bend slowly while breathing out. Do not bounce.',
    };

String _note(SquatNote n, AppLocalizations? l) => switch (n) {
      SquatNote.deeper => l?.bodyTestSquatDeeper ??
          'You stopped fairly high. Practise sitting down to a chair and up again.',
      SquatNote.chest => l?.bodyTestSquatChest ??
          'Your chest tipped forward. Go slower and look straight ahead.',
      SquatNote.arms => l?.bodyTestSquatArms ??
          'Your arms came forward. Stretch your shoulders and upper back.',
    };

String _unit(TestUnit u, AppLocalizations? l) => switch (u) {
      TestUnit.seconds => l?.poseSeconds ?? 'seconds',
      TestUnit.reps => l?.poseReps ?? 'reps',
      TestUnit.degrees => l?.bodyTestDegrees ?? 'degrees',
    };

String _with(int value, BodyTest t, AppLocalizations? l) =>
    t.unit == TestUnit.degrees ? '$value°' : '$value ${_unit(t.unit, l)}';

IconData _icon(BodyTest t) => switch (t.area) {
      TestArea.balance => LucideIcons.footprints,
      TestArea.strength => LucideIcons.dumbbell,
      TestArea.flexibility => LucideIcons.personStanding,
    };

/// Every test, with the last result of each.
class BodyTestsScreen extends StatefulWidget {
  const BodyTestsScreen({super.key});

  @override
  State<BodyTestsScreen> createState() => _BodyTestsScreenState();
}

class _BodyTestsScreenState extends State<BodyTestsScreen> {
  Future<void> _open(BodyTest t) async {
    await Navigator.of(context).push(
        themedRoute((_) => BodyTestPage(test: t), name: 'BodyTestPage'));
    // There may be a new result.
    if (mounted) setState(() {});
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
            child: NavBar(l?.bodyTests ?? 'Body tests'),
          ),
          Expanded(
            child: ListView(padding: underHomeBar(c, pad), children: [
              for (final area in TestArea.values) ...[
                const SizedBox(height: S.x5),
                settingsGroup(
                    c,
                    switch (area) {
                      TestArea.balance => l?.bodyTestsBalance ?? 'Balance',
                      TestArea.strength => l?.bodyTestsStrength ?? 'Strength',
                      TestArea.flexibility =>
                        l?.bodyTestsFlexibility ?? 'Flexibility',
                    },
                    [
                      for (final t in BodyTest.values)
                        if (t.area == area)
                          SetRow(_icon(t), kCoachAccent, bodyTestName(t, l),
                              value: switch (BodyTestLog.of(t).lastOrNull) {
                                final r? => _with(r.value, t, l),
                                null => '',
                              },
                              onTap: () => _open(t)),
                    ]),
              ],
              const SizedBox(height: S.x4),
              Text(
                l?.bodyTestsNote ??
                    'Results are the camera’s estimate, for comparing with your own earlier ones. They stay on your phone, and no picture is saved. This is not a medical test. Stop if anything hurts.',
                textAlign: TextAlign.center,
                style: F.cap.copyWith(color: p.ink3, height: 1.45),
              ),
              const SizedBox(height: S.x5),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// One test: how it goes, and the earlier results.
class BodyTestPage extends StatefulWidget {
  final BodyTest test;
  const BodyTestPage({super.key, required this.test});

  @override
  State<BodyTestPage> createState() => _BodyTestPageState();
}

class _BodyTestPageState extends State<BodyTestPage> {
  Future<void> _start() async {
    await Navigator.of(context).push(themedRoute(
        (_) => BodyTestCameraScreen(test: widget.test),
        name: 'BodyTestCameraScreen'));
    if (mounted) setState(() {});
  }

  Widget _figure(BuildContext c, String label, int value) {
    final p = P.of(c);
    final l = AppLocalizations.of(c);
    return Expanded(
      child: Column(children: [
        Text(_with(value, widget.test, l),
            textAlign: TextAlign.center, style: F.t2.copyWith(color: p.ink)),
        const SizedBox(height: S.x1),
        Text(label, style: F.cap.copyWith(color: p.ink3)),
      ]),
    );
  }

  @override
  Widget build(BuildContext c) {
    final p = P.of(c);
    final l = AppLocalizations.of(c);
    final t = widget.test;
    final log = BodyTestLog.of(t);
    final best = BodyTestLog.best(t);
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: S.x4),
            child: NavBar(bodyTestName(t, l)),
          ),
          Expanded(
            child: ListView(padding: underHomeBar(c, pad), children: [
              const SizedBox(height: S.x4),
              Center(
                child: BuddyStance(size: 200, stance: t.shown, tone: buddyTone()),
              ),
              const SizedBox(height: S.x4),
              Text(bodyTestHow(t, l),
                  textAlign: TextAlign.center,
                  style: F.body.copyWith(color: p.ink2, height: 1.45)),
              const SizedBox(height: S.x3),
              Text(
                t.sideOn
                    ? (l?.poseSideOn ??
                        'Stand the phone up and turn side-on to it')
                    : (l?.poseFacing ?? 'Stand the phone up and face it'),
                textAlign: TextAlign.center,
                style: F.cap.copyWith(color: p.ink3),
              ),
              if (poseCameraSupported) ...[
                const SizedBox(height: S.x5),
                BigButton(l?.bodyTestStart ?? 'Start test',
                    icon: LucideIcons.camera,
                    color: kCoachAccent,
                    onTap: _start),
              ],
              if (log.isNotEmpty && best != null) ...[
                const SizedBox(height: S.x5),
                Surface(
                  child: Row(children: [
                    _figure(c, l?.bodyTestLast ?? 'Last', log.last.value),
                    _figure(c, l?.bodyTestBest ?? 'Best', best),
                  ]),
                ),
                const SizedBox(height: S.x4),
                Surface(
                  child: Column(children: [
                    for (final r in log.reversed.take(10))
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: S.x1),
                        child: Row(children: [
                          Expanded(
                            child: Text(
                                DateFormat.yMMMd(l?.localeName).format(r.at),
                                style: F.body.copyWith(color: p.ink2)),
                          ),
                          Text(_with(r.value, t, l),
                              style: F.body.copyWith(color: p.ink)),
                        ]),
                      ),
                  ]),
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

/// The test itself, in front of the camera.
class BodyTestCameraScreen extends StatefulWidget {
  final BodyTest test;
  const BodyTestCameraScreen({super.key, required this.test});

  @override
  State<BodyTestCameraScreen> createState() => _BodyTestCameraScreenState();
}

class _BodyTestCameraScreenState extends State<BodyTestCameraScreen> {
  /// The same correction is said again only after this long.
  static const int _sayAgainMs = 6000;

  late var _run = BodyTestRun(widget.test);
  final _voice = BuddyVoice();
  bool _aloud = Prefs.getBool(Prefs.poseVoice, true);

  /// The last result before this one, to compare with.
  int? _before;
  PoseCue? _said;
  int _saidAt = 0;

  @override
  void initState() {
    super.initState();
    _before = BodyTestLog.of(widget.test).lastOrNull?.value;
  }

  @override
  void dispose() {
    _voice.dispose();
    super.dispose();
  }

  void _onBody(Body? body, int atMs) {
    final r = _run;
    if (r.phase == TestPhase.done) return;
    final (phase, cue, value, left) = (r.phase, r.cue, r.value, r.secondsLeft);
    r.add(body, atMs);
    if (r.phase == TestPhase.done) {
      _done();
    } else if (r.phase != phase) {
      final l = AppLocalizations.of(context);
      if (r.phase == TestPhase.count) {
        _speak(l?.bodyTestReady ?? 'Get ready');
      } else if (r.phase == TestPhase.go) {
        _speak(l?.bodyTestGo ?? 'Go');
      }
    } else {
      _guide(value, atMs);
    }
    if (r.phase != phase ||
        r.cue != cue ||
        r.value != value ||
        r.secondsLeft != left) {
      setState(() {});
    }
  }

  void _speak(String text) {
    if (!_aloud) return;
    unawaited(_voice.speak(
        text, AppLocalizations.of(context)?.localeName ?? 'en'));
  }

  /// Each repetition, every tenth second, and otherwise what to correct.
  void _guide(int before, int atMs) {
    final r = _run;
    if (r.phase == TestPhase.count) return;
    if (r.phase == TestPhase.go && r.value > before) {
      if (r.test.unit == TestUnit.reps ||
          r.test.unit == TestUnit.seconds && r.value % 10 == 0) {
        return _speak('${r.value}');
      }
    }
    if (_voice.state != VoiceState.idle) return;
    final cue = r.cue;
    if (cue == PoseCue.noBody ||
        cue == PoseCue.ready ||
        cue == PoseCue.keepGoing) {
      return;
    }
    // Before the start only what keeps the test from starting is said.
    if (r.phase == TestPhase.find && cue != PoseCue.notAllSeen) return;
    if (cue == _said && (cue == PoseCue.good || atMs - _saidAt < _sayAgainMs)) {
      return;
    }
    _said = cue;
    _saidAt = atMs;
    _speak(poseCueText(cue, AppLocalizations.of(context)));
  }

  void _done() {
    final l = AppLocalizations.of(context);
    final result = _run.result;
    if (result == null) return _speak(_nothing(l));
    BodyTestLog.add(widget.test, result, DateTime.now());
    _speak('$result ${_unit(widget.test.unit, l)}');
  }

  String _nothing(AppLocalizations? l) =>
      l?.bodyTestNothing ??
      'I could not measure that one. Keep all of you in the picture and try again.';

  void _again() => setState(() {
        _before = BodyTestLog.of(widget.test).lastOrNull?.value;
        _said = null;
        _run = BodyTestRun(widget.test);
      });

  Widget _result(BuildContext c) {
    final p = P.of(c);
    final l = AppLocalizations.of(c);
    final t = widget.test;
    final result = _run.result;
    final before = _before;
    final tips = _run.notes.isEmpty
        ? [bodyTestTip(t, l)]
        : [for (final n in _run.notes) _note(n, l)];
    return Column(mainAxisSize: MainAxisSize.min, children: [
      if (result == null)
        Text(_nothing(l),
            textAlign: TextAlign.center,
            style: F.body.copyWith(color: p.ink, height: 1.45))
      else ...[
        Text(bodyTestName(t, l), style: F.cap.copyWith(color: p.ink3)),
        Text(t.unit == TestUnit.degrees ? '$result°' : '$result',
            style: F.n60.copyWith(color: p.ink)),
        Text(
            [
              if (t.unit != TestUnit.degrees) _unit(t.unit, l),
              if (before != null)
                '${l?.bodyTestLast ?? 'Last'}: ${_with(before, t, l)}',
            ].join(' · '),
            style: F.cap.copyWith(color: p.ink3)),
        const SizedBox(height: S.x3),
        for (final tip in tips)
          Text(tip,
              textAlign: TextAlign.center,
              style: F.body.copyWith(color: p.ink2, height: 1.45)),
      ],
      const SizedBox(height: S.x4),
      Row(children: [
        Expanded(
          child: BigButton(l?.homeTryAgain ?? 'Try again',
              soft: true, color: kCoachAccent, onTap: _again),
        ),
        const SizedBox(width: S.x3),
        Expanded(
          child: BigButton(l?.actionDone ?? 'Done',
              color: kCoachAccent, onTap: () => Navigator.of(c).pop()),
        ),
      ]),
    ]);
  }

  Widget _live(BuildContext c) {
    final p = P.of(c);
    final l = AppLocalizations.of(c);
    final r = _run;
    final t = widget.test;
    final counting = r.phase == TestPhase.count;
    final going = r.phase == TestPhase.go;
    final left = r.secondsLeft;
    final lost = r.cue == PoseCue.noBody || r.cue == PoseCue.notAllSeen;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        BuddyStance(size: 72, stance: t.shown, tone: buddyTone()),
        const SizedBox(width: S.x3),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                liveRegion: true,
                child: Text(
                    counting
                        ? (l?.bodyTestReady ?? 'Get ready')
                        : poseCueText(r.cue, l),
                    style: F.t2.copyWith(
                        color: going && r.cue == PoseCue.good
                            ? p.on(C.green)
                            : p.ink)),
              ),
              if (lost)
                Text(
                  t.sideOn
                      ? (l?.poseSideOn ??
                          'Stand the phone up and turn side-on to it')
                      : (l?.poseFacing ?? 'Stand the phone up and face it'),
                  style: F.cap.copyWith(color: p.ink3),
                )
              else if (going && left != null)
                Text('$left ${_unit(TestUnit.seconds, l)}',
                    style: F.cap.copyWith(color: p.ink3)),
            ],
          ),
        ),
        const SizedBox(width: S.x3),
        if (counting && left != null)
          Text('$left', style: F.n48.copyWith(color: p.ink))
        else if (going)
          Column(mainAxisSize: MainAxisSize.min, children: [
            Text(t.unit == TestUnit.degrees ? '${r.value}°' : '${r.value}',
                style: F.t1.copyWith(color: p.ink)),
            if (t.unit != TestUnit.degrees)
              Text(_unit(t.unit, l), style: F.cap.copyWith(color: p.ink3)),
          ]),
      ]),
      if (going && t.openEnded) ...[
        const SizedBox(height: S.x3),
        BigButton(l?.activitySummaryFinish ?? 'Finish',
            soft: true,
            color: kCoachAccent,
            onTap: () => setState(() {
                  _run.finish();
                  _done();
                })),
      ],
    ]);
  }

  @override
  Widget build(BuildContext c) {
    final p = P.of(c);
    final done = _run.phase == TestPhase.done;
    return PoseCameraFrame(
      onBody: _onBody,
      onAloud: (on) {
        _aloud = on;
        if (!on) _voice.stop();
      },
      right: _run.phase == TestPhase.go &&
          (_run.cue == PoseCue.good || _run.cue == PoseCue.keepGoing),
      bottom: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(S.x4),
        decoration: BoxDecoration(color: p.card, borderRadius: R.rXl),
        child: done ? _result(c) : _live(c),
      ),
    );
  }
}
