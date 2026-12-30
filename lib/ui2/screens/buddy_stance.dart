// THE BUDDY SHOWING A POSITION: the same character, with arms and legs long
// enough to demonstrate one.
//
// A position is a few points (hips, shoulders, hands, feet) and the knees and
// elbows are worked out from the length of his limbs, so he never stretches
// between the start of a movement and its end.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show Ticker;

import '../../coach/coach_prompt.dart' show BuddyTone;
import '../../pose/pose_check.dart' show Stance;
import '../skeleton/guide_plot.dart' show GuideDecoration;
import '../ui2.dart';

class BuddyStance extends StatefulWidget {
  final double size;
  final Stance stance;
  final BuddyTone? tone;
  final String? semanticLabel;

  const BuddyStance({
    super.key,
    required this.size,
    required this.stance,
    this.tone,
    this.semanticLabel,
  });

  @override
  State<BuddyStance> createState() => _BuddyStanceState();
}

class _BuddyStanceState extends State<BuddyStance>
    with SingleTickerProviderStateMixin {
  /// Down, a moment there, and back up.
  static const double _roundMs = 3200;

  /// He holds the position after this long, so an open screen comes to rest.
  static const double _showMs = _roundMs * 12;

  /// 0 is the start of the movement, 1 the position itself.
  final _depth = ValueNotifier<double>(1);
  late final Ticker _ticker = createTicker(_tick);
  double _drawnAt = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(BuddyStance oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.stance == widget.stance) return;
    _ticker.stop();
    _sync();
  }

  /// With reduced motion he simply holds the position.
  void _sync() {
    if (!Motion.enabled(context)) {
      _ticker.stop();
      _depth.value = 1;
    } else if (!_ticker.isActive) {
      _drawnAt = 0;
      _depth.value = 0;
      _ticker.start();
    }
  }

  void _tick(Duration e) {
    final ms = e.inMicroseconds / 1000;
    if (ms - _drawnAt < Motion.awardFrame.inMilliseconds) return; // 30 fps
    _drawnAt = ms;
    // Stops half way through a round, where he is in the position.
    if (ms >= _showMs + _roundMs / 2) {
      _depth.value = 1;
      _ticker.stop();
      return;
    }
    final wave = .5 - .5 * math.cos(2 * math.pi * ms / _roundMs);
    // Widened, so he stays a moment at each end.
    _depth.value = Curves.easeInOut.transform(wave);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _depth.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        image: widget.semanticLabel != null,
        label: widget.semanticLabel,
        child: RepaintBoundary(
          child: CustomPaint(
            size: Size.square(widget.size),
            painter: StancePainter(
              stance: widget.stance,
              depth: _depth,
              tone: widget.tone ?? BuddyTone.friendly,
              dark: P.of(context).dark,
            ),
          ),
        ),
      );
}

/// Where he is at one end of a movement, on a 100 by 100 canvas with the floor
/// at 92. The near limb of each pair is drawn over him, the far one behind.
@immutable
class _Pose {
  final Offset hip, shoulder, head;
  final Offset nearHand, farHand, nearFoot, farFoot;
  const _Pose({
    required this.hip,
    required this.shoulder,
    required this.head,
    required this.nearHand,
    required this.farHand,
    required this.nearFoot,
    required this.farFoot,
  });

  static _Pose lerp(_Pose a, _Pose b, double t) {
    Offset at(Offset Function(_Pose) f) => Offset.lerp(f(a), f(b), t)!;
    return _Pose(
      hip: at((p) => p.hip),
      shoulder: at((p) => p.shoulder),
      head: at((p) => p.head),
      nearHand: at((p) => p.nearHand),
      farHand: at((p) => p.farHand),
      nearFoot: at((p) => p.nearFoot),
      farFoot: at((p) => p.farFoot),
    );
  }
}

/// A movement: its two ends, and which way he bends.
class _Move {
  final _Pose from, to;

  /// Facing the viewer: his arms and legs start either side of his middle.
  final bool front;

  /// +1 bends a joint to the left of the line from its root to its end, -1 to
  /// the right (looking along it).
  final double nearElbow, farElbow, nearKnee;

  /// The legs stay straight, as in a plank.
  final bool straight;

  /// Where he looks.
  final Offset gaze;

  const _Move(this.from, this.to,
      {this.front = false,
      this.nearElbow = 1,
      this.farElbow = 1,
      this.nearKnee = -1,
      this.straight = false,
      this.gaze = const Offset(3.4, 0)});
}

const _standSide = _Pose(
  hip: Offset(48, 57),
  shoulder: Offset(48, 35),
  head: Offset(48, 19),
  nearHand: Offset(54, 60),
  farHand: Offset(50, 60),
  nearFoot: Offset(49, 90),
  farFoot: Offset(45, 90),
);

const _moves = {
  Stance.squat: _Move(
    _standSide,
    _Pose(
      hip: Offset(33, 70),
      shoulder: Offset(45, 50),
      head: Offset(50, 34),
      nearHand: Offset(70, 49),
      farHand: Offset(70, 47),
      nearFoot: Offset(49, 90),
      farFoot: Offset(45, 90),
    ),
  ),
  Stance.lunge: _Move(
    _Pose(
      hip: Offset(47, 62),
      shoulder: Offset(47, 40),
      head: Offset(47, 24),
      nearHand: Offset(52, 65),
      farHand: Offset(55, 63),
      nearFoot: Offset(62, 90),
      farFoot: Offset(29, 90),
    ),
    _Pose(
      hip: Offset(47, 72),
      shoulder: Offset(47, 50),
      head: Offset(47, 34),
      nearHand: Offset(56, 70),
      farHand: Offset(59, 68),
      nearFoot: Offset(66, 90),
      farFoot: Offset(24, 89),
    ),
  ),
  Stance.pushUp: _Move(
    _Pose(
      hip: Offset(46, 73),
      shoulder: Offset(68, 64),
      head: Offset(83, 57),
      nearHand: Offset(69, 90),
      farHand: Offset(73, 89),
      nearFoot: Offset(14, 88),
      farFoot: Offset(16, 87),
    ),
    _Pose(
      hip: Offset(46, 81),
      shoulder: Offset(69, 77),
      head: Offset(85, 73),
      nearHand: Offset(70, 90),
      farHand: Offset(74, 89),
      nearFoot: Offset(14, 88),
      farFoot: Offset(16, 87),
    ),
    straight: true,
  ),
  Stance.plank: _Move(
    _Pose(
      hip: Offset(46, 76),
      shoulder: Offset(69, 69),
      head: Offset(84, 63),
      nearHand: Offset(81, 90),
      farHand: Offset(84, 88),
      nearFoot: Offset(14, 88),
      farFoot: Offset(16, 87),
    ),
    // Held, so this is only him breathing.
    _Pose(
      hip: Offset(46, 75),
      shoulder: Offset(69, 68),
      head: Offset(84, 61.5),
      nearHand: Offset(81, 90),
      farHand: Offset(84, 88),
      nearFoot: Offset(14, 88),
      farFoot: Offset(16, 87),
    ),
    straight: true,
  ),
  Stance.armsUp: _Move(
    _Pose(
      hip: Offset(50, 61),
      shoulder: Offset(50, 41),
      head: Offset(50, 27),
      nearHand: Offset(29, 32),
      farHand: Offset(71, 32),
      nearFoot: Offset(43, 91),
      farFoot: Offset(57, 91),
    ),
    _Pose(
      hip: Offset(50, 61),
      shoulder: Offset(50, 41),
      head: Offset(50, 27),
      nearHand: Offset(32, 14),
      farHand: Offset(68, 14),
      nearFoot: Offset(43, 91),
      farFoot: Offset(57, 91),
    ),
    front: true,
    nearElbow: -1,
    farElbow: 1,
    nearKnee: 1,
    gaze: Offset(0, .6),
  ),
  Stance.tree: _Move(
    _Pose(
      hip: Offset(50, 59),
      shoulder: Offset(50, 38),
      head: Offset(50, 23),
      nearHand: Offset(49, 47),
      farHand: Offset(51, 47),
      nearFoot: Offset(47, 91),
      farFoot: Offset(56, 91),
    ),
    _Pose(
      hip: Offset(49, 59),
      shoulder: Offset(49, 38),
      head: Offset(49, 23),
      nearHand: Offset(48, 47),
      farHand: Offset(50, 47),
      nearFoot: Offset(47, 91),
      farFoot: Offset(50, 77),
    ),
    front: true,
    nearElbow: 1,
    farElbow: -1,
    nearKnee: 1,
    gaze: Offset(0, .6),
  ),
  Stance.forwardBend: _Move(
    _Pose(
      hip: Offset(46, 59),
      shoulder: Offset(46, 38),
      head: Offset(47, 23),
      nearHand: Offset(50, 62),
      farHand: Offset(53, 61),
      nearFoot: Offset(47, 91),
      farFoot: Offset(50, 90),
    ),
    _Pose(
      hip: Offset(40, 58),
      shoulder: Offset(59, 65),
      head: Offset(74, 72),
      nearHand: Offset(61, 89),
      farHand: Offset(65, 88),
      nearFoot: Offset(47, 91),
      farFoot: Offset(50, 90),
    ),
    straight: true,
  ),
};

class StancePainter extends CustomPainter implements GuideDecoration {
  final Stance stance;
  final ValueNotifier<double> depth;
  final BuddyTone tone;
  final bool dark;

  StancePainter({
    required this.stance,
    required this.depth,
    required this.tone,
    required this.dark,
  }) : super(repaint: depth);

  static const double _leg = 34, _arm = 26;

  /// Seen from the front a leg is a little shorter, and straight when stood on.
  static const double _frontLeg = 30.5;

  /// The joint between [root] and [end] of a limb of length [reach]; a limb
  /// close to its full length is drawn straight.
  static Offset jointOf(Offset root, Offset end, double reach, double side) {
    final d = end - root;
    final far = d.distance;
    final mid = root + d / 2;
    if (far < .01 || far >= reach * .97) return mid;
    final out = math.sqrt(reach * reach - far * far) / 2;
    return mid + Offset(-d.dy, d.dx) / far * out * side;
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);
    final m = _moves[stance]!;
    final p = _Pose.lerp(m.from, m.to, depth.value);
    final (hi, lo) = switch (tone) {
      BuddyTone.friendly => (BuddyInk.friendlyHi, BuddyInk.friendlyLo),
      BuddyTone.calm => (BuddyInk.calmHi, BuddyInk.calmLo),
      BuddyTone.tough => (BuddyInk.toughHi, BuddyInk.toughLo),
    };
    final far = Color.lerp(lo, BuddyInk.ink, .28)!;

    // The floor, so he stands on something.
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(50, 94), width: 78, height: 4),
      Paint()..color = BuddyInk.ink.withValues(alpha: dark ? .5 : .1),
    );

    void limb(Offset root, Offset end, double reach, double side, double w,
        Color ink) {
      final joint = jointOf(root, end, reach, side);
      canvas.drawPath(
        Path()
          ..moveTo(root.dx, root.dy)
          ..lineTo(joint.dx, joint.dy)
          ..lineTo(end.dx, end.dy),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = w
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = ink,
      );
    }

    void foot(Offset at, Color ink) => canvas.drawOval(
          Rect.fromCenter(
              center: at + Offset(m.front ? 0 : 2, 0), width: 11, height: 6.4),
          Paint()..color = ink,
        );

    final hips = m.front ? const Offset(4.5, 0) : Offset.zero;
    final arms = m.front ? const Offset(8, 1) : Offset.zero;
    final farRoot = p.shoulder + arms;
    final nearRoot = p.shoulder + Offset(-arms.dx, arms.dy);
    final behind = m.front ? lo : far;

    if (!m.front) limb(farRoot, p.farHand, _arm, m.farElbow, 5.6, far);
    final leg = m.straight ? 0.0 : (m.front ? _frontLeg : _leg);
    limb(p.hip + hips, p.farFoot, leg, -1, 7.4, behind);
    foot(p.farFoot, behind);
    limb(p.hip - hips, p.nearFoot, leg, m.nearKnee, 7.4, lo);
    foot(p.nearFoot, lo);

    // His body, with the band round it.
    final along = p.shoulder - p.hip;
    final box = Rect.fromPoints(p.hip, p.shoulder).inflate(12);
    canvas.drawLine(
      p.hip,
      p.shoulder,
      Paint()
        ..strokeWidth = 21
        ..strokeCap = StrokeCap.round
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [hi, lo],
        ).createShader(box),
    );
    final unit = along / math.max(along.distance, .01);
    final across = Offset(-unit.dy, unit.dx);
    final waist = p.hip + along * .3;
    canvas.drawLine(
      waist - across * 10.4,
      waist + across * 10.4,
      Paint()
        ..strokeWidth = 5
        ..color = BuddyInk.ink,
    );
    canvas.drawCircle(waist, 1.3, Paint()..color = BuddyInk.trace);

    if (m.front) limb(farRoot, p.farHand, _arm, m.farElbow, 5.6, lo);
    limb(nearRoot, p.nearHand, _arm, m.nearElbow, 5.6, lo);

    _head(canvas, p.head, m.gaze, hi, lo);
    canvas.restore();
  }

  void _head(Canvas canvas, Offset at, Offset gaze, Color hi, Color lo) {
    canvas.drawLine(
      at + const Offset(0, -10),
      at + const Offset(1.5, -15),
      Paint()
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..color = lo,
    );
    final h = at + const Offset(1.5, -17.5);
    canvas.drawPath(
      Path()
        ..moveTo(h.dx, h.dy + 3)
        ..cubicTo(h.dx - 6, h.dy - 1, h.dx - 2.4, h.dy - 5, h.dx, h.dy - 1.6)
        ..cubicTo(h.dx + 2.4, h.dy - 5, h.dx + 6, h.dy - 1, h.dx, h.dy + 3),
      Paint()..color = BuddyInk.heart,
    );
    final skull = Rect.fromCenter(center: at, width: 27, height: 24);
    canvas.drawOval(
      skull,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [hi, lo],
        ).createShader(skull),
    );
    final face = at + gaze;
    for (final x in const [-4.8, 4.8]) {
      final eye = face + Offset(x, -.6);
      canvas.drawOval(Rect.fromCenter(center: eye, width: 5.6, height: 6.6),
          Paint()..color = BuddyInk.white);
      canvas.drawCircle(
          eye + gaze * .28, 1.9, Paint()..color = BuddyInk.ink);
      canvas.drawOval(
        Rect.fromCenter(
            center: face + Offset(x * 1.6, 4.4), width: 3.6, height: 2.2),
        Paint()..color = BuddyInk.cheek.withValues(alpha: .7),
      );
    }
    canvas.drawPath(
      Path()
        ..moveTo(face.dx - 2.4, face.dy + 4.4)
        ..quadraticBezierTo(
            face.dx, face.dy + 7, face.dx + 2.4, face.dy + 4.4),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3
        ..strokeCap = StrokeCap.round
        ..color = BuddyInk.ink,
    );
  }

  @override
  bool shouldRepaint(StancePainter old) =>
      old.stance != stance ||
      old.depth != depth ||
      old.tone != tone ||
      old.dark != dark;
}
