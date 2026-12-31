// The joints of one picture to the next: trembling is taken out, a stray
// picture is not believed, and a joint that is gone is not made up.
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/pose/pose_check.dart';
import 'package:openstrap_edge/pose/steady_body.dart';

Body _hip(double x, double y) => {Joint.hipL: JointAt(x, y)};

void main() {
  test('trembling shrinks', () {
    final s = SteadyBody();
    var least = 1.0, most = 0.0;
    for (var i = 0; i < 60; i++) {
      final y = s.add(_hip(.5, .5 + (i.isEven ? .01 : -.01)), i * 50)!;
      if (i < 20) continue;
      final at = y[Joint.hipL]!.y;
      least = at < least ? at : least;
      most = at > most ? at : most;
    }
    expect(most - least, lessThan(.012));
    expect((most + least) / 2, closeTo(.5, .003));
  });

  test('a quick movement is followed', () {
    final s = SteadyBody();
    for (var i = 0; i < 20; i++) {
      s.add(_hip(.5, .5), i * 50);
    }
    // .3 of the picture in 300 ms, like dropping into a squat.
    late Body b;
    for (var i = 1; i <= 8; i++) {
      b = s.add(_hip(.5, .5 + .05 * (i > 6 ? 6 : i)), 950 + i * 50)!;
    }
    expect(b[Joint.hipL]!.y, closeTo(.8, .03));
  });

  test('one stray picture is ignored, a second one is believed', () {
    final s = SteadyBody();
    s.add(_hip(.5, .5), 0);
    expect(s.add(_hip(.9, .1), 50)![Joint.hipL]!.x, .5);
    expect(s.add(_hip(.5, .5), 100)![Joint.hipL]!.x, closeTo(.5, .001));
    s.add(_hip(.9, .1), 150);
    expect(s.add(_hip(.9, .1), 200)![Joint.hipL]!.x, .9);
  });

  test('a joint that drops out is held for a moment, then gone', () {
    final s = SteadyBody();
    s.add(_hip(.5, .5), 0);
    expect(s.add(null, 200), isNotNull);
    expect(s.add(null, 300), isNull);
    s.add(_hip(.5, .5), 400);
    s.reset();
    expect(s.add(null, 420), isNull);
  });
}
