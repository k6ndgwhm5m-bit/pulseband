// The rules of Buddy Run, and reading a jump, a squat and a reach from joints.
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/pose/buddy_run.dart';
import 'package:openstrap_edge/pose/pose_check.dart';

/// Facing the phone, [down] lower (negative: in the air); a back is .25 long.
Body _stand({double down = 0, double bow = 0, bool up = false}) => {
      Joint.shoulderL: JointAt(.4, .3 + down + bow),
      Joint.shoulderR: JointAt(.6, .3 + down + bow),
      Joint.hipL: JointAt(.45, .55 + down),
      Joint.hipR: JointAt(.55, .55 + down),
      Joint.wristL: JointAt(.35, up ? .05 + down : .55 + down),
      Joint.wristR: JointAt(.65, .55 + down),
    };

void main() {
  group('the moves', () {
    late MoveReader r;
    late int at;
    void show(Body? b, int ms) {
      for (final end = at + ms; at < end; at += 50) {
        r.add(b, at);
      }
    }

    setUp(() {
      r = MoveReader();
      at = 0;
      show(_stand(), 1000);
    });

    test('are read against how they stood', () {
      expect(r.ready, isTrue);
      expect(r.now, isEmpty);
      show(_stand(down: .12), 300);
      expect(r.now, {RunMove.squat});
      show(_stand(), 300);
      expect(r.now, isEmpty);
      show(_stand(down: -.05), 200);
      expect(r.now, {RunMove.jump});
      show(_stand(), 300);
      show(_stand(up: true), 200);
      expect(r.now, {RunMove.reach});
      show(_stand(), 200);
      expect(r.now, isEmpty);
    });

    test('a bow is not a squat', () {
      show(_stand(bow: .12), 400);
      expect(r.now, isEmpty);
    });

    test('nothing is read before they stood still, or once they left', () {
      final fresh = MoveReader()..add(_stand(up: true), 0);
      expect(fresh.ready, isFalse);
      expect(fresh.now, isEmpty);
      show(_stand(down: .12), 200);
      show(null, 700);
      expect(r.now, isEmpty);
      expect(r.ready, isFalse);
    });

    test('a phone that was moved is not a jump for ever', () {
      show(_stand(down: -.1), 3000);
      expect(r.now, isEmpty);
      expect(r.ready, isTrue);
    });
  });

  group('a round', () {
    const dt = .05;

    /// Plays to the end, doing [answer] for the thing that is there.
    BuddyRun play(BuddyRun g, Set<RunMove> Function(BuddyRun g) answer) {
      while (!g.over) {
        g.step(dt, answer(g));
      }
      return g;
    }

    Set<RunMove> right(BuddyRun g) => {
          for (final i in g.items)
            if ((i.at - g.t).abs() < .2) i.move,
        };

    test('the right move at the right time makes every one', () {
      final g = play(BuddyRun(random: math.Random(1)), right);
      final all = g.made.values.reduce((a, b) => a + b);
      expect(g.missed, 0);
      expect(all, greaterThan(20));
      expect(g.bestStreak, all);
      expect(g.score, greaterThan(all * 10)); // the streak pays
    });

    test('doing nothing scores nothing', () {
      final g = play(BuddyRun(random: math.Random(1)), (_) => {});
      expect(g.score, 0);
      expect(g.missed, greaterThan(20));
    });

    test('a move that is held counts once', () {
      final g = play(BuddyRun(random: math.Random(1)), (_) => {RunMove.reach});
      expect(g.made[RunMove.reach], 1);
    });

    test('without jumping nothing has to be jumped', () {
      final moves = <RunMove>{};
      play(BuddyRun(jumps: false, random: math.Random(1)), (g) {
        moves.addAll(g.items.map((i) => i.move));
        return {};
      });
      expect(moves, {RunMove.squat, RunMove.reach});
    });

    test('never three of a kind in a row', () {
      final seen = <RunItem>[];
      play(BuddyRun(length: 180, random: math.Random(3)), (g) {
        seen.addAll(g.items.where((i) => !seen.contains(i)));
        return {};
      });
      for (var i = 2; i < seen.length; i++) {
        expect({seen[i].move, seen[i - 1].move, seen[i - 2].move}.length,
            greaterThan(1));
      }
    });
  });
}
