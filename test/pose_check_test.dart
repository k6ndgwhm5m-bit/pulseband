// The position check: a right position is called right, a wrong one gets the
// correction for it, and joints that were not seen give no verdict.
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/pose/pose_check.dart';

Body _both(Map<String, (double, double)> at) => {
      for (final e in at.entries)
        for (final side in const ['L', 'R'])
          Joint.values.byName('${e.key}$side'): JointAt(e.value.$1, e.value.$2),
    };

(double, double) _from((double, double) p, double deg, double len) => (
      p.$1 + len * math.cos(deg * math.pi / 180),
      p.$2 - len * math.sin(deg * math.pi / 180),
    );

/// Seen from the side, with the knee bent to [bend] and the back [lean]ing.
Body _squat(double bend, [double lean = 25]) {
  const ankle = (.5, .9);
  final knee = _from(ankle, 80, .2);
  final hip = _from(knee, 260 - bend, .2);
  return _both({
    'ankle': ankle,
    'knee': knee,
    'hip': hip,
    'shoulder': _from(hip, 90 - lean, .25),
  });
}

/// Lying along the floor, with the hips [drop] below the line and the elbow
/// bent to [bend].
Body _floor(double drop, [double bend = 175]) {
  const shoulder = (.7, .7);
  final elbow = _from(shoulder, 270, .12);
  return _both({
    'shoulder': shoulder,
    'hip': (.45, .75 + drop),
    'ankle': (.2, .8),
    'elbow': elbow,
    'wrist': _from(elbow, 90 + bend, .12),
  });
}

Body _arms(double bend, {bool down = false}) {
  const shoulder = (.5, .4);
  final elbow = _from(shoulder, down ? 270 : 60, .12);
  return _both({
    'shoulder': shoulder,
    'elbow': elbow,
    'wrist': down ? _from(elbow, 270, .12) : _from(elbow, 240 - bend, .12),
  });
}

Body _tree({double lift = .2, double sway = 0}) => {
      Joint.shoulderL: JointAt(.45 + sway, .3),
      Joint.shoulderR: JointAt(.55 + sway, .3),
      Joint.hipL: const JointAt(.46, .55),
      Joint.hipR: const JointAt(.54, .55),
      Joint.ankleL: const JointAt(.48, .95),
      Joint.ankleR: JointAt(.52, .95 - lift),
    };

Body _lunge(double left, double right, [double lean = 5]) {
  const hip = (.5, .55);
  final kneeL = _from(hip, 340, .18), kneeR = _from(hip, 260, .18);
  final shoulder = _from(hip, 90 - lean, .25);
  return {
    for (final (j, p) in [
      (Joint.hipL, hip),
      (Joint.hipR, hip),
      (Joint.shoulderL, shoulder),
      (Joint.shoulderR, shoulder),
      (Joint.kneeL, kneeL),
      (Joint.kneeR, kneeR),
      (Joint.ankleL, _from(kneeL, 160 + left, .18)),
      (Joint.ankleR, _from(kneeR, 80 - right, .18)),
    ])
      j: JointAt(p.$1, p.$2),
  };
}

void main() {
  test('nobody, or joints that were not seen, is no verdict', () {
    for (final s in Stance.values) {
      expect(checkPose(s, null), PoseCue.noBody);
      expect(checkPose(s, {Joint.elbowL: const JointAt(.5, .5)}),
          PoseCue.notAllSeen, reason: '$s');
    }
  });

  test('what the camera sends is read, and a doubtful joint is left out', () {
    expect(bodyFrom(null), isNull);
    expect(bodyFrom('x'), isNull);
    expect(bodyFrom({'hipL': [.5, .5, .1]}), isNull);
    final b = bodyFrom({
      'hipL': [.5, 1, .9],
      'kneeL': [.5, double.nan, .9],
      'ankleL': [.5],
      'nose': [.5, .5, .9],
    });
    expect(b!.keys, [Joint.hipL]);
  });

  test('squat', () {
    expect(checkPose(Stance.squat, _squat(175)), PoseCue.ready);
    expect(checkPose(Stance.squat, _squat(130)), PoseCue.goLower);
    expect(checkPose(Stance.squat, _squat(90)), PoseCue.good);
    expect(checkPose(Stance.squat, _squat(90, 65)), PoseCue.chestUp);
  });

  test('lunge', () {
    expect(checkPose(Stance.lunge, _lunge(175, 170)), PoseCue.ready);
    expect(checkPose(Stance.lunge, _lunge(100, 140)), PoseCue.goLower);
    expect(checkPose(Stance.lunge, _lunge(95, 100)), PoseCue.good);
    expect(checkPose(Stance.lunge, _lunge(95, 100, 40)), PoseCue.backUpright);
  });

  test('plank and push-up', () {
    expect(checkPose(Stance.plank, _floor(0)), PoseCue.good);
    expect(checkPose(Stance.plank, _floor(.12)), PoseCue.hipsUp);
    expect(checkPose(Stance.plank, _floor(-.12)), PoseCue.hipsDown);
    expect(checkPose(Stance.plank, _squat(175)), PoseCue.getDown);
    expect(checkPose(Stance.pushUp, _floor(0)), PoseCue.ready);
    expect(checkPose(Stance.pushUp, _floor(0, 130)), PoseCue.goLower);
    expect(checkPose(Stance.pushUp, _floor(0, 90)), PoseCue.good);
  });

  test('overhead press', () {
    expect(checkPose(Stance.armsUp, _arms(170, down: true)), PoseCue.armsUp);
    expect(checkPose(Stance.armsUp, _arms(130)), PoseCue.armsStraight);
    expect(checkPose(Stance.armsUp, _arms(175)), PoseCue.good);
  });

  test('tree pose', () {
    expect(checkPose(Stance.tree, _tree()), PoseCue.good);
    expect(checkPose(Stance.tree, _tree(lift: .02)), PoseCue.liftFoot);
    expect(checkPose(Stance.tree, _tree(sway: .12)), PoseCue.standTall);
  });

  test('a repetition is down and up again; one odd picture is not', () {
    final c = PoseCoach(Stance.squat);
    var at = 0;
    void hold(Body? b, int ms) {
      for (final end = at + ms; at < end; at += 100) {
        c.add(b, at);
      }
    }

    hold(_squat(175), 600);
    c.add(_squat(90), at += 100);
    hold(_squat(175), 600);
    expect((c.cue, c.reps), (PoseCue.ready, 0));
    for (var i = 1; i <= 3; i++) {
      hold(_squat(90), 600);
      expect(c.cue, PoseCue.good);
      hold(_squat(175), 600);
      expect(c.reps, i);
    }
    // Half way down is not one.
    hold(_squat(130), 600);
    hold(_squat(175), 600);
    expect(c.reps, 3);
    // Nor is walking off from the bottom.
    hold(_squat(90), 600);
    hold(null, 600);
    hold(_squat(175), 600);
    expect(c.reps, 3);
  });

  test('a hold counts only the time in the right position', () {
    final c = PoseCoach(Stance.plank);
    var at = 0;
    void hold(Body? b, int ms) {
      for (final end = at + ms; at < end; at += 100) {
        c.add(b, at);
      }
    }

    hold(_floor(0), 5000);
    final held = c.heldMs;
    expect(held, inInclusiveRange(4300, 5000));
    hold(_floor(.12), 3000);
    at += 10000;
    hold(_floor(.12), 500);
    expect(c.heldMs, held);
  });

  test('a forward bend is read from the knees and the fold', () {
    Body bend(JointAt shoulder, JointAt hip) => {
          Joint.shoulderL: shoulder,
          Joint.hipL: hip,
          Joint.kneeL: const JointAt(.5, .68),
          Joint.ankleL: const JointAt(.5, .85),
        };
    PoseCue at(JointAt s, JointAt h) => checkPose(Stance.forwardBend, bend(s, h));
    expect(at(const JointAt(.5, .25), const JointAt(.5, .5)), PoseCue.goLower);
    expect(at(const JointAt(.7, .65), const JointAt(.5, .5)), PoseCue.good);
    expect(at(const JointAt(.6, .7), const JointAt(.35, .6)),
        PoseCue.kneesStraight);
  });

  test('brisk repetitions count, one odd picture does not', () {
    final c = PoseCoach(Stance.squat);
    var at = 0;
    void show(Body b, int pictures) {
      for (var i = 0; i < pictures; i++, at += 50) {
        c.add(b, at);
      }
    }

    show(_squat(175), 10);
    for (var i = 0; i < 5; i++) {
      show(_squat(130), 2);
      show(_squat(95), 4); // 200 ms at the bottom
      show(_squat(130), 2);
      show(_squat(175), 4);
    }
    expect(c.reps, 5);
    show(_squat(95), 1);
    show(_squat(175), 10);
    expect(c.reps, 5);
  });

  test('a body right at a limit keeps its cue', () {
    expect(checkPose(Stance.squat, _squat(112)), PoseCue.goLower);
    expect(checkPose(Stance.squat, _squat(112), was: PoseCue.good),
        PoseCue.good);
    expect(checkPose(Stance.squat, _squat(118), was: PoseCue.good),
        PoseCue.goLower);
  });

  test('it says what is missing: the feet, or being side-on', () {
    final noFeet = _squat(100)
      ..remove(Joint.ankleL)
      ..remove(Joint.ankleR);
    expect(checkPose(Stance.squat, noFeet), PoseCue.feetHidden);
    expect(checkPose(Stance.squat, {...noFeet}..remove(Joint.hipL)..remove(Joint.hipR)),
        PoseCue.notAllSeen);
    final facing = _squat(100);
    for (final (j, dx) in [
      (Joint.shoulderL, -.1),
      (Joint.shoulderR, .1),
      (Joint.hipL, -.06),
      (Joint.hipR, .06),
    ]) {
      facing[j] = JointAt(facing[j]!.x + dx, facing[j]!.y);
    }
    expect(checkPose(Stance.squat, facing), PoseCue.turnSide);
  });
}
