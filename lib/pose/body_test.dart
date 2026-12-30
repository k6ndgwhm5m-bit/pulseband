// BODY TESTS: how long, how many or how far, read from the joints a camera saw.
//
// Pure rules, like pose_check.dart. A number comes out only when the whole
// movement was seen; a test the camera lost sight of ends with no result
// rather than with a guess. The angles are the camera's estimate from one
// side, not a clinical measurement, and nothing here grades a person.

import 'dart:math' as math;

import 'pose_check.dart';

enum TestArea { balance, strength, flexibility }

enum TestUnit { seconds, reps, degrees }

/// The names are the keys results are saved under: do not rename them.
enum BodyTest {
  balanceLeft(TestArea.balance, TestUnit.seconds, Stance.tree),
  balanceRight(TestArea.balance, TestUnit.seconds, Stance.tree),
  chairStand(TestArea.strength, TestUnit.reps, Stance.squat),
  pushUps(TestArea.strength, TestUnit.reps, Stance.pushUp),
  plank(TestArea.strength, TestUnit.seconds, Stance.plank),
  wallSit(TestArea.strength, TestUnit.seconds, Stance.squat),
  overheadSquat(TestArea.flexibility, TestUnit.degrees, Stance.squat),
  shoulderRaise(TestArea.flexibility, TestUnit.degrees, Stance.armsUp),
  forwardBend(TestArea.flexibility, TestUnit.degrees, Stance.forwardBend);

  final TestArea area;
  final TestUnit unit;

  /// What the buddy shows for it.
  final Stance shown;
  const BodyTest(this.area, this.unit, this.shown);

  /// Read from the side; the balance tests face the phone.
  bool get sideOn => area != TestArea.balance;

  /// Ends when the person does, so there is a button for it.
  bool get openEnded => this == pushUps || this == plank || this == wallSit;
}

/// [find] until the whole body is seen, [count] the countdown, [go] the test.
enum TestPhase { find, count, go, done }

/// What a squat showed that can be worked on.
enum SquatNote { deeper, chest, arms }

/// Repetitions between two angles. Both ends have to be seen in two pictures
/// running, so one odd picture is not a repetition.
class _Cycle {
  final double low, high;
  _Cycle(this.low, this.high);
  int _lowRun = 0, _highRun = 0;
  bool down = false;

  /// True when this angle finishes a repetition.
  bool add(double angle) {
    _lowRun = angle <= low ? _lowRun + 1 : 0;
    _highRun = angle >= high ? _highRun + 1 : 0;
    if (_lowRun >= 2) down = true;
    if (!down || _highRun < 2) return false;
    down = false;
    return true;
  }
}

/// The furthest angle that was kept for a moment, not merely passed through.
class _Kept {
  final int spanMs;
  _Kept(this.spanMs);
  final List<(int, double)> _seen = [];
  double? best;

  void add(double angle, int atMs) {
    // A break in the pictures is not a hold.
    if (_seen.isNotEmpty && atMs - _seen.last.$1 > 400) _seen.clear();
    _seen.add((atMs, angle));
    while (_seen.length > 1 && atMs - _seen[1].$1 >= spanMs) {
      _seen.removeAt(0);
    }
    if (_seen.length < 3 || atMs - _seen.first.$1 < spanMs) return;
    final least = _seen.map((e) => e.$2).reduce(math.min);
    if (best == null || least > best!) best = least;
  }

  void miss() => _seen.clear();
}

/// One go at a [test], fed one picture at a time.
class BodyTestRun {
  final BodyTest test;
  BodyTestRun(this.test);

  /// The whole body has to be seen this long before the countdown.
  static const int findMs = 1200;
  static const int countMs = 3000;

  /// The balance test stops here: a full minute.
  static const int balanceCapMs = 60000;
  static const int chairMs = 30000;
  static const int reachMs = 15000;
  static const int squatMs = 30000;
  static const int squats = 3;

  /// Never got into position in this long: no result.
  static const int waitMs = 20000;

  /// Push-ups are over after this long without another.
  static const int restMs = 8000;

  /// A hold is over when it was broken for this long.
  static const int breakMs = 400;

  /// Unseen for longer than this, a hold is over; a timed count is worthless.
  static const int unseenMs = 1500;

  TestPhase phase = TestPhase.find;
  PoseCue cue = PoseCue.noBody;

  /// Shown while it runs: whole seconds, repetitions or degrees so far.
  int value = 0;

  /// The answer once [phase] is done; null when there is none.
  int? result;
  final Set<SquatNote> notes = {};

  int _now = 0;
  int? _seenFrom, _phaseAt;
  int _lastSeen = 0;
  PoseCue _next = PoseCue.noBody;
  int _nextAt = 0;

  // Holds.
  int? _holdFrom;
  int _holdLast = 0;

  // Repetitions.
  late final _Cycle _cycle = switch (test) {
    BodyTest.chairStand => _Cycle(115, 155),
    BodyTest.pushUps => _Cycle(110, 150),
    _ => _Cycle(125, 155),
  };
  int _reps = 0;
  int? _repAt;

  // Angles.
  late final _kept = _Kept(test == BodyTest.overheadSquat ? 160 : 600);
  double _deepest = 0;
  double _chest = 0, _arms = 180;

  /// Whole seconds left of the countdown, or of a test with a set length.
  int? get secondsLeft {
    final from = _phaseAt;
    if (from == null) return null;
    final long = switch (phase) {
      TestPhase.count => countMs,
      TestPhase.go => switch (test) {
          BodyTest.chairStand => chairMs,
          BodyTest.shoulderRaise || BodyTest.forwardBend => reachMs,
          _ => 0,
        },
      _ => 0,
    };
    if (long == 0) return null;
    return ((from + long - _now) / 1000).ceil().clamp(0, long ~/ 1000);
  }

  void add(Body? body, int atMs) {
    if (phase == TestPhase.done) return;
    _now = atMs;
    final read = _read(body);
    final seen = read.cue != PoseCue.noBody && read.cue != PoseCue.notAllSeen;
    if (seen) _lastSeen = atMs;
    _settle(read.cue, atMs);
    switch (phase) {
      case TestPhase.find:
        if (!seen) {
          _seenFrom = null;
        } else if (atMs - (_seenFrom ??= atMs) >= findMs) {
          _to(TestPhase.count);
        }
      case TestPhase.count:
        if (atMs - _lastSeen > unseenMs) {
          _seenFrom = null;
          _to(TestPhase.find);
        } else if (atMs - _phaseAt! >= countMs) {
          _to(TestPhase.go);
        }
      case TestPhase.go:
        _go(read, seen);
      case TestPhase.done:
    }
  }

  /// They pressed Finish.
  void finish() {
    if (phase == TestPhase.done) return;
    if (phase != TestPhase.go) return _end(null);
    switch (test.unit) {
      case TestUnit.seconds:
        _endHold();
      case TestUnit.reps:
        // Half a chair test is not a chair test.
        _end(test == BodyTest.pushUps && _reps > 0 ? _reps : null);
      case TestUnit.degrees:
        _endAngle();
    }
  }

  void _to(TestPhase next) {
    phase = next;
    _phaseAt = _now;
  }

  void _end(int? answer) {
    result = answer;
    _to(TestPhase.done);
  }

  void _settle(PoseCue seen, int atMs) {
    if (seen != _next) {
      _next = seen;
      _nextAt = atMs;
    }
    if (atMs - _nextAt >= PoseCoach.settleMs) cue = seen;
  }

  void _go(_Read read, bool seen) {
    final ran = _now - _phaseAt!;
    final unseen = _now - _lastSeen > unseenMs;
    switch (test.unit) {
      case TestUnit.seconds:
        _hold(read.cue == PoseCue.good, seen, unseen, ran);

      case TestUnit.reps:
        final angle = read.angle;
        if (angle != null && _cycle.add(angle)) {
          value = ++_reps;
          _repAt = _now;
        }
        if (test == BodyTest.chairStand) {
          if (unseen) return _end(null);
          // None at all is an answer too, once they were seen all through.
          if (ran >= chairMs) _end(_reps);
        } else if (_now - (_repAt ?? _phaseAt!) >=
            (_repAt == null ? waitMs : restMs)) {
          _end(_reps == 0 ? null : _reps);
        }

      case TestUnit.degrees:
        final angle = read.angle;
        if (angle == null) {
          _kept.miss();
        } else {
          _kept.add(angle, _now);
          value = (_kept.best ?? 0).round();
          if (test == BodyTest.overheadSquat) _squat(read, angle);
        }
        if (test == BodyTest.overheadSquat
            ? _reps >= squats || ran >= squatMs
            : ran >= reachMs) {
          _endAngle();
        }
    }
  }

  void _hold(bool good, bool seen, bool unseen, int ran) {
    if (good) {
      _holdFrom ??= _now;
      _holdLast = _now;
      value = (_now - _holdFrom!) ~/ 1000;
      if (test.area == TestArea.balance && _now - _holdFrom! >= balanceCapMs) {
        _endHold();
      }
      return;
    }
    if (_holdFrom == null) {
      if (ran >= waitMs) _end(null);
      return;
    }
    // Out of sight for a moment is not the same as letting go.
    if (!seen && !unseen) return;
    if (_now - _holdLast < breakMs) return;
    if (_holdLast - _holdFrom! < 1000) {
      // They were only getting into it.
      _holdFrom = null;
      value = 0;
      return;
    }
    _endHold();
  }

  void _endHold() {
    final from = _holdFrom;
    final held = from == null ? 0 : _holdLast - from;
    _end(held < 1000 ? null : held ~/ 1000);
  }

  void _squat(_Read read, double bend) {
    if (_cycle.add(180 - bend)) _reps++;
    if (bend < 40 || bend < _deepest - 5) return;
    // Judged at the bottom, where it shows.
    if (bend > _deepest) _deepest = bend;
    _chest = read.lean ?? _chest;
    _arms = read.arms ?? _arms;
  }

  void _endAngle() {
    final best = _kept.best;
    // Hardly moved: that is not the test, and says nothing about them.
    final least = test == BodyTest.overheadSquat ? 40 : 30;
    if (best == null || best < least) return _end(null);
    if (test == BodyTest.overheadSquat) {
      if (best < 90) notes.add(SquatNote.deeper);
      if (_chest > 45) notes.add(SquatNote.chest);
      if (_arms < 150) notes.add(SquatNote.arms);
    }
    _end(best.round());
  }

  _Read _read(Body? body) {
    if (body == null) return const _Read(PoseCue.noBody);
    const none = _Read(PoseCue.notAllSeen);
    switch (test) {
      case BodyTest.balanceLeft:
      case BodyTest.balanceRight:
        final left = test == BodyTest.balanceLeft;
        final (hl, hr) = (body[Joint.hipL], body[Joint.hipR]);
        final stand = body[left ? Joint.ankleL : Joint.ankleR];
        final other = body[left ? Joint.ankleR : Joint.ankleL];
        if (hl == null || hr == null || stand == null || other == null) {
          return none;
        }
        final leg = math.max(stand.y, other.y) - (hl.y + hr.y) / 2;
        if (leg <= 0) return none;
        final lift = (stand.y - other.y) / leg;
        return _Read(lift > .12
            ? PoseCue.good
            : lift < -.12
                ? PoseCue.otherLeg
                : PoseCue.liftFoot);

      case BodyTest.plank:
        return _Read(checkPose(Stance.plank, body));

      case BodyTest.pushUps:
        final cue = checkPose(Stance.pushUp, body);
        final arm = bodySide(body, const [kShoulder, kElbow, kWrist]);
        // Only counted with the body in one line.
        final counts = cue == PoseCue.ready ||
            cue == PoseCue.good ||
            cue == PoseCue.goLower;
        return _Read(cue,
            angle: counts && arm != null
                ? jointAngle(arm[0], arm[1], arm[2])
                : null);

      case BodyTest.wallSit:
      case BodyTest.chairStand:
        final s = bodySide(body, const [kShoulder, kHip, kKnee, kAnkle]);
        if (s == null) return none;
        final bend = jointAngle(s[1], s[2], s[3]);
        if (test == BodyTest.chairStand) {
          return _Read(
              phase != TestPhase.go && bend > 125
                  ? PoseCue.sitDown
                  : PoseCue.keepGoing,
              angle: bend);
        }
        return _Read(bend > 125
            ? PoseCue.goLower
            : bend < 60
                ? PoseCue.hipsUp
                : bodyLean(s[1], s[0]) > 25
                    ? PoseCue.backUpright
                    : PoseCue.good);

      case BodyTest.overheadSquat:
        final s = bodySide(
            body, const [kShoulder, kHip, kKnee, kAnkle, kWrist]);
        if (s == null) return none;
        final bend = 180 - jointAngle(s[1], s[2], s[3]);
        final arms = jointAngle(s[1], s[0], s[4]);
        return _Read(
          arms < 120
              ? PoseCue.armsUp
              : bend < 55
                  ? PoseCue.goLower
                  : PoseCue.good,
          // Without the arms up it is another exercise.
          angle: arms < 120 ? null : bend,
          lean: bodyLean(s[1], s[0]),
          arms: arms,
        );

      case BodyTest.shoulderRaise:
        final s = bodySide(body, const [kShoulder, kElbow, kWrist, kHip]);
        if (s == null) return none;
        if (jointAngle(s[0], s[1], s[2]) < 145) {
          return const _Read(PoseCue.armsStraight);
        }
        final raised = jointAngle(s[3], s[0], s[2]);
        // Leaning back would do the work of the shoulders.
        if (bodyLean(s[3], s[0]) > 15) return const _Read(PoseCue.standTall);
        return _Read(raised < 60 ? PoseCue.armsUp : PoseCue.good,
            angle: raised);

      case BodyTest.forwardBend:
        final s = bodySide(body, const [kShoulder, kHip, kKnee, kAnkle]);
        if (s == null) return none;
        if (jointAngle(s[1], s[2], s[3]) < 155) {
          return const _Read(PoseCue.kneesStraight);
        }
        final fold = 180 - jointAngle(s[0], s[1], s[2]);
        return _Read(fold < 60 ? PoseCue.goLower : PoseCue.good, angle: fold);
    }
  }
}

class _Read {
  final PoseCue cue;
  final double? angle, lean, arms;
  const _Read(this.cue, {this.angle, this.lean, this.arms});
}
