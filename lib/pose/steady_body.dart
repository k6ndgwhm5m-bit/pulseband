// THE SAME BODY FROM ONE PICTURE TO THE NEXT. The camera finds the joints anew
// in every picture, so they tremble, one drops out for a moment, and now and
// then one lands somewhere else for a single picture. Taken straight, that
// moves an angle by ten degrees and more on somebody standing still.
//
// Nothing is invented: a joint that is gone for longer than [holdMs] is gone.

import 'dart:math' as math;

import 'pose_check.dart';

class SteadyBody {
  /// How long a joint that dropped out stays where it was last seen.
  static const int holdMs = 250;

  /// Further than this between two pictures, in picture heights, has to be seen
  /// twice before it is believed.
  static const double _leap = .25;

  /// After a break this long nothing before it says where a joint is now.
  static const int _breakMs = 600;

  final _joints = <Joint, _Track>{};

  void reset() => _joints.clear();

  Body? add(Body? seen, int atMs) {
    _joints.removeWhere((j, t) => atMs - t.at > (t.leap == null &&
            seen != null && seen.containsKey(j)
        ? _breakMs
        : holdMs));
    seen?.forEach((j, at) {
      final t = _joints[j];
      t == null ? _joints[j] = _Track(at, atMs) : t.follow(at, atMs);
    });
    if (_joints.isEmpty) return null;
    return {for (final e in _joints.entries) e.key: e.value.now};
  }
}

class _Track {
  JointAt now;
  int at;

  /// Where it leapt to in the last picture, not believed yet.
  JointAt? leap;
  double _speed = 0;
  _Track(this.now, this.at);

  static double _share(double dt, double hz) {
    final tau = 1 / (2 * math.pi * hz);
    return dt / (dt + tau);
  }

  static double _far(JointAt a, JointAt b) =>
      math.sqrt(math.pow(a.x - b.x, 2) + math.pow(a.y - b.y, 2));

  void follow(JointAt to, int atMs) {
    final dt = (atMs - at) / 1000;
    if (dt <= 0) return;
    if (_far(now, to) > SteadyBody._leap) {
      final before = leap;
      if (before == null || _far(before, to) > SteadyBody._leap / 2) {
        // `at` stays: a joint that keeps leaping about is lost, not held.
        leap = to;
        return;
      }
      now = to;
      at = atMs;
      leap = null;
      _speed = 0;
      return;
    }
    leap = null;
    // Still: smoothed hard. Moving: followed closely, so the bottom of a quick
    // squat is not rounded off.
    _speed += (_far(now, to) / dt - _speed) * _share(dt, 2);
    final k = _share(dt, 1.5 + 12 * _speed);
    // How sure it is changes slowly, so the side of the body that is read does
    // not change from picture to picture.
    now = JointAt(now.x + (to.x - now.x) * k, now.y + (to.y - now.y) * k,
        now.sure + (to.sure - now.sure) * _share(dt, .5));
    at = atMs;
  }
}
