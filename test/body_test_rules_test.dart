// The body tests' rules: a number only for what was really seen, and none when
// the camera lost sight of the person or they never got into position.
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:openstrap_edge/pose/body_test.dart';
import 'package:openstrap_edge/pose/body_test_log.dart';
import 'package:openstrap_edge/pose/pose_check.dart';
import 'package:openstrap_edge/state/prefs.dart';

/// The left side of somebody seen from the side.
Body _side({
  required (double, double) shoulder,
  required (double, double) hip,
  (double, double) knee = (.5, .68),
  (double, double) ankle = (.5, .85),
  (double, double)? elbow,
  (double, double)? wrist,
}) {
  JointAt at((double, double) p) => JointAt(p.$1, p.$2);
  return {
    Joint.shoulderL: at(shoulder),
    Joint.hipL: at(hip),
    Joint.kneeL: at(knee),
    Joint.ankleL: at(ankle),
    if (elbow != null) Joint.elbowL: at(elbow),
    if (wrist != null) Joint.wristL: at(wrist),
  };
}

final _standing = _side(shoulder: (.5, .25), hip: (.5, .5), wrist: (.5, .02));
final _sitting = _side(
    shoulder: (.4, .35), hip: (.4, .6), knee: (.55, .6), ankle: (.55, .85));

/// Facing the phone, with the feet at these heights.
Body _feet(double left, double right) => {
      Joint.hipL: const JointAt(.55, .5),
      Joint.hipR: const JointAt(.45, .5),
      Joint.ankleL: JointAt(.55, left),
      Joint.ankleR: JointAt(.45, right),
    };
final _onLeft = _feet(.9, .7), _onRight = _feet(.7, .9), _onBoth = _feet(.9, .9);

Body _floor({double hipY = .65, bool low = false}) => _side(
      shoulder: (.7, .6),
      hip: (.45, hipY),
      ankle: (.2, .7),
      elbow: low ? (.6, .6) : (.7, .72),
      wrist: low ? (.6, .72) : (.7, .85),
    );

/// Ten pictures a second.
class _Feed {
  final BodyTestRun run;
  int t = 0;
  _Feed(BodyTest test) : run = BodyTestRun(test);

  void see(Body? b, int ms) {
    for (final end = t + ms; t < end; t += 100) {
      run.add(b, t);
    }
  }
}

void main() {
  test('it starts by itself: found, counted down, then go', () {
    final f = _Feed(BodyTest.balanceLeft)..see(null, 3000);
    expect(f.run.phase, TestPhase.find);
    f.see(_onLeft, 1300);
    expect(f.run.phase, TestPhase.count);
    expect(f.run.secondsLeft, 3);
    // Gone again: look for them again.
    f.see(null, 1800);
    expect(f.run.phase, TestPhase.find);
    f.see(_onLeft, 4500);
    expect(f.run.phase, TestPhase.go);
  });

  group('balance', () {
    test('counts the seconds until the foot is down', () {
      final f = _Feed(BodyTest.balanceLeft)
        ..see(_onLeft, 15000)
        ..see(_onBoth, 600);
      expect(f.run.phase, TestPhase.done);
      expect(f.run.result, 10);
    });

    test('ends at a full minute', () {
      final f = _Feed(BodyTest.balanceRight)..see(_onRight, 70000);
      expect(f.run.result, 60);
    });

    test('the other leg does not count', () {
      final f = _Feed(BodyTest.balanceLeft)..see(_onRight, 8000);
      expect(f.run.cue, PoseCue.otherLeg);
      expect(f.run.value, 0);
      f.see(_onRight, 20000);
      expect(f.run.phase, TestPhase.done);
      expect(f.run.result, isNull);
    });

    test('a wobble on the way in starts the clock again', () {
      final f = _Feed(BodyTest.balanceLeft)
        ..see(_onLeft, 5000)
        ..see(_onBoth, 1000);
      expect(f.run.phase, TestPhase.go);
      f
        ..see(_onLeft, 5200)
        ..see(_onBoth, 600);
      expect(f.run.result, 5);
    });

    test('out of sight for a moment does not end it, for longer does', () {
      final f = _Feed(BodyTest.balanceLeft)
        ..see(_onLeft, 9000)
        ..see(null, 1000);
      expect(f.run.phase, TestPhase.go);
      f.see(_onLeft, 2000);
      expect(f.run.phase, TestPhase.go);
      f.see(null, 2000);
      // Only up to when they were last seen.
      expect(f.run.result, 7);
    });
  });

  group('chair stand', () {
    test('counts every full stand in 30 seconds', () {
      final f = _Feed(BodyTest.chairStand)..see(_sitting, 5000);
      for (var i = 0; i < 16; i++) {
        f
          ..see(_standing, 1000)
          ..see(_sitting, 1000);
      }
      expect(f.run.phase, TestPhase.done);
      expect(f.run.result, 15);
    });

    test('one odd picture is not a repetition', () {
      final f = _Feed(BodyTest.chairStand)..see(_sitting, 6000);
      f
        ..see(_standing, 100)
        ..see(_sitting, 1000);
      expect(f.run.value, 0);
    });

    test('losing sight of them gives no result', () {
      final f = _Feed(BodyTest.chairStand)
        ..see(_sitting, 6000)
        ..see(_standing, 1000);
      expect(f.run.value, 1);
      f.see(null, 2000);
      expect(f.run.phase, TestPhase.done);
      expect(f.run.result, isNull);
    });
  });

  group('push-ups', () {
    void five(_Feed f, double hipY) {
      f.see(_floor(hipY: hipY), 5000);
      for (var i = 0; i < 5; i++) {
        f
          ..see(_floor(hipY: hipY, low: true), 700)
          ..see(_floor(hipY: hipY), 700);
      }
    }

    test('are counted, and over after a rest', () {
      final f = _Feed(BodyTest.pushUps);
      five(f, .65);
      expect(f.run.value, 5);
      f.see(_floor(), 8500);
      expect(f.run.phase, TestPhase.done);
      expect(f.run.result, 5);
    });

    test('do not count with sagging hips', () {
      final f = _Feed(BodyTest.pushUps);
      five(f, .85);
      expect(f.run.value, 0);
      expect(f.run.cue, PoseCue.hipsUp);
      f.run.finish();
      expect(f.run.result, isNull);
    });
  });

  test('a plank and a wall sit are timed until Finish', () {
    for (final (test, body) in [
      (BodyTest.plank, _floor()),
      (BodyTest.wallSit, _sitting),
    ]) {
      final f = _Feed(test)..see(body, 10500);
      expect(f.run.value, 6);
      f.run.finish();
      expect(f.run.result, 6, reason: test.name);
    }
  });

  test('Finish before the start is no result', () {
    final f = _Feed(BodyTest.plank)..see(_floor(), 2000);
    f.run.finish();
    expect(f.run.phase, TestPhase.done);
    expect(f.run.result, isNull);
  });

  group('overhead squat', () {
    void three(_Feed f, Body down) {
      f.see(_standing, 5000);
      for (var i = 0; i < 3; i++) {
        f
          ..see(down, 800)
          ..see(_standing, 800);
      }
    }

    test('a deep one has nothing to correct', () {
      final f = _Feed(BodyTest.overheadSquat);
      three(
          f,
          _side(
              shoulder: (.45, .45),
              hip: (.4, .7),
              knee: (.55, .65),
              ankle: (.5, .85),
              wrist: (.47, .2)));
      expect(f.run.phase, TestPhase.done);
      expect(f.run.result, closeTo(122, 2));
      expect(f.run.notes, isEmpty);
    });

    test('a high one, tipped forward with low arms, says all three', () {
      final f = _Feed(BodyTest.overheadSquat);
      three(
          f,
          _side(
              shoulder: (.62, .42),
              hip: (.4, .6),
              knee: (.52, .66),
              ankle: (.5, .85),
              wrist: (.64, .22)));
      expect(f.run.result, closeTo(69, 2));
      expect(f.run.notes, SquatNote.values.toSet());
    });
  });

  group('reach', () {
    final up = _side(
        shoulder: (.5, .3), hip: (.5, .55), elbow: (.5, .18), wrist: (.5, .06));
    final ahead = _side(
        shoulder: (.5, .3), hip: (.5, .55), elbow: (.62, .3), wrist: (.74, .3));

    test('only a height that was held counts', () {
      final f = _Feed(BodyTest.shoulderRaise)
        ..see(ahead, 7000)
        ..see(up, 300)
        ..see(ahead, 13000);
      expect(f.run.phase, TestPhase.done);
      expect(f.run.result, closeTo(90, 1));
    });

    test('held all the way up is 180 degrees', () {
      final f = _Feed(BodyTest.shoulderRaise)..see(up, 20000);
      expect(f.run.result, closeTo(180, 1));
    });

    test('a forward bend needs straight knees', () {
      final bent = _side(shoulder: (.7, .65), hip: (.5, .5));
      final f = _Feed(BodyTest.forwardBend)..see(bent, 20000);
      expect(f.run.result, closeTo(127, 1));

      final knees = _side(
          shoulder: (.7, .65), hip: (.4, .55), knee: (.55, .68));
      final g = _Feed(BodyTest.forwardBend)..see(knees, 20000);
      expect(g.run.cue, PoseCue.kneesStraight);
      expect(g.run.result, isNull);
    });

    test('hardly moving is no result', () {
      final f = _Feed(BodyTest.forwardBend)..see(_standing, 20000);
      expect(f.run.phase, TestPhase.done);
      expect(f.run.result, isNull);
    });
  });

  group('results', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await Prefs.reload();
    });

    test('are kept per test, oldest first', () {
      final day = DateTime(2026, 12, 30, 9);
      BodyTestLog.add(BodyTest.plank, 40, day);
      BodyTestLog.add(BodyTest.plank, 30, day.add(const Duration(days: 1)));
      expect(BodyTestLog.of(BodyTest.plank).map((r) => r.value), [40, 30]);
      expect(BodyTestLog.of(BodyTest.plank).first.at, day);
      expect(BodyTestLog.best(BodyTest.plank), 40);
      expect(BodyTestLog.of(BodyTest.wallSit), isEmpty);
      expect(BodyTestLog.best(BodyTest.wallSit), isNull);
    });

    test('only the latest hundred stay', () {
      for (var i = 0; i < BodyTestLog.keep + 5; i++) {
        BodyTestLog.add(BodyTest.pushUps, i, DateTime(2026, 1, 1, 0, i));
      }
      final all = BodyTestLog.of(BodyTest.pushUps);
      expect(all, hasLength(BodyTestLog.keep));
      expect(all.last.value, BodyTestLog.keep + 4);
    });

    test('unreadable ones are left out, not guessed', () {
      Prefs.setString(Prefs.bodyTests, 'nonsense');
      expect(BodyTestLog.of(BodyTest.plank), isEmpty);
      Prefs.setString(Prefs.bodyTests, '{"plank":[[1,"x"],[5],[9,12]]}');
      expect(BodyTestLog.of(BodyTest.plank).single.value, 12);
    });
  });
}
