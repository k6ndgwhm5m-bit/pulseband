// IS THIS POSITION RIGHT? Joint positions in, one correction out.
//
// Pure rules over the angles between joints a camera saw. They are a coach's
// rough eye, not a measurement: nothing here is stored or scored (the timed
// tests are in body_test.dart), and a joint that was not seen clearly gives no
// verdict at all.

import 'dart:math' as math;

enum Stance { squat, lunge, pushUp, plank, armsUp, tree, forwardBend }

extension StanceKind on Stance {
  /// Held for time rather than repeated.
  bool get held =>
      this == Stance.plank ||
      this == Stance.tree ||
      this == Stance.forwardBend;

  /// Read best from the side; the rest facing the phone.
  bool get sideOn => this != Stance.armsUp && this != Stance.tree;
}

enum Joint {
  shoulderL, shoulderR, elbowL, elbowR, wristL, wristR, //
  hipL, hipR, kneeL, kneeR, ankleL, ankleR,
}

/// A joint in the upright picture: x to the right and y DOWN, both in units of
/// the picture's height, so an angle is the angle that was seen.
class JointAt {
  final double x, y, sure;
  const JointAt(this.x, this.y, [this.sure = 1]);
}

typedef Body = Map<Joint, JointAt>;

/// What to tell them. [good] is the position itself; [ready] the start of a
/// repetition, where nothing is wrong yet.
enum PoseCue {
  noBody,
  notAllSeen,
  ready,
  good,
  goLower,
  chestUp,
  backUpright,
  hipsUp,
  hipsDown,
  getDown,
  armsUp,
  armsStraight,
  liftFoot,
  standTall,
  kneesStraight,
  otherLeg,
  sitDown,
  keepGoing,
  feetHidden,
  turnSide;

  /// Not enough of them in the picture for any verdict.
  bool get unseen =>
      this == noBody || this == notAllSeen || this == feetHidden;
}

/// Below this a joint counts as not seen.
const double kJointSure = .3;

/// The body from what the camera sends, or null when nobody is there.
Body? bodyFrom(Object? raw) {
  if (raw is! Map) return null;
  final out = <Joint, JointAt>{};
  for (final j in Joint.values) {
    final v = raw[j.name];
    if (v is! List || v.length < 3) continue;
    final n = [for (final e in v.take(3)) e is num ? e.toDouble() : double.nan];
    if (n.any((e) => !e.isFinite) || n[2] < kJointSure) continue;
    out[j] = JointAt(n[0], n[1], n[2]);
  }
  return out.isEmpty ? null : out;
}

/// The angle at [b] in degrees, 180 for a straight line.
double jointAngle(JointAt a, JointAt b, JointAt c) {
  final one = math.atan2(a.y - b.y, a.x - b.x);
  final two = math.atan2(c.y - b.y, c.x - b.x);
  final d = (one - two).abs() * 180 / math.pi;
  return d > 180 ? 360 - d : d;
}

/// How far the line from [low] to [high] is off upright, in degrees.
double bodyLean(JointAt low, JointAt high) =>
    math.atan2((high.x - low.x).abs(), low.y - high.y).abs() * 180 / math.pi;

JointAt _mid(JointAt a, JointAt b) => JointAt((a.x + b.x) / 2, (a.y + b.y) / 2);

/// One side of a body: the joints of [need] on the side seen more clearly, or
/// null when neither side shows them all.
List<JointAt>? bodySide(Body b, List<(Joint, Joint)> need) {
  List<JointAt>? best;
  var bestSure = 0.0;
  for (final left in const [true, false]) {
    final got = [for (final (l, r) in need) b[left ? l : r]];
    if (got.contains(null)) continue;
    final all = got.cast<JointAt>();
    final sure = all.fold(0.0, (s, j) => s + j.sure);
    if (sure > bestSure) (best, bestSure) = (all, sure);
  }
  return best;
}

const kShoulder = (Joint.shoulderL, Joint.shoulderR);
const kElbow = (Joint.elbowL, Joint.elbowR);
const kWrist = (Joint.wristL, Joint.wristR);
const kHip = (Joint.hipL, Joint.hipR);
const kKnee = (Joint.kneeL, Joint.kneeR);
const kAnkle = (Joint.ankleL, Joint.ankleR);

/// Shoulder width against the length of the back, as seen: about .8 facing the
/// phone and near 0 side-on. Null when either cannot be seen.
double? _broad(Body b) {
  final (sl, sr) = (b[Joint.shoulderL], b[Joint.shoulderR]);
  final (hl, hr) = (b[Joint.hipL], b[Joint.hipR]);
  if (sl == null || sr == null || hl == null || hr == null) return null;
  final (s, h) = (_mid(sl, sr), _mid(hl, hr));
  final back = math.sqrt(math.pow(s.x - h.x, 2) + math.pow(s.y - h.y, 2));
  if (back <= 0) return null;
  return math.sqrt(math.pow(sl.x - sr.x, 2) + math.pow(sl.y - sr.y, 2)) / back;
}

/// What is missing: only the feet, or more than that.
PoseCue _missing(Body b) =>
    bodySide(b, const [kShoulder, kHip]) != null &&
            b[Joint.ankleL] == null &&
            b[Joint.ankleR] == null
        ? PoseCue.feetHidden
        : PoseCue.notAllSeen;

/// What this one picture says about [stance]. The cue before it, [was], keeps
/// a few degrees in its favour, so a body right at a limit does not flicker
/// between two cues.
PoseCue checkPose(Stance stance, Body? body, {PoseCue? was}) {
  if (body == null) return PoseCue.noBody;
  double keep(PoseCue c) => was == c ? 5 : 0;
  // A knee bent towards the phone looks straight, so no verdict from there.
  if (stance == Stance.squat ||
      stance == Stance.lunge ||
      stance == Stance.forwardBend) {
    if ((_broad(body) ?? 0) > (was == PoseCue.turnSide ? .5 : .6)) {
      return PoseCue.turnSide;
    }
  }
  switch (stance) {
    case Stance.squat:
      final s = bodySide(body, const [kShoulder, kHip, kKnee, kAnkle]);
      if (s == null) return _missing(body);
      final [shoulder, hip, knee, ankle] = s;
      final bend = jointAngle(hip, knee, ankle);
      if (bend > 155 - keep(PoseCue.ready)) return PoseCue.ready;
      if (bodyLean(hip, shoulder) > 50 - keep(PoseCue.chestUp)) return PoseCue.chestUp;
      return bend > 110 - keep(PoseCue.goLower) + keep(PoseCue.good)
          ? PoseCue.goLower
          : PoseCue.good;

    case Stance.lunge:
      final (hl, kl, al) =
          (body[Joint.hipL], body[Joint.kneeL], body[Joint.ankleL]);
      final (hr, kr, ar) =
          (body[Joint.hipR], body[Joint.kneeR], body[Joint.ankleR]);
      final s = bodySide(body, const [kShoulder, kHip]);
      if (hl == null || kl == null || al == null || //
          hr == null || kr == null || ar == null || s == null) {
        return _missing(body);
      }
      final left = jointAngle(hl, kl, al), right = jointAngle(hr, kr, ar);
      if (math.min(left, right) > 150 - keep(PoseCue.ready)) return PoseCue.ready;
      if (bodyLean(s[1], s[0]) > 25 - keep(PoseCue.backUpright)) {
        return PoseCue.backUpright;
      }
      return math.max(left, right) >
              125 - keep(PoseCue.goLower) + keep(PoseCue.good)
          ? PoseCue.goLower
          : PoseCue.good;

    case Stance.pushUp:
    case Stance.plank:
      final s = bodySide(body, const [kShoulder, kHip, kAnkle]);
      if (s == null) return _missing(body);
      final [shoulder, hip, ankle] = s;
      if (bodyLean(ankle, shoulder) < 45) return PoseCue.getDown;
      if (jointAngle(shoulder, hip, ankle) <
          160 + keep(PoseCue.hipsUp) + keep(PoseCue.hipsDown)) {
        final t = (hip.x - ankle.x) / (shoulder.x - ankle.x);
        final line = ankle.y + (shoulder.y - ankle.y) * t;
        return hip.y > line ? PoseCue.hipsUp : PoseCue.hipsDown;
      }
      if (stance == Stance.plank) return PoseCue.good;
      final arm = bodySide(body, const [kShoulder, kElbow, kWrist]);
      if (arm == null) return PoseCue.notAllSeen;
      final bend = jointAngle(arm[0], arm[1], arm[2]);
      if (bend > 150 - keep(PoseCue.ready)) return PoseCue.ready;
      return bend > 110 - keep(PoseCue.goLower) + keep(PoseCue.good)
          ? PoseCue.goLower
          : PoseCue.good;

    case Stance.armsUp:
      var lowest = 180.0;
      for (final (s, e, w) in [
        (kShoulder.$1, kElbow.$1, kWrist.$1),
        (kShoulder.$2, kElbow.$2, kWrist.$2),
      ]) {
        final (shoulder, elbow, wrist) = (body[s], body[e], body[w]);
        if (shoulder == null || elbow == null || wrist == null) {
          return PoseCue.notAllSeen;
        }
        if (wrist.y > shoulder.y) return PoseCue.armsUp;
        lowest = math.min(lowest, jointAngle(shoulder, elbow, wrist));
      }
      if (lowest < 110) return PoseCue.ready;
      return lowest < 150 + keep(PoseCue.armsStraight) - keep(PoseCue.good)
          ? PoseCue.armsStraight
          : PoseCue.good;

    case Stance.tree:
      final (sl, sr) = (body[Joint.shoulderL], body[Joint.shoulderR]);
      final (hl, hr) = (body[Joint.hipL], body[Joint.hipR]);
      final (al, ar) = (body[Joint.ankleL], body[Joint.ankleR]);
      if (sl == null || sr == null || hl == null || //
          hr == null || al == null || ar == null) {
        return _missing(body);
      }
      final hip = _mid(hl, hr);
      final leg = math.max(al.y, ar.y) - hip.y;
      if (leg <= 0) return PoseCue.notAllSeen;
      if ((al.y - ar.y).abs() < leg * .2) return PoseCue.liftFoot;
      return bodyLean(hip, _mid(sl, sr)) >
              12 - keep(PoseCue.standTall) / 2 + keep(PoseCue.good) / 2
          ? PoseCue.standTall
          : PoseCue.good;

    case Stance.forwardBend:
      final s = bodySide(body, const [kShoulder, kHip, kKnee, kAnkle]);
      if (s == null) return _missing(body);
      final [shoulder, hip, knee, ankle] = s;
      if (jointAngle(hip, knee, ankle) < 155 + keep(PoseCue.kneesStraight)) {
        return PoseCue.kneesStraight;
      }
      final fold = 180 - jointAngle(shoulder, hip, knee);
      return fold < 60 + keep(PoseCue.goLower) - keep(PoseCue.good)
          ? PoseCue.goLower
          : PoseCue.good;
  }
}

/// Follows one exercise over time: settles the cue so a single odd picture does
/// not flicker on screen, and counts what was done in the right position.
class PoseCoach {
  final Stance stance;
  PoseCoach(this.stance);

  /// A cue has to be seen this long before it is said.
  static const int settleMs = 350;

  /// A gap longer than this between pictures adds nothing to the hold.
  static const int _gapMs = 1000;

  PoseCue cue = PoseCue.noBody;
  int reps = 0;
  int heldMs = 0;

  PoseCue _next = PoseCue.noBody;
  int _since = 0;
  int? _last;

  /// A turning point has to be in this many pictures, and last this long, to
  /// count. Shorter than [settleMs]: a brisk squat is at the bottom for a
  /// moment only, and one odd picture still is not a repetition.
  static const int _turnPictures = 2, _turnMs = 100;
  bool _deep = false;
  int _same = 0;

  void add(Body? body, int atMs) {
    final seen = checkPose(stance, body, was: _next);
    if (seen != _next) {
      _next = seen;
      _since = atMs;
      _same = 0;
    }
    _same++;
    final last = _last;
    final gap = last == null ? 0 : atMs - last;
    _last = atMs;
    if (stance.held && cue == PoseCue.good && seen == PoseCue.good) {
      if (gap > 0 && gap <= _gapMs) heldMs += gap;
    }
    if (!stance.held) _count(atMs);
    if (atMs - _since >= settleMs) cue = _next;
  }

  void _count(int atMs) {
    final ms = atMs - _since;
    if (_next == PoseCue.noBody) {
      // They walked off half way through one.
      if (ms >= settleMs) _deep = false;
      return;
    }
    if (_same < _turnPictures || ms < _turnMs) return;
    if (_next == PoseCue.good) {
      _deep = true;
    } else if (_deep && (_next == PoseCue.ready || _next == PoseCue.armsUp)) {
      _deep = false;
      reps++;
    }
  }
}
