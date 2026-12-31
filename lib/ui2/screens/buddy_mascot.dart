// THE BUDDY, DRAWN: Pip, one round dot with two eyes and a small smile. The app
// icon is the same face (assets/images/icon.png).
//
// He breathes, blinks, looks where a finger is, plays when tapped and gives
// hearts when stroked. He is decoration: nothing he does states a reading.
//
// Left alone he dozes off, so a screen left open is not repainting for nobody.

import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/services.dart' show HapticFeedback;

import '../../coach/coach_prompt.dart' show BuddyTone;
import '../skeleton/guide_plot.dart' show GuideDecoration;
import '../ui2.dart';

/// What a tap makes him do, in the order taps go through them.
enum BuddyMove { none, wave, jump, love, spin }

class BuddyMascot extends StatefulWidget {
  final double size;

  /// Null is a buddy whose personality has not been chosen: the friendly look.
  final BuddyTone? tone;

  /// An answer is being worked on: he looks up and three dots run above him.
  final bool thinking;

  /// Null where he sits inside a control of its own (the Home row): then he
  /// takes no taps, is silent to a screen reader and rests instead of dozing.
  final String? semanticLabel;

  /// What a tap does instead of making him play: the small one beside the tabs
  /// opens his page. A long press makes him react either way.
  final VoidCallback? onTap;

  /// Going up makes him jump for joy.
  final int cheers;

  /// Something he keeps his eyes on, -1 to 1 each way. It keeps him awake for
  /// as long as it moves.
  final ValueListenable<Offset>? watching;

  const BuddyMascot({
    super.key,
    required this.size,
    this.tone,
    this.thinking = false,
    this.semanticLabel,
    this.onTap,
    this.cheers = 0,
    this.watching,
  });

  @override
  State<BuddyMascot> createState() => BuddyMascotState();
}

@visibleForTesting
class BuddyMascotState extends State<BuddyMascot>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  /// How long he stays up after the last thing that woke him.
  static const double _awakeMs = 20000;
  static const double _restMs = 6000;

  final BuddyLife life = BuddyLife();
  late final Ticker _ticker = createTicker(_tick);
  double _base = 0;
  double _el = 0;
  double _wokeAt = 0;
  bool _paused = false;

  /// A tab behind the open one is kept built, and its animations are not
  /// stopped for it.
  bool _shown = true;
  int _taps = 0;

  /// How far sideways the finger on him has gone, and where it was.
  double _rubbed = 0;
  Offset _rubAt = Offset.zero;

  bool get _plays => widget.semanticLabel != null;
  double get _stay => _plays ? _awakeMs : _restMs;

  @visibleForTesting
  bool get moving => _ticker.isActive;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.watching?.addListener(_watch);
    final s = WidgetsBinding.instance.lifecycleState;
    _paused = s != null && s != AppLifecycleState.resumed;
    if (!widget.thinking) life.start(BuddyMove.wave);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _shown = Visibility.of(context);
    _sync();
  }

  @override
  void didUpdateWidget(BuddyMascot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.watching != widget.watching) {
      oldWidget.watching?.removeListener(_watch);
      widget.watching?.addListener(_watch);
    }
    if (oldWidget.tone != widget.tone || widget.cheers > oldWidget.cheers) {
      _wake(BuddyMove.jump);
    } else if (oldWidget.thinking != widget.thinking) {
      _wake(BuddyMove.none);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final was = _paused;
    _paused = state != AppLifecycleState.resumed;
    if (was && !_paused) {
      _wake(BuddyMove.wave);
    } else {
      _sync();
    }
  }

  void _wake(BuddyMove move) {
    _wokeAt = life.t;
    life.asleep = false;
    if (move != BuddyMove.none) life.start(move);
    _sync();
  }

  void _play() {
    _wake(BuddyMove.values[1 + (++_taps) % (BuddyMove.values.length - 1)]);
    // With motion off nothing ticks, so the new face is painted here.
    if (!_ticker.isActive) life.refresh();
  }

  /// Held: out of his sleep with a jump, or on to his next move.
  void _react() {
    HapticFeedback.mediumImpact();
    if (!life.asleep) return _play();
    _wake(BuddyMove.jump);
    if (!_ticker.isActive) life.refresh();
  }

  void _watch() {
    life.target = widget.watching!.value;
    _wokeAt = life.t;
    if (!_ticker.isActive) _wake(BuddyMove.none);
  }

  void _touch(Offset at) {
    _rubbed = 0;
    _rubAt = at;
    _look(at);
  }

  /// Stroked from side to side, once per touch: hearts. Up and down is the page
  /// being scrolled.
  void _stroke(Offset at) {
    final before = _rubbed;
    _rubbed += (at.dx - _rubAt.dx).abs();
    _rubAt = at;
    _look(at);
    final enough = widget.size * 1.2;
    if (before >= enough || _rubbed < enough) return;
    _wake(BuddyMove.love);
    if (!_ticker.isActive) life.refresh();
  }

  void _look(Offset at) {
    final half = widget.size / 2;
    life.target = Offset(
      ((at.dx - half) / half).clamp(-1.0, 1.0),
      ((at.dy - half) / half).clamp(-1.0, 1.0),
    );
    if (!_ticker.isActive || _ticker.muted) return;
    _wokeAt = life.t;
  }

  bool get _done =>
      !widget.thinking && !life.busy && life.t - _wokeAt >= _stay;

  void _sync() {
    life.still = !Motion.enabled(context);
    final want = !life.still && !_paused && _shown && !_done;
    if (want && !_ticker.isActive) {
      _ticker.start();
    } else if (!want && _ticker.isActive) {
      _halt();
    }
  }

  void _halt() {
    _base += _el;
    _el = 0;
    _ticker.stop();
  }

  void _tick(Duration e) {
    _el = e.inMicroseconds / 1000;
    final ms = _base + _el;
    if (ms - life.t < Motion.awardFrame.inMilliseconds) return; // 30 fps
    life.advance(ms);
    // He settles over the last second, so stopping is not a jolt.
    life.energy = widget.thinking
        ? 1
        : ((_stay - (ms - _wokeAt)) / 1000).clamp(0.0, 1.0);
    if (_done) {
      life.asleep = _plays;
      _halt();
    }
    life.refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.watching?.removeListener(_watch);
    _ticker.dispose();
    life.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final art = RepaintBoundary(
      child: CustomPaint(
        size: Size.square(widget.size),
        painter: BuddyPainter(
          life: life,
          tone: widget.tone ?? BuddyTone.friendly,
          thinking: widget.thinking,
          dark: P.of(context).dark,
        ),
      ),
    );
    if (!_plays) return ExcludeSemantics(child: art);
    return Pressable(
      semanticLabel: widget.semanticLabel,
      onTap: widget.onTap ?? _play,
      onLongPress: _react,
      child: Listener(
        onPointerDown: (e) => _touch(e.localPosition),
        onPointerMove: (e) => _stroke(e.localPosition),
        onPointerUp: (_) => life.target = Offset.zero,
        onPointerCancel: (_) => life.target = Offset.zero,
        child: art,
      ),
    );
  }
}

/// Where he is in what he is doing. The painter repaints from this alone, so a
/// frame never rebuilds a widget.
class BuddyLife extends ChangeNotifier {
  double t = 0;
  double energy = 1;
  bool asleep = false;

  /// Motion is off: one pose, no clock.
  bool still = false;
  BuddyMove move = BuddyMove.none;
  double _moveAt = 0;

  /// Where the eyes are, and where they are going.
  Offset gaze = Offset.zero;
  Offset target = Offset.zero;

  static const double _moveMs = 1500;

  double get q => still ? 0.5 : ((t - _moveAt) / _moveMs).clamp(0.0, 1.0);
  bool get busy => move != BuddyMove.none;

  void start(BuddyMove m) {
    move = m;
    _moveAt = t;
  }

  void advance(double ms) {
    final dt = ms - t;
    t = ms;
    if (busy && t - _moveAt >= _moveMs) move = BuddyMove.none;
    gaze += (target - gaze) * (1 - math.exp(-dt / 90));
  }

  void refresh() => notifyListeners();
}

class BuddyPainter extends CustomPainter implements GuideDecoration {
  final BuddyLife life;
  final BuddyTone tone;
  final bool thinking;
  final bool dark;

  BuddyPainter({
    required this.life,
    required this.tone,
    required this.thinking,
    required this.dark,
  }) : super(repaint: life);

  late Canvas _c;

  void _oval(double x, double y, double w, double h, Color color) =>
      _c.drawOval(Rect.fromCenter(center: Offset(x, y), width: w, height: h),
          Paint()..color = color);

  void _fill(Path p, Color color) => _c.drawPath(p, Paint()..color = color);

  void _stroke(Path p, double w, Color color) => _c.drawPath(
      p,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = w
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round);

  Color _fade(Color color, double a) => color.withValues(alpha: a);

  void _turn(double x, double y, double angle, double sx, double sy) {
    _c.translate(x, y);
    _c.rotate(angle);
    _c.scale(sx, sy);
    _c.translate(-x, -y);
  }

  @override
  void paint(Canvas canvas, Size size) {
    _c = canvas;
    canvas.save();
    canvas.scale(size.width / 100);
    _draw();
    canvas.restore();
  }

  @override
  bool shouldRepaint(BuddyPainter old) =>
      old.life != life ||
      old.tone != tone ||
      old.thinking != thinking ||
      old.dark != dark;

  Path _heart(double x, double y, double s) {
    final p = Path();
    p.moveTo(x, y + s * 0.9);
    p.cubicTo(x - s * 1.5, y - s * 0.1, x - s * 0.8, y - s * 1.1, x, y - s * 0.35);
    p.cubicTo(x + s * 0.8, y - s * 1.1, x + s * 1.5, y - s * 0.1, x, y + s * 0.9);
    p.close();
    return p;
  }

  Path _curve(double x0, double y0, double cx, double cy, double x1, double y1) {
    final p = Path();
    p.moveTo(x0, y0);
    p.quadraticBezierTo(cx, cy, x1, y1);
    return p;
  }

  void _draw() {
    final calm = tone == BuddyTone.calm;
    final tough = tone == BuddyTone.tough;
    final top = calm ? BuddyInk.calmHi : tough ? BuddyInk.toughHi : BuddyInk.friendlyHi;
    final low = calm ? BuddyInk.calmLo : tough ? BuddyInk.toughLo : BuddyInk.friendlyLo;
    final t = life.t;
    final q = life.q;
    final move = life.move;
    final still = life.still;
    final asleep = life.asleep && !thinking;
    final e = still ? 0.0 : life.energy;
    final wave = move == BuddyMove.wave;
    final jump = move == BuddyMove.jump;
    final love = move == BuddyMove.love;
    final spin = move == BuddyMove.spin;
    final happy = jump || love || spin;
    // In and out at both ends of a move, so nothing snaps.
    final ease = move == BuddyMove.none ? 0.0 : math.min(1.0, math.sin(math.pi * q) * 2.2);

    final breath = math.sin(t / (calm ? 760 : 560)) * e;
    final hops = jump ? math.sin(math.pi * 2 * q).abs() : spin ? math.sin(math.pi * q) : 0.0;
    final lift = still ? 0.0 : hops * (jump ? 15 : 10);
    // Wide on the ground, tall in the air.
    final squash = still || !(jump || spin) ? 0.0 : (0.35 - hops) * 0.12 * ease;
    final sway = still
        ? 0.0
        : thinking
            ? math.sin(t / 620) * 0.05
            : love
                ? math.sin(q * math.pi * 6) * 0.09 * ease
                : math.sin(t / 1300) * 0.025 * e;

    _oval(50, 94, 46 - lift * 1.1, 6 - lift * 0.14, _fade(BuddyInk.ink, dark ? 0.45 : 0.16));

    _c.save();
    _c.translate(0, -lift);
    _turn(50, 92, sway, 1 + breath * 0.012 + squash, 1 - breath * 0.02 - squash);
    if (spin && !still) {
      // A turn on the spot: he narrows to an edge and comes back round.
      final turn = math.cos(q * math.pi * 4);
      _turn(50, 60, 0, turn.abs() < 0.12 ? 0.12 : turn.abs(), 1);
    }

    // feet
    _oval(40, 90.5, 14, 7, low);
    _oval(60, 90.5, 14, 7, low);

    // Hands only when he uses them.
    if (jump) {
      _stroke(_curve(19, 58, 13, 52, 11, 58 - ease * 18), 8, top);
      _stroke(_curve(81, 58, 87, 52, 89, 58 - ease * 18), 8, top);
    } else if (wave) {
      final swing = still ? 0.0 : math.sin(q * math.pi * 7) * 5;
      _stroke(_curve(80, 60, 88, 56, 89 + ease * swing, 60 - ease * 20), 8, top);
    }

    // body
    final body = Path();
    body.moveTo(50, 22);
    body.cubicTo(72, 22, 86, 37, 86, 58);
    body.cubicTo(86, 79, 73, 90, 50, 90);
    body.cubicTo(27, 90, 14, 79, 14, 58);
    body.cubicTo(14, 37, 28, 22, 50, 22);
    body.close();
    _fill(body, top);

    _face(calm, tough, happy, love, wave, asleep, ease);
    _c.restore();

    if (love) {
      for (final i in [0, 1, 2]) {
        final rise = still ? 0.55 : (q * 1.35 - i * 0.16).clamp(0.0, 1.0);
        if (rise <= 0 || rise >= 1) continue;
        final side = i == 0 ? -1 : i == 1 ? 1 : -0.5;
        _fill(
          _heart(50 + side * (32 + rise * 8), 42 - rise * 32, 3 + math.sin(rise * math.pi) * 2.6),
          _fade(BuddyInk.heart, math.min(1.0, (1 - rise) * 2.5)),
        );
      }
    }
    if (thinking) {
      for (final i in [0, 1, 2]) {
        final pop = still ? 0.6 : 0.5 + 0.5 * math.sin(t / 190 - i * 1.1);
        final r = 4.4 + pop * 2.6;
        _oval(70 + i * 9.5, 17 - pop * 3, r, r, _fade(top, 0.55 + pop * 0.45));
      }
    }
    if (asleep) {
      for (final i in [0, 1]) {
        final s = 4.0 + i * 2.5;
        final x = 72.0 + i * 9;
        final y = 27.0 - i * 11;
        final z = Path();
        z.moveTo(x, y);
        z.lineTo(x + s, y);
        z.lineTo(x, y + s);
        z.lineTo(x + s, y + s);
        _stroke(z, 1.8, top);
      }
    }
  }

  void _face(bool calm, bool tough, bool happy, bool love, bool wave, bool asleep, double ease) {
    final t = life.t;
    final still = life.still;
    // Two quick blinks every other time, so it does not read as a metronome.
    final beat = t % 6800;
    final shut = !still && ((beat > 2900 && beat < 3030) || (beat > 6200 && beat < 6310) || (beat > 6420 && beat < 6530));
    final gx = thinking ? 0.55 : life.gaze.dx + (still ? 0.0 : math.sin(t / 1900) * 0.25 * life.energy);
    final gy = thinking ? -0.8 : life.gaze.dy;
    const y = 56.0;
    for (final side in [-1, 1]) {
      final x = 50 + side * 13.0;
      if (love && ease > 0.3) {
        _fill(_heart(x, y, 5.4), BuddyInk.heart);
      } else if (happy && ease > 0.3) {
        _stroke(_curve(x - 4.5, y + 2, x, y - 5, x + 4.5, y + 2), 3, BuddyInk.ink);
      } else if (asleep || shut) {
        _stroke(_curve(x - 4.5, y, x, y + 3.5, x + 4.5, y), 2.8, BuddyInk.ink);
      } else {
        final (ex, ey) = (x + gx * 3.2, y + gy * 3.2);
        // Calm: half-lowered lids.
        final tall = calm && !thinking ? 7.0 : 11.0;
        _oval(ex, ey, 8, tall, BuddyInk.ink);
        _oval(ex + 1.4, ey - tall * .2, 2.6, 2.6, BuddyInk.white);
      }
      if (tough) {
        _stroke(_curve(x - side * 5, y - 8, x, y - 10, x + side * 5, y - 11), 2.6, BuddyInk.ink);
      }
      _oval(50 + side * 23.0, 65, 8, 4.6, _fade(BuddyInk.cheek, 0.7));
    }
    if (asleep || thinking) {
      _oval(50, 65.5, 4, thinking ? 4 : 3, BuddyInk.ink);
    } else if ((happy || wave) && ease > 0.3) {
      final mouth = Path();
      mouth.moveTo(44.5, 63);
      mouth.quadraticBezierTo(50, 64, 55.5, 63);
      mouth.quadraticBezierTo(55, 71, 50, 71);
      mouth.quadraticBezierTo(45, 71, 44.5, 63);
      mouth.close();
      _fill(mouth, BuddyInk.ink);
    } else {
      _stroke(_curve(45.5, 64, 50, tough ? 66 : 68.5, 54.5, 64), 2.6, BuddyInk.ink);
    }
  }
}
