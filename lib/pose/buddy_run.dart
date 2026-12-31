// BUDDY RUN: things come towards the buddy and your body moves him. Jump over
// the logs, squat under the bars, reach up for the stars.
//
// Only the rules, on a clock that is handed in. The screen is in
// lib/ui2/screens/buddy_play.dart.

import 'dart:math' as math;

import 'pose_check.dart';

enum RunMove { jump, squat, reach }

/// Reads the three moves from somebody facing the phone, against how they stood
/// at the start. Everything is measured in lengths of their own back, so it
/// does not matter how far away they are.
class MoveReader {
  static const int _standMs = 700;
  static const int _lostMs = 600;

  double? _hip, _shoulder, _back;
  final _tries = <(int, double, double, double)>[];
  int? _seenAt, _low, _air;
  int _at = 0;

  /// What they are doing in the last picture.
  final Set<RunMove> now = {};

  /// Whether they are in the picture and it is known how they stand.
  bool get ready => _hip != null && _seenAt != null && _at - _seenAt! < _lostMs;

  void reset() {
    _hip = _shoulder = _back = _seenAt = _low = _air = null;
    _tries.clear();
    now.clear();
  }

  static double? _mid(Body b, (Joint, Joint) pair) {
    final (l, r) = (b[pair.$1], b[pair.$2]);
    return l == null || r == null ? null : (l.y + r.y) / 2;
  }

  void add(Body? body, int atMs) {
    if (atMs < _at) reset();
    _at = atMs;
    final hip = body == null ? null : _mid(body, kHip);
    final shoulder = body == null ? null : _mid(body, kShoulder);
    if (hip == null || shoulder == null || hip - shoulder < .03) {
      now.clear();
      _tries.clear();
      // Somebody who left comes back somewhere else.
      if (_seenAt != null && atMs - _seenAt! > 2000) reset();
      _at = atMs;
      return;
    }
    _seenAt = atMs;
    if (_hip == null) {
      _learn(atMs, hip, shoulder);
      return;
    }
    final back = _back!;
    final hipDown = (hip - _hip!) / back;
    final shoulderDown = (shoulder - _shoulder!) / back;
    // Both ends of the back: a bow lowers the shoulders alone.
    final low = math.min(hipDown, shoulderDown) >
        (now.contains(RunMove.squat) ? .18 : .28);
    final air = math.max(hipDown, shoulderDown) <
        (now.contains(RunMove.jump) ? -.05 : -.11);
    _set(RunMove.squat, low);
    _set(RunMove.jump, air);
    _set(RunMove.reach, _reaching(body!, shoulder, back));

    _low = low ? _low ?? atMs : null;
    _air = air ? _air ?? atMs : null;
    // Nobody hangs in the air: they stepped back or moved the phone. The same
    // for a squat that never ends.
    if ((_air != null && atMs - _air! > 1200) ||
        (_low != null && atMs - _low! > 6000)) {
      reset();
      _at = _seenAt = atMs;
      return;
    }
    // They drift nearer and further while they play.
    if (!low && !air && hipDown.abs() < .1) {
      _hip = _hip! + (hip - _hip!) * .02;
      _shoulder = _shoulder! + (shoulder - _shoulder!) * .02;
      _back = back + (hip - shoulder - back) * .02;
    }
  }

  void _set(RunMove m, bool on) => on ? now.add(m) : now.remove(m);

  bool _reaching(Body b, double shoulder, double back) {
    final least = now.contains(RunMove.reach) ? .4 : .55;
    for (final j in const [Joint.wristL, Joint.wristR]) {
      final w = b[j];
      if (w != null && shoulder - w.y > least * back) return true;
    }
    return false;
  }

  /// Standing still for a moment says where standing is.
  void _learn(int atMs, double hip, double shoulder) {
    _tries.add((atMs, hip, shoulder, hip - shoulder));
    _tries.removeWhere((t) => atMs - t.$1 > _standMs);
    if (_tries.length < 4 || atMs - _tries.first.$1 < _standMs * .7) return;
    double mean(double Function((int, double, double, double)) of) =>
        _tries.map(of).reduce((a, b) => a + b) / _tries.length;
    final (h, s, b) = (mean((t) => t.$2), mean((t) => t.$3), mean((t) => t.$4));
    if (_tries.any((t) => (t.$2 - h).abs() > .08 * b)) return;
    _hip = h;
    _shoulder = s;
    _back = b;
    _tries.clear();
  }
}

/// One thing on its way: at the buddy at second [at] of the round.
class RunItem {
  final RunMove move;
  final double at;

  /// Null until it is decided, then whether they made it.
  bool? made;

  /// When it was decided.
  double doneAt = 0;
  RunItem(this.move, this.at);
}

class BuddyRun {
  /// How long a round is, in seconds.
  final int length;

  /// Off for a quiet round without jumping.
  final bool jumps;
  final math.Random _random;

  BuddyRun({this.length = 60, this.jumps = true, math.Random? random})
      : _random = random ?? math.Random();

  /// A move counts from a little before the thing arrives until a little after:
  /// the camera needs a moment too.
  static const double early = .45, late = .3;

  /// How far ahead things can be seen, in seconds.
  static const double ahead = 3;

  double t = 0;
  int score = 0, streak = 0, bestStreak = 0;
  final Map<RunMove, int> made = {for (final m in RunMove.values) m: 0};
  int missed = 0;
  final List<RunItem> items = [];
  double _next = ahead;

  /// Moves they came back out of since one last counted, so standing with both
  /// arms up all round collects a single star.
  final Set<RunMove> _fresh = {...RunMove.values};

  bool get over => t >= length;

  /// How much one is worth: more with every five in a row.
  int get times => math.min(5, 1 + streak ~/ 5);

  /// Seconds between two things, less and less.
  double get gap => 2.7 - 1.1 * math.min(1, t / length);

  void step(double dt, Set<RunMove> now) {
    if (over || dt <= 0) return;
    t += dt;
    _fresh.addAll(RunMove.values.where((m) => !now.contains(m)));
    while (_next < t + ahead && _next < length - 1) {
      items.add(RunItem(_pick(), _next));
      _next += gap;
    }
    for (final i in items) {
      if (i.made != null || t < i.at - early) continue;
      if (now.contains(i.move) && _fresh.remove(i.move)) {
        _decide(i, true);
        score += 10 * times;
        streak++;
        bestStreak = math.max(bestStreak, streak);
        made[i.move] = made[i.move]! + 1;
      } else if (t > i.at + late) {
        _decide(i, false);
        streak = 0;
        missed++;
      }
    }
    items.removeWhere((i) => i.at < t - 1.5);
  }

  void _decide(RunItem i, bool made) {
    i.made = made;
    i.doneAt = t;
  }

  /// The one to say aloud next: near enough to act on, not here yet.
  RunItem? get coming {
    for (final i in items) {
      if (i.made == null && i.at - t < 1.5 && i.at - t > .6) return i;
    }
    return null;
  }

  RunMove? _last, _before;
  RunMove _pick() {
    final from = [
      for (final m in RunMove.values)
        // Never three of a kind in a row.
        if ((jumps || m != RunMove.jump) && !(m == _last && m == _before)) m,
    ];
    final m = from[_random.nextInt(from.length)];
    _before = _last;
    return _last = m;
  }
}
