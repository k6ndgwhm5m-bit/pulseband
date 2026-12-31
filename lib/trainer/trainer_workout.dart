// A short guided workout: the buddy shows each move while the clock runs.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../gps/screen_wake.dart';
import '../l10n/app_localizations.dart';
import '../pose/pose_check.dart' show Stance;
import '../ui2/screens/buddy.dart' show buddyTone;
import '../ui2/screens/buddy_mascot.dart';
import '../ui2/screens/buddy_poses.dart' show stanceHow, stanceName;
import '../ui2/screens/buddy_stance.dart';
import '../ui2/screens/coach.dart' show kCoachAccent;
import '../ui2/screens/home_screen.dart' show pad;
import '../ui2/ui2.dart';

const List<Stance> kWorkoutMoves = [
  Stance.squat,
  Stance.pushUp,
  Stance.lunge,
  Stance.plank,
  Stance.armsUp,
];

enum StepKind { ready, work, rest }

typedef WorkoutStep = ({StepKind kind, Stance move, int seconds});

/// Get ready, then every move [rounds] times with a rest between two moves and
/// none after the last.
List<WorkoutStep> workoutSteps(int rounds) {
  final moves = [for (var r = 0; r < rounds; r++) ...kWorkoutMoves];
  return [
    (kind: StepKind.ready, move: moves.first, seconds: 5),
    for (var i = 0; i < moves.length; i++) ...[
      if (i > 0) (kind: StepKind.rest, move: moves[i], seconds: 15),
      (kind: StepKind.work, move: moves[i], seconds: 30),
    ],
  ];
}

int workoutMinutes(int rounds) =>
    (workoutSteps(rounds).fold(0, (sum, s) => sum + s.seconds) / 60).round();

class TrainerWorkoutScreen extends StatefulWidget {
  const TrainerWorkoutScreen({super.key});

  @override
  State<TrainerWorkoutScreen> createState() => _TrainerWorkoutScreenState();
}

class _TrainerWorkoutScreenState extends State<TrainerWorkoutScreen>
    with WidgetsBindingObserver {
  static const _wake = 'trainer-workout';

  int _rounds = 2;

  /// Empty until it is started.
  List<WorkoutStep> _steps = const [];
  int _at = 0;
  int _left = 0;
  Timer? _timer;

  bool get _started => _steps.isNotEmpty;
  bool get _done => _started && _at >= _steps.length;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pause();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // A call or another app: it waits instead of running on unseen.
    if (state == AppLifecycleState.paused && _timer != null) {
      setState(_pause);
    }
  }

  void _pause() {
    _timer?.cancel();
    _timer = null;
    unawaited(ScreenWake.releaseOwner(_wake));
  }

  void _run() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    unawaited(ScreenWake.hold(_wake));
  }

  void _start() => setState(() {
        _steps = workoutSteps(_rounds);
        _at = 0;
        _left = _steps.first.seconds;
        _run();
      });

  void _tick() {
    if (!mounted) return;
    if (_left > 1) {
      setState(() => _left--);
    } else {
      _next();
    }
  }

  void _next() {
    HapticFeedback.mediumImpact();
    setState(() {
      _at++;
      if (_done) {
        _pause();
      } else {
        _left = _steps[_at].seconds;
        // Skipping while it waits stays waiting.
        if (_timer != null) _run();
      }
    });
  }

  void _stop() => setState(() {
        _pause();
        _steps = const [];
      });

  Widget _length(BuildContext c, int rounds, AppLocalizations? l) {
    final p = P.of(c);
    final on = rounds == _rounds;
    final m = workoutMinutes(rounds);
    return Semantics(
      selected: on,
      child: Pressable(
        onTap: () => setState(() => _rounds = rounds),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: S.x4, vertical: S.x2),
          decoration: BoxDecoration(
              color: on ? p.fill(kCoachAccent) : p.card, borderRadius: R.rPill),
          child: Text(l?.runMinutes(m) ?? '$m min',
              style: F.cap.copyWith(color: on ? p.inkOnFill : p.ink2)),
        ),
      ),
    );
  }

  List<Widget> _before(BuildContext c, AppLocalizations? l) {
    final p = P.of(c);
    return [
      Center(
          child: BuddyStance(
              size: 220,
              stance: kWorkoutMoves.first,
              tone: buddyTone(),
              semanticLabel: stanceName(kWorkoutMoves.first, l))),
      const SizedBox(height: S.x4),
      Text([for (final m in kWorkoutMoves) stanceName(m, l)].join(' · '),
          textAlign: TextAlign.center,
          style: F.body.copyWith(color: p.ink2, height: 1.45)),
      const SizedBox(height: S.x5),
      Wrap(
        alignment: WrapAlignment.center,
        spacing: S.x2,
        children: [for (final r in const [1, 2, 3]) _length(c, r, l)],
      ),
      const SizedBox(height: S.x5),
      BigButton(l?.runStart ?? 'Start',
          icon: LucideIcons.play, color: kCoachAccent, onTap: _start),
      const SizedBox(height: S.x3),
      Text(
        l?.trainerSafety ??
            'General fitness advice, not medical advice. Stop if anything hurts.',
        textAlign: TextAlign.center,
        style: F.cap.copyWith(color: p.ink3, height: 1.45),
      ),
    ];
  }

  List<Widget> _during(BuildContext c, AppLocalizations? l) {
    final p = P.of(c);
    final step = _steps[_at];
    final head = switch (step.kind) {
      StepKind.ready => l?.runGetReady ?? 'Get ready',
      StepKind.rest => l?.activitySetupRestLabel ?? 'Rest',
      StepKind.work => stanceName(step.move, l),
    };
    return [
      Center(
          child: BuddyStance(
              size: 240,
              stance: step.move,
              tone: buddyTone(),
              semanticLabel: stanceName(step.move, l))),
      const SizedBox(height: S.x4),
      Semantics(
        liveRegion: true,
        child: Text(head,
            textAlign: TextAlign.center, style: F.t2.copyWith(color: p.ink)),
      ),
      Text('$_left',
          textAlign: TextAlign.center,
          style: F.t1.copyWith(
              fontSize: 64, height: 1.2, color: p.on(kCoachAccent))),
      const SizedBox(height: S.x2),
      Text(
          step.kind == StepKind.work
              ? stanceHow(step.move, l)
              : stanceName(step.move, l),
          textAlign: TextAlign.center,
          style: F.body.copyWith(color: p.ink2, height: 1.45)),
      const SizedBox(height: S.x4),
      ClipRRect(
        borderRadius: R.rPill,
        child: LinearProgressIndicator(
            value: _at / _steps.length,
            minHeight: 6,
            color: p.fill(kCoachAccent),
            backgroundColor: p.card2),
      ),
      const SizedBox(height: S.x5),
      Row(children: [
        Expanded(
          child: BigButton(
            _timer == null
                ? (l?.activityLiveResumeLabel ?? 'Resume')
                : (l?.activityLivePauseLabel ?? 'Pause'),
            icon: _timer == null ? LucideIcons.play : LucideIcons.pause,
            color: kCoachAccent,
            onTap: () => setState(_timer == null ? _run : _pause),
          ),
        ),
        const SizedBox(width: S.x3),
        Expanded(
          child: BigButton(l?.trainerSkip ?? 'Skip',
              icon: LucideIcons.skipForward,
              color: kCoachAccent,
              soft: true,
              onTap: _next),
        ),
      ]),
      const SizedBox(height: S.x3),
      Center(
        child: Pressable(
          onTap: _stop,
          child: Text(l?.stopwatchStop ?? 'Stop',
              style: F.cap.copyWith(color: p.ink3)),
        ),
      ),
    ];
  }

  List<Widget> _after(BuildContext c, AppLocalizations? l) {
    final p = P.of(c);
    return [
      const SizedBox(height: S.x6),
      Center(
          child: BuddyMascot(
              size: 200,
              tone: buddyTone(),
              semanticLabel: l?.buddyMascotLabel ?? 'Your buddy. Tap to play.')),
      const SizedBox(height: S.x5),
      Text(l?.trainerWellDone ?? 'Well done!',
          textAlign: TextAlign.center, style: F.t2.copyWith(color: p.ink)),
      const SizedBox(height: S.x5),
      BigButton(l?.actionDone ?? 'Done',
          icon: LucideIcons.check,
          color: kCoachAccent,
          onTap: () => Navigator.maybePop(c)),
    ];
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
            child: NavBar(l?.logWorkout ?? 'Workout'),
          ),
          Expanded(
            child: ListView(padding: underHomeBar(c, pad), children: [
              const SizedBox(height: S.x4),
              ...!_started
                  ? _before(c, l)
                  : _done
                      ? _after(c, l)
                      : _during(c, l),
              const SizedBox(height: S.x5),
            ]),
          ),
        ]),
      ),
    );
  }
}
