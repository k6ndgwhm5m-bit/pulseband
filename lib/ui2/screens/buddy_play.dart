// PLAYING WITH THE BUDDY: a run that is a small workout. Logs, bars and stars
// come towards him, and he does what you do in front of the camera: jump,
// squat, reach. Without a camera three buttons move him instead.
//
// The rules are in lib/pose/buddy_run.dart. The picture is never kept; of a
// round only the best score is.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../l10n/app_localizations.dart';
import '../../pose/buddy_run.dart';
import '../../pose/pose_check.dart';
import '../../state/prefs.dart';
import '../../theme/theme_switcher.dart' show themedRoute;
import '../../voice/buddy_voice.dart';
import '../skeleton/guide_plot.dart' show GuideDecoration;
import '../ui2.dart';
import 'buddy.dart' show buddyTone;
import 'buddy_mascot.dart';
import 'coach.dart' show kCoachAccent;
import 'home_screen.dart' show pad;
import 'pose_camera.dart';

String _moveName(RunMove m, AppLocalizations? l) => switch (m) {
      RunMove.jump => l?.runJump ?? 'Jump',
      RunMove.squat => l?.runSquat ?? 'Squat',
      RunMove.reach => l?.runReach ?? 'Reach up',
    };

IconData _moveIcon(RunMove m) => switch (m) {
      RunMove.jump => LucideIcons.arrowUp,
      RunMove.squat => LucideIcons.arrowDown,
      RunMove.reach => LucideIcons.star,
    };

Color _moveColor(RunMove m) => switch (m) {
      RunMove.jump => C.orange,
      RunMove.squat => C.blue,
      RunMove.reach => C.yellow,
    };

int _best(int seconds) => Prefs.getInt('${Prefs.buddyRunBest}_$seconds', 0);

class BuddyPlayScreen extends StatefulWidget {
  const BuddyPlayScreen({super.key});

  @override
  State<BuddyPlayScreen> createState() => _BuddyPlayScreenState();
}

class _BuddyPlayScreenState extends State<BuddyPlayScreen> {
  int _minutes = 1;
  bool _jumps = Prefs.getBool(Prefs.buddyRunJumps, true);

  Widget _chip(BuildContext c, String label, bool on, VoidCallback tap) {
    final p = P.of(c);
    return Semantics(
      selected: on,
      child: Pressable(
        onTap: tap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: S.x4, vertical: S.x2),
          decoration: BoxDecoration(
            color: on ? p.fill(kCoachAccent) : p.card,
            borderRadius: R.rPill,
          ),
          child: Text(label,
              style: F.cap.copyWith(color: on ? p.inkOnFill : p.ink2)),
        ),
      ),
    );
  }

  Future<void> _start({required bool camera}) async {
    await Navigator.of(context).push(themedRoute(
        (_) => BuddyRunScreen(
            camera: camera, seconds: _minutes * 60, jumps: _jumps),
        name: 'BuddyRunScreen'));
    if (mounted) setState(() {}); // the best score
  }

  @override
  Widget build(BuildContext c) {
    final p = P.of(c);
    final l = AppLocalizations.of(c);
    final best = _best(_minutes * 60);
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: S.x4),
            child: NavBar(l?.runTitle ?? 'Buddy Run'),
          ),
          Expanded(
            child: ListView(padding: underHomeBar(c, pad), children: [
              const SizedBox(height: S.x4),
              Center(child: BuddyMascot(size: 160, tone: buddyTone())),
              const SizedBox(height: S.x4),
              Text(
                poseCameraSupported
                    ? (l?.runHow ??
                        'Your body moves the buddy. Jump over logs, squat under bars and reach up for stars.')
                    : (l?.runHowTouch ??
                        'Tap to jump over logs, squat under bars and reach up for stars.'),
                textAlign: TextAlign.center,
                style: F.body.copyWith(color: p.ink2, height: 1.45),
              ),
              const SizedBox(height: S.x5),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: S.x2,
                children: [
                  for (final m in const [1, 2, 3])
                    _chip(c, l?.runMinutes(m) ?? '$m min', m == _minutes,
                        () => setState(() => _minutes = m)),
                  _chip(c, l?.runNoJumps ?? 'No jumping', !_jumps, () {
                    setState(() => _jumps = !_jumps);
                    Prefs.setBool(Prefs.buddyRunJumps, _jumps);
                  }),
                ],
              ),
              if (best > 0) ...[
                const SizedBox(height: S.x4),
                Center(
                    child: Pill(l?.runBest(best) ?? 'Best $best', C.yellow,
                        icon: LucideIcons.trophy)),
              ],
              const SizedBox(height: S.x5),
              if (poseCameraSupported) ...[
                BigButton(l?.runStart ?? 'Start',
                    icon: LucideIcons.camera,
                    color: kCoachAccent,
                    onTap: () => _start(camera: true)),
                const SizedBox(height: S.x2),
              ],
              BigButton(l?.runTouch ?? 'Play with taps',
                  soft: poseCameraSupported,
                  color: kCoachAccent,
                  onTap: () => _start(camera: false)),
              if (poseCameraSupported) ...[
                const SizedBox(height: S.x3),
                Text(
                  l?.runNote ??
                      'Stand the phone up and clear some space around you. The picture stays on your phone and is never saved. Stop if anything hurts.',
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

enum _Stage { waiting, counting, running, done }

class BuddyRunScreen extends StatefulWidget {
  final bool camera, jumps;
  final int seconds;

  /// Which things come; for tests.
  final math.Random? random;
  const BuddyRunScreen({
    super.key,
    required this.camera,
    this.seconds = 60,
    this.jumps = true,
    this.random,
  });

  @override
  State<BuddyRunScreen> createState() => _BuddyRunScreenState();
}

class _BuddyRunScreenState extends State<BuddyRunScreen>
    with SingleTickerProviderStateMixin {
  static const double _tapHolds = .5;

  late final Ticker _ticker = createTicker(_tick);
  final _frame = ValueNotifier<int>(0);
  final _reader = MoveReader();
  final _voice = BuddyVoice();
  late BuddyRun _run = _new();
  bool _aloud = Prefs.getBool(Prefs.poseVoice, true);

  _Stage _stage = _Stage.waiting;
  double _left = 3; // of the countdown
  Duration _last = Duration.zero;
  final Map<RunMove, double> _taps = {};
  RunItem? _said;
  bool _newBest = false;
  int _cheers = 0;

  /// What the words and numbers on screen were last built from.
  Object? _shown;

  /// Where he is drawn: how far up, how low, how stretched (0 to 1).
  double up = 0, down = 0, tall = 0;

  BuddyRun _new() => BuddyRun(
      length: widget.seconds, jumps: widget.jumps, random: widget.random);

  @override
  void initState() {
    super.initState();
    _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _frame.dispose();
    _voice.dispose();
    super.dispose();
  }

  bool get _here => !widget.camera || _reader.ready;

  Set<RunMove> get _now => widget.camera ? _reader.now : _taps.keys.toSet();

  void _tick(Duration at) {
    // A pause of the app is not a pause to catch up on.
    final dt = math.min(.1, (at - _last).inMicroseconds / 1e6);
    _last = at;
    _taps.updateAll((_, left) => left - dt);
    _taps.removeWhere((_, left) => left <= 0);
    switch (_stage) {
      case _Stage.waiting:
        if (_here) {
          _stage = _Stage.counting;
          _left = 3;
        }
      case _Stage.counting:
        if (!_here) {
          _stage = _Stage.waiting;
        } else if ((_left -= dt) <= 0) {
          _stage = _Stage.running;
        }
      case _Stage.running:
        if (_here) _play(dt);
      case _Stage.done:
        break;
    }
    final now = _now;
    double near(double v, bool on) =>
        v + ((on ? 1 : 0) - v) * (1 - math.exp(-dt * 16));
    up = near(up, now.contains(RunMove.jump));
    down = near(down, now.contains(RunMove.squat));
    tall = near(tall, now.contains(RunMove.reach));
    _frame.value++;
    final shows = (
      _stage,
      _here,
      _stage == _Stage.counting ? _left.ceil() : 0,
      _run.score,
      _run.missed,
      _run.t.floor(),
      _run.coming,
    );
    if (shows != _shown) setState(() => _shown = shows);
  }

  void _play(double dt) {
    final (score, missed) = (_run.score, _run.missed);
    _run.step(dt, _now);
    if (_run.score > score) {
      HapticFeedback.lightImpact();
      if (_run.streak % 5 == 0) _cheers++;
    } else if (_run.missed > missed) {
      HapticFeedback.selectionClick();
    }
    final next = _run.coming;
    if (next != null && next != _said) {
      _said = next;
      if (widget.camera && _aloud && _voice.state == VoiceState.idle) {
        final l = AppLocalizations.of(context);
        unawaited(
            _voice.speak(_moveName(next.move, l), l?.localeName ?? 'en'));
      }
    }
    if (_run.over) _finish();
  }

  void _finish() {
    _stage = _Stage.done;
    HapticFeedback.mediumImpact();
    // A best score is one you moved for.
    _newBest = widget.camera && _run.score > _best(widget.seconds);
    if (_newBest) {
      Prefs.setInt('${Prefs.buddyRunBest}_${widget.seconds}', _run.score);
      _cheers++;
    }
  }

  void _again() => setState(() {
        _run = _new();
        _said = null;
        _newBest = false;
        _stage = _Stage.waiting;
      });

  String _line(AppLocalizations? l) {
    if (!_here) {
      return l?.runStepBack ??
          'Step back until I see your head to your hips, then stand still';
    }
    final next = _run.coming;
    return switch (_stage) {
      _Stage.waiting => l?.runGetReady ?? 'Get ready',
      _Stage.counting =>
        '${l?.runGetReady ?? 'Get ready'} · ${math.max(1, _left.ceil())}',
      _ => next == null ? '' : _moveName(next.move, l),
    };
  }

  Widget _numbers(BuildContext c, AppLocalizations? l) {
    final p = P.of(c);
    final left = math.max(0, widget.seconds - _run.t.floor());
    return Row(children: [
      Semantics(
        label: l?.runScore(_run.score) ?? 'Score ${_run.score}',
        excludeSemantics: true,
        child: Text('${_run.score}', style: F.n34.copyWith(color: p.ink)),
      ),
      const SizedBox(width: S.x2),
      if (_run.times > 1) Pill('×${_run.times}', C.orange),
      const Spacer(),
      Text('${left ~/ 60}:${'${left % 60}'.padLeft(2, '0')}',
          style: F.n17.copyWith(color: p.ink3)),
    ]);
  }

  Widget _result(BuildContext c, AppLocalizations? l) {
    final p = P.of(c);
    final counts = [
      for (final m in RunMove.values)
        if (widget.jumps || m != RunMove.jump) m,
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: BuddyMascot(size: 96, tone: buddyTone(), cheers: _cheers),
        ),
        Semantics(
          liveRegion: true,
          child: Text(
            _newBest
                ? (l?.runNewBest ?? 'New best!')
                : (l?.runDone ?? 'Nice run!'),
            textAlign: TextAlign.center,
            style: F.t2.copyWith(color: p.ink),
          ),
        ),
        Text(l?.runScore(_run.score) ?? 'Score ${_run.score}',
            textAlign: TextAlign.center,
            style: F.body.copyWith(color: p.ink2)),
        const SizedBox(height: S.x4),
        Row(children: [
          for (final m in counts)
            Expanded(
              child: Column(children: [
                Text('${_run.made[m]}', style: F.n24.copyWith(color: p.ink)),
                Text(_moveName(m, l),
                    textAlign: TextAlign.center,
                    style: F.cap.copyWith(color: p.ink3)),
              ]),
            ),
          Expanded(
            child: Column(children: [
              Text('${_run.bestStreak}',
                  style: F.n24.copyWith(color: p.ink)),
              Text(l?.runInARow ?? 'In a row',
                  textAlign: TextAlign.center,
                  style: F.cap.copyWith(color: p.ink3)),
            ]),
          ),
        ]),
        const SizedBox(height: S.x4),
        BigButton(l?.runAgain ?? 'Play again',
            color: kCoachAccent, onTap: _again),
      ],
    );
  }

  Widget _lane(BuildContext c) {
    final p = P.of(c);
    return SizedBox(
      height: 170,
      child: ClipRect(
        child: RepaintBoundary(
          child: LayoutBuilder(builder: (c, box) {
            const size = 76.0;
            final x = box.maxWidth * .2;
            return Stack(children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: RunLanePainter(
                    _frame,
                    () => _run,
                    x: x,
                    ground: p.ink3,
                    color: (m) => p.fill(_moveColor(m)),
                    missed: p.ink3,
                  ),
                ),
              ),
              AnimatedBuilder(
                animation: _frame,
                child: BuddyMascot(
                    size: size, tone: buddyTone(), cheers: _cheers),
                builder: (c, child) => Positioned(
                  left: x - size / 2,
                  bottom: RunLanePainter.floor + up * 58,
                  child: Transform.scale(
                    alignment: Alignment.bottomCenter,
                    scaleX: 1 + down * .15 - tall * .06,
                    scaleY: 1 - down * .45 + tall * .2,
                    child: child,
                  ),
                ),
              ),
            ]);
          }),
        ),
      ),
    );
  }

  Widget _buttons(BuildContext c, AppLocalizations? l) {
    final p = P.of(c);
    return Row(children: [
      for (final m in RunMove.values)
        if (widget.jumps || m != RunMove.jump)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: S.x1),
              child: Pressable(
                onTap: () => _taps[m] = _tapHolds,
                child: Container(
                  constraints: const BoxConstraints(minHeight: 72),
                  padding: const EdgeInsets.all(S.x2),
                  decoration: BoxDecoration(
                      color: p.wash(_moveColor(m)), borderRadius: R.rLg),
                  child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(_moveIcon(m), color: p.on(_moveColor(m))),
                        Text(_moveName(m, l),
                            textAlign: TextAlign.center,
                            style: F.cap
                                .copyWith(color: p.on(_moveColor(m)))),
                      ]),
                ),
              ),
            ),
          ),
    ]);
  }

  @override
  Widget build(BuildContext c) {
    final p = P.of(c);
    final l = AppLocalizations.of(c);
    final next = _here ? _run.coming : null;
    final card = Container(
      padding: const EdgeInsets.all(S.x4),
      decoration: BoxDecoration(color: p.card, borderRadius: R.rXl),
      child: _stage == _Stage.done
          ? _result(c, l)
          : Column(mainAxisSize: MainAxisSize.min, children: [
              _numbers(c, l),
              _lane(c),
              const SizedBox(height: S.x2),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 32),
                child: Text(
                  _line(l),
                  textAlign: TextAlign.center,
                  style: F.t2.copyWith(
                      color:
                          next == null ? p.ink2 : p.on(_moveColor(next.move))),
                ),
              ),
              if (!widget.camera) ...[
                const SizedBox(height: S.x3),
                _buttons(c, l),
              ],
            ]),
    );
    if (widget.camera) {
      return PoseCameraFrame(
        onBody: _reader.add,
        onAloud: (on) {
          _aloud = on;
          if (!on) _voice.stop();
        },
        right: _here,
        bottom: card,
      );
    }
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: S.x4),
            child: NavBar(l?.runTitle ?? 'Buddy Run'),
          ),
          Expanded(
            child: Center(
              child: SingleChildScrollView(padding: pad, child: card),
            ),
          ),
        ]),
      ),
    );
  }
}

/// The ground and what is on its way.
class RunLanePainter extends CustomPainter implements GuideDecoration {
  static const double floor = 18;
  final BuddyRun Function() run;
  final double x;
  final Color ground, missed;
  final Color Function(RunMove) color;
  RunLanePainter(Listenable frame, this.run,
      {required this.x,
      required this.ground,
      required this.color,
      required this.missed})
      : super(repaint: frame);

  @override
  void paint(Canvas canvas, Size size) {
    final r = run();
    final y = size.height - floor;
    final step = (size.width - x) / BuddyRun.ahead;
    final line = Paint()
      ..color = ground.withValues(alpha: .35)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    // Dashes that pass by, so he is seen to run.
    const dash = 36.0;
    for (var d = -(r.t * step % dash); d < size.width; d += dash) {
      canvas.drawLine(Offset(d, y + 3), Offset(d + dash * .55, y + 3), line);
    }
    for (final i in r.items) {
      final at = x + (i.at - r.t) * step;
      if (at < -30) continue;
      final since = i.made == null ? 0.0 : r.t - i.doneAt;
      final fade = i.made == null ? 1.0 : math.max(0.0, 1 - since * 2);
      if (fade == 0) continue;
      final paint = Paint()
        ..color = (i.made == false ? missed : color(i.move))
            .withValues(alpha: fade);
      switch (i.move) {
        case RunMove.jump:
          canvas.drawRRect(
              RRect.fromRectAndRadius(
                  Rect.fromLTWH(at - 13, y - 26, 26, 26),
                  const Radius.circular(8)),
              paint);
        case RunMove.squat:
          canvas.drawRRect(
              RRect.fromRectAndRadius(Rect.fromLTWH(at - 11, -8, 22, y - 48),
                  const Radius.circular(8)),
              paint);
        case RunMove.reach:
          _star(canvas, Offset(at, 24 - (i.made == true ? since * 30 : 0)),
              15 + (i.made == true ? since * 20 : 0), paint);
      }
    }
  }

  void _star(Canvas canvas, Offset at, double r, Paint paint) {
    final path = Path();
    for (var k = 0; k < 10; k++) {
      final o = at +
          Offset.fromDirection(
              -math.pi / 2 + k * math.pi / 5, k.isEven ? r : r * .48);
      k == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
    }
    canvas.drawPath(path..close(), paint);
  }

  @override
  bool shouldRepaint(RunLanePainter old) =>
      old.x != x || old.ground != ground || old.missed != missed;
}
