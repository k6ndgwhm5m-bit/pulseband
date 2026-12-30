// PLAYING WITH THE BUDDY: throw the ball, and he runs after it, catches it and
// tosses it back. A game and nothing else: the count is of catches on this
// screen, is not kept, and says nothing about the wearer.

import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart' show VelocityTracker, kTouchSlop;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/services.dart' show HapticFeedback;

import '../../l10n/app_localizations.dart';
import '../skeleton/guide_plot.dart' show GuideDecoration;
import '../ui2.dart';
import 'buddy.dart' show buddyTone;
import 'buddy_mascot.dart';

enum PlayPhase { rest, held, thrown, caught, back }

/// Where the ball and the buddy are. Pixels and seconds; no widgets, no clock.
class BuddyGame extends ChangeNotifier {
  static const double ballR = 22;
  static const double buddy = 150;
  static const double _gravity = 1800;
  static const double _run = 360;
  static const double _fastest = 1900;

  Size _area = Size.zero;
  Offset ball = Offset.zero;
  Offset v = Offset.zero;
  double buddyX = 0;
  PlayPhase phase = PlayPhase.rest;
  int catches = 0;
  bool running = false;
  double _since = 0;

  double get _low => _area.height - ballR;
  /// How far off the floor he is on the run.
  double get hop => running ? (math.sin(_since * 16) * 12).abs() : 0;

  bool get moving => phase != PlayPhase.rest && phase != PlayPhase.held;

  /// From him to the ball, -1 to 1 each way: where he looks.
  final ValueNotifier<Offset> _look = ValueNotifier(Offset.zero);
  ValueListenable<Offset> get look => _look;

  void layout(Size s) {
    if (s == _area) return;
    final first = _area == Size.zero;
    _area = s;
    if (first) {
      buddyX = s.width / 2;
      ball = Offset(s.width - ballR * 2, _low);
    } else {
      buddyX = _across(buddyX, buddy / 2);
      ball = _inside(ball);
    }
  }

  double _across(double x, double edge) =>
      x.clamp(edge, math.max(edge, _area.width - edge));

  Offset _inside(Offset o) =>
      Offset(_across(o.dx, ballR), o.dy.clamp(ballR, math.max(ballR, _low)));

  bool grab(Offset at) {
    if (phase == PlayPhase.caught || (at - ball).distance > ballR * 1.6) {
      return false;
    }
    phase = PlayPhase.held;
    v = Offset.zero;
    running = false;
    _changed();
    return true;
  }

  void drag(Offset at) {
    if (phase != PlayPhase.held) return;
    ball = _inside(at);
    _changed();
  }

  void release(Offset velocity) {
    if (phase != PlayPhase.held) return;
    final d = velocity.distance;
    _throw(d > _fastest ? velocity * (_fastest / d) : velocity);
  }

  /// A throw without a drag: a tap on the ball, or a screen reader's.
  void toss() {
    if (phase == PlayPhase.caught) return;
    _throw(Offset(ball.dx > _area.width / 2 ? -320 : 320, -1000));
  }

  void _throw(Offset velocity) {
    v = velocity;
    phase = PlayPhase.thrown;
    _since = 0;
    _changed();
  }

  /// The end of a throw without the way there, for reduced motion.
  void finish() {
    if (!moving) return;
    catches++;
    phase = PlayPhase.rest;
    v = Offset.zero;
    running = false;
    ball = Offset(_area.width - ballR * 2, _low);
    _changed();
  }

  void step(double dt) {
    if (!moving) return;
    _since += dt;
    if (phase == PlayPhase.caught) {
      ball = Offset(buddyX, _area.height - buddy - ballR * .3);
      if (_since > 1) {
        phase = PlayPhase.back;
        v = Offset(buddyX > _area.width / 2 ? -230 : 230, -420);
      }
    } else {
      _fly(dt);
      if (phase == PlayPhase.thrown) {
        _chase(dt);
      } else if (v == Offset.zero) {
        phase = PlayPhase.rest;
      }
    }
    _changed();
  }

  void _fly(double dt) {
    v += Offset(0, _gravity * dt);
    final to = ball + v * dt;
    ball = _inside(to);
    if (to.dx != ball.dx) v = Offset(-v.dx * .7, v.dy);
    if (to.dy < ball.dy) v = Offset(v.dx, -v.dy * .5);
    if (to.dy > ball.dy) {
      final up = v.dy * .6;
      v = up < 110
          ? Offset(v.dx * math.exp(-dt * 3), 0)
          : Offset(v.dx * .85, -up);
      if (v.dy == 0 && v.dx.abs() < 12) v = Offset.zero;
    }
  }

  void _chase(double dt) {
    final gap = _across(ball.dx, buddy / 2) - buddyX;
    running = gap.abs() > 6;
    buddyX += gap.clamp(-_run * dt, _run * dt);
    // A moment to leave the hand first, or a throw from beside him is no throw.
    final near = (ball.dx - buddyX).abs() < buddy * .5 &&
        ball.dy > _area.height - buddy;
    if (_since < .35 || !near) return;
    catches++;
    phase = PlayPhase.caught;
    running = false;
    _since = 0;
  }

  void _changed() {
    final d = ball - Offset(buddyX, _area.height - buddy * .5);
    _look.value = Offset((d.dx / 140).clamp(-1.0, 1.0), (d.dy / 140).clamp(-1.0, 1.0));
    notifyListeners();
  }

  @override
  void dispose() {
    _look.dispose();
    super.dispose();
  }
}

class BuddyPlayScreen extends StatefulWidget {
  const BuddyPlayScreen({super.key});

  @override
  State<BuddyPlayScreen> createState() => BuddyPlayScreenState();
}

@visibleForTesting
class BuddyPlayScreenState extends State<BuddyPlayScreen>
    with SingleTickerProviderStateMixin {
  final BuddyGame game = BuddyGame();
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  int _seen = 0;
  int? _finger;
  VelocityTracker? _speed;
  Offset _from = Offset.zero;
  bool _dragged = false;

  @visibleForTesting
  bool get moving => _ticker.isActive;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    game.addListener(_onGame);
  }

  @override
  void dispose() {
    _ticker.dispose();
    game.dispose();
    super.dispose();
  }

  void _onGame() {
    if (game.catches == _seen) return;
    _seen = game.catches;
    HapticFeedback.lightImpact();
    if (mounted) setState(() {});
  }

  void _tick(Duration e) {
    // A dropped frame, or a return from the background, is not a leap.
    final dt = math.min(.032, (e - _last).inMicroseconds / 1e6);
    _last = e;
    game.step(dt);
    if (!game.moving) _ticker.stop();
  }

  void _go() {
    if (!Motion.enabled(context)) {
      game.finish();
    } else if (game.moving && !_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _down(PointerDownEvent e) {
    if (_finger != null || !game.grab(e.localPosition)) return;
    _finger = e.pointer;
    _from = e.localPosition;
    _dragged = false;
    _speed = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.localPosition);
    _ticker.stop();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _finger) return;
    _speed?.addPosition(e.timeStamp, e.localPosition);
    if ((e.localPosition - _from).distance > kTouchSlop) _dragged = true;
    game.drag(e.localPosition);
  }

  void _toss() {
    game.toss();
    _go();
  }

  void _up(PointerEvent e) {
    if (e.pointer != _finger) return;
    _finger = null;
    if (_dragged) {
      game.release(_speed?.getVelocity().pixelsPerSecond ?? Offset.zero);
    } else {
      game.toss();
    }
    _go();
  }

  @override
  Widget build(BuildContext c) {
    final p = P.of(c);
    final l = AppLocalizations.of(c);
    final tone = buddyTone();
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: S.x4),
          child: Column(children: [
            NavBar(l?.buddyPlay ?? 'Play'),
            const SizedBox(height: S.x4),
            Text('${game.catches}', style: F.t1.copyWith(color: p.ink)),
            Text(l?.buddyPlayCatches ?? 'Catches',
                style: F.cap.copyWith(color: p.ink3)),
            Expanded(
              child: LayoutBuilder(builder: (c, box) {
                game.layout(box.biggest);
                return Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: _down,
                  onPointerMove: _move,
                  onPointerUp: _up,
                  onPointerCancel: _up,
                  child: Stack(clipBehavior: Clip.none, children: [
                    _at(
                      () => Offset(game.buddyX - BuddyGame.buddy / 2,
                          box.maxHeight - BuddyGame.buddy - game.hop),
                      BuddyMascot(
                        size: BuddyGame.buddy,
                        tone: tone,
                        cheers: game.catches,
                        watching: game.look,
                        semanticLabel: l?.buddyMascotLabel ??
                            'Your buddy. Tap to play.',
                      ),
                    ),
                    _at(
                      () =>
                          game.ball -
                          const Offset(BuddyGame.ballR, BuddyGame.ballR),
                      // Fingers go to the Listener; this is a screen reader's way.
                      Semantics(
                        button: true,
                        label: l?.buddyThrow ?? 'Throw the ball',
                        onTap: _toss,
                        child: const CustomPaint(
                          size: Size.square(BuddyGame.ballR * 2),
                          painter: _BallPainter(),
                        ),
                      ),
                    ),
                  ]),
                );
              }),
            ),
            const SizedBox(height: S.x4),
            Text(
              l?.buddyPlayHow ??
                  'Throw the ball. Stroke your buddy for hearts.',
              textAlign: TextAlign.center,
              style: F.cap.copyWith(color: p.ink3),
            ),
            const SizedBox(height: S.x4),
          ]),
        ),
      ),
    );
  }

  /// [child] where the game says, moved without being rebuilt.
  Widget _at(Offset Function() where, Widget child) => Positioned(
        left: 0,
        top: 0,
        child: AnimatedBuilder(
          animation: game,
          child: child,
          builder: (_, child) =>
              Transform.translate(offset: where(), child: child),
        ),
      );
}

class _BallPainter extends CustomPainter implements GuideDecoration {
  const _BallPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final o = Offset(r, r);
    canvas.drawCircle(o, r, Paint()..color = BuddyInk.heart);
    canvas.drawArc(
        Rect.fromCircle(center: Offset(r, -r * .35), radius: r * 1.25),
        math.pi * .22,
        math.pi * .56,
        false,
        Paint()
          ..color = BuddyInk.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * .16);
  }

  @override
  bool shouldRepaint(_BallPainter old) => false;
}
