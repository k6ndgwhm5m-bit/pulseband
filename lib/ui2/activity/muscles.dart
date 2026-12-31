// The body you can tap: where each muscle is drawn, and exercises that train
// it. A chart to find a muscle on, not an anatomy plate.
//
// One half is drawn and mirrored. x is the distance from the middle of the
// body, y runs from the top of the head (0) to the floor ([bodyTall]).

import 'dart:ui';

import '../../l10n/app_localizations.dart';

const double bodyTall = 416;

/// Half of the widest part, hands included.
const double bodyHalf = 84;

/// Exercises are keys of the catalogue. Only ones that load the muscle as a
/// main mover or a strong helper.
enum Muscle {
  chest(['bench_press', 'push_up', 'incline_db_press', 'cable_fly']),
  shoulders([
    'overhead_press',
    'wger:c8b182c3-9dfd-40ca-87b2-ef25f19aa181',
    'pike_push_up',
    'wger:81942f3d-d92c-431c-b9d0-0da12918d1e4',
  ]),
  biceps([
    'barbell_curl',
    'wger:eb9476ac-2c00-4f49-a40f-f81682161a75',
    'chin_up',
    'inverted_row',
  ]),
  triceps([
    'triceps_pushdown',
    'overhead_extension',
    'dip',
    'diamond_push_up',
  ]),
  forearms([
    'wger:cfb6a754-57be-431b-b8d0-d9963120bd5a',
    'wger:67c26c9b-32f3-4b8b-b13a-4d8be4803975',
    'wger:2cc92db8-b245-44b8-b1d6-bf91c78c2ab9',
    'wger:2cd5e3c6-a8c0-456a-ab47-5e7b3a435407',
  ]),
  abs([
    'plank',
    'crunch',
    'hanging_leg_raise',
    'reverse_crunch',
  ]),
  obliques([
    'russian_twist',
    'bicycle_crunch',
    'wger:c867836d-2929-4977-b23c-014bc21ec08d',
    'wger:e56f2970-e4c9-45eb-8e8c-52abb590e7a6',
  ]),
  traps([
    'wger:d7a418d4-d0cb-4f85-8a7c-1e9d97152cbd',
    'barbell_row',
    'wger:72a945ec-3a7f-424b-9a05-1616ef7dce91',
    'inverted_row',
  ]),
  lats([
    'pull_up',
    'lat_pulldown',
    'barbell_row',
    'chin_up',
  ]),
  lowerBack([
    'superman',
    'deadlift',
    'romanian_deadlift',
  ]),
  glutes([
    'hip_thrust',
    'glute_bridge',
    'bulgarian_split_squat',
    'romanian_deadlift',
  ]),
  quads([
    'back_squat',
    'bodyweight_squat',
    'leg_press',
    'wger:62170477-90ec-463c-907e-9e523abc0a15',
  ]),
  hamstrings([
    'romanian_deadlift',
    'nordic_curl',
    'wger:3bc8b411-a28d-4e1c-a6d1-769e18fe9881',
    'wger:440a5184-de58-4a86-a7ba-76ddeafaa855',
  ]),
  calves([
    'calf_raise',
    'wger:456f0781-30c6-4f58-a5b4-3da8f4878065',
    'wger:8aae635b-cb15-4129-bc09-6951fa376274',
  ]);

  final List<String> exercises;
  const Muscle(this.exercises);

  String label(AppLocalizations? l) => switch (this) {
        chest => l?.muscleChest ?? 'Chest',
        shoulders => l?.muscleShoulders ?? 'Shoulders',
        biceps => l?.muscleBiceps ?? 'Biceps',
        triceps => l?.muscleTriceps ?? 'Triceps',
        forearms => l?.muscleForearms ?? 'Forearms',
        abs => l?.muscleAbs ?? 'Abs',
        obliques => l?.muscleObliques ?? 'Side abs',
        traps => l?.muscleTraps ?? 'Upper back',
        lats => l?.muscleLats ?? 'Lats',
        lowerBack => l?.muscleLowerBack ?? 'Lower back',
        glutes => l?.muscleGlutes ?? 'Glutes',
        quads => l?.muscleQuads ?? 'Front thighs',
        hamstrings => l?.muscleHamstrings ?? 'Back thighs',
        calves => l?.muscleCalves ?? 'Calves',
      };

  /// Its anatomical name, the same in every language.
  String get latin => switch (this) {
        chest => 'Pectoralis major',
        shoulders => 'Deltoideus',
        biceps => 'Biceps brachii',
        triceps => 'Triceps brachii',
        forearms => 'Flexores et extensores antebrachii',
        abs => 'Rectus abdominis',
        obliques => 'Obliquus externus abdominis',
        traps => 'Trapezius',
        lats => 'Latissimus dorsi',
        lowerBack => 'Erector spinae',
        glutes => 'Gluteus maximus',
        quads => 'Quadriceps femoris',
        hamstrings => 'Biceps femoris, semitendinosus',
        calves => 'Gastrocnemius, soleus',
      };

  /// What it does, in a few words.
  String does(AppLocalizations? l) => switch (this) {
        chest => l?.muscleChestDoes ?? 'Pushes things away from you',
        shoulders => l?.muscleShouldersDoes ?? 'Lifts your arms',
        biceps => l?.muscleBicepsDoes ?? 'Bends your elbow',
        triceps => l?.muscleTricepsDoes ?? 'Straightens your elbow',
        forearms => l?.muscleForearmsDoes ?? 'Moves your wrist and grips',
        abs => l?.muscleAbsDoes ?? 'Curls and steadies your trunk',
        obliques => l?.muscleObliquesDoes ?? 'Turns and bends your trunk',
        traps => l?.muscleTrapsDoes ?? 'Lifts and draws back your shoulders',
        lats => l?.muscleLatsDoes ?? 'Pulls your arms down and back',
        lowerBack => l?.muscleLowerBackDoes ?? 'Keeps your back straight',
        glutes => l?.muscleGlutesDoes ?? 'Drives your hips forward',
        quads => l?.muscleQuadsDoes ?? 'Straightens your knee',
        hamstrings => l?.muscleHamstringsDoes ?? 'Bends your knee',
        calves => l?.muscleCalvesDoes ?? 'Pushes you up onto your toes',
      };
}

typedef _Shape = List<(double, double)>;

const _Shape _torso = [
  (-1, 40), (10, 42), (11, 57), (26, 65), (46, 71), (48, 84), //
  (43, 100), (43, 120), (36, 142), (33, 160), (36, 180), (40, 200), //
  (38, 216), (-1, 214),
];
const _Shape _leg = [
  (2, 206), (38, 194), (43, 222), (39, 258), (31, 290), (34, 316), //
  (32, 340), (24, 370), (21, 390), (27, 404), (25, 411), (9, 411), //
  (9, 390), (11, 366), (9, 330), (12, 298), (9, 262), (3, 226),
];
const _Shape _arm = [
  (40, 70), (54, 73), (63, 88), (65, 116), (66, 144), (74, 170), //
  (74, 202), (79, 218), (76, 234), (68, 236), (64, 220), (64, 202), //
  (57, 172), (53, 146), (49, 118), (42, 96),
];

const _Shape _deltoid = [
  (42, 73), (54, 76), (61, 90), (60, 107), (52, 100), (44, 88), //
];
const _Shape _foreArm = [
  (55, 151), (64, 150), (71, 172), (71, 196), (66, 197), (59, 174), //
];

const Map<Muscle, _Shape> _front = {
  Muscle.traps: [(11, 56), (26, 67), (38, 72), (14, 73)],
  Muscle.shoulders: _deltoid,
  Muscle.chest: [
    (2, 82), (18, 77), (36, 78), (43, 92), (36, 108), (18, 113), (2, 107), //
  ],
  Muscle.biceps: [(50, 107), (59, 111), (61, 128), (57, 142), (52, 130)],
  Muscle.forearms: _foreArm,
  Muscle.abs: [
    (1.5, 116), (14, 117), (15, 148), (13, 180), (5, 200), (1.5, 200), //
  ],
  Muscle.obliques: [
    (18, 118), (38, 111), (39, 124), (31, 148), (31, 176), (18, 190), //
    (18, 150),
  ],
  Muscle.quads: [
    (10, 222), (32, 206), (40, 230), (35, 264), (28, 284), (16, 284), //
    (11, 256),
  ],
  Muscle.calves: [(26, 306), (32, 318), (30, 340), (23, 362), (22, 332)],
};

const Map<Muscle, _Shape> _back = {
  Muscle.traps: [
    (1.5, 48), (9, 52), (12, 62), (38, 73), (22, 86), (10, 112), (1.5, 126), //
  ],
  Muscle.shoulders: _deltoid,
  Muscle.lats: [
    (14, 112), (26, 90), (41, 92), (41, 118), (32, 142), (20, 156), (14, 136), //
  ],
  Muscle.triceps: [(50, 106), (61, 111), (63, 130), (58, 143), (53, 132)],
  Muscle.forearms: _foreArm,
  Muscle.lowerBack: [
    (1.5, 134), (9, 124), (14, 150), (27, 164), (24, 180), (1.5, 186), //
  ],
  Muscle.glutes: [
    (2, 192), (18, 186), (35, 190), (40, 208), (30, 226), (10, 226), (2, 214), //
  ],
  Muscle.hamstrings: [
    (8, 234), (24, 232), (39, 224), (37, 256), (29, 284), (15, 284), (11, 256), //
  ],
  Muscle.calves: [
    (12, 304), (22, 299), (32, 308), (33, 330), (24, 356), (15, 352), (10, 328), //
  ],
};

/// How much narrower or wider a woman's body is drawn, by height.
const List<(double, double)> _womanWide = [
  (40, .8), (62, .86), (90, .86), (120, .84), (155, .84), (185, 1.02), //
  (205, 1.06), (235, 1.02), (290, .94), (340, .9), (416, .88),
];

double _wide(double y) {
  var (y0, w0) = _womanWide.first;
  if (y <= y0) return w0;
  for (final (y1, w1) in _womanWide.skip(1)) {
    if (y <= y1) return w0 + (w1 - w0) * (y - y0) / (y1 - y0);
    (y0, w0) = (y1, w1);
  }
  return w0;
}

/// The middle of the arm at height [y].
double _armAt(double y) => y < 146 ? 52 + (y - 70) * .1 : 59.6 + (y - 146) * .155;

/// The body from one side, on the grid above. Built once and scaled to fit.
class BodyChart {
  final bool woman, back;
  late final Path skin;
  late final Path hair;
  final Map<Muscle, Path> muscles = {};

  BodyChart._(this.woman, this.back) {
    final head = Path()
      ..addOval(Rect.fromCenter(
          center: const Offset(0, 25),
          width: woman ? 32 : 35,
          height: woman ? 43 : 45));
    var body = head;
    for (final (shape, arm) in [(_torso, false), (_leg, false), (_arm, true)]) {
      body = Path.combine(PathOperation.union, body, _both(shape, arm: arm));
    }
    skin = body;
    // Seen from behind it covers the head.
    final low = back ? (woman ? 46.0 : 34.0) : (woman ? 15.0 : 11.0);
    hair = Path.combine(
        PathOperation.intersect,
        Path()
          ..addOval(Rect.fromCenter(
              center: const Offset(0, 23),
              width: woman ? 40 : 37,
              height: 46)),
        Path()..addRect(Rect.fromLTRB(-30, -10, 30, low)));
    if (woman) {
      hair.addOval(Rect.fromCenter(
          center: Offset(0, back ? 10 : 0), width: 17, height: 15));
    }
    (back ? _back : _front).forEach((m, shape) => muscles[m] = _both(shape,
        arm: const {
          Muscle.shoulders,
          Muscle.biceps,
          Muscle.triceps,
          Muscle.forearms,
        }.contains(m)));
  }

  static final _made = <(bool, bool), BodyChart>{};
  factory BodyChart({required bool woman, required bool back}) =>
      _made[(woman, back)] ??= BodyChart._(woman, back);

  Offset _place((double, double) at, bool arm) {
    final (x, y) = at;
    if (!woman) return Offset(x, y);
    if (!arm) return Offset(x * _wide(y), y);
    final mid = _armAt(y);
    return Offset(mid * .87 + (x - mid) * .8, y);
  }

  Path _both(_Shape shape, {required bool arm}) {
    final p = [for (final at in shape) _place(at, arm)];
    return _round(p)
      ..addPath(_round([for (final o in p) Offset(-o.dx, o.dy)]), Offset.zero);
  }

  /// A soft closed line through every point.
  static Path _round(List<Offset> p) {
    final n = p.length;
    final path = Path()..moveTo(p[0].dx, p[0].dy);
    for (var i = 0; i < n; i++) {
      final (a, b, c, d) =
          (p[(i + n - 1) % n], p[i], p[(i + 1) % n], p[(i + 2) % n]);
      final (one, two) = (b + (c - a) / 7, c - (d - b) / 7);
      path.cubicTo(one.dx, one.dy, two.dx, two.dy, c.dx, c.dy);
    }
    return path..close();
  }

  /// The muscle at [at], or the nearest one within [slack]: some are smaller
  /// than a fingertip.
  Muscle? at(Offset at, {double slack = 10}) {
    for (var r = 0.0; r <= slack; r += 2) {
      for (final m in muscles.keys) {
        for (var i = 0; i < (r == 0 ? 1 : 12); i++) {
          if (muscles[m]!.contains(at + Offset.fromDirection(i * .5236, r))) {
            return m;
          }
        }
      }
    }
    return null;
  }
}
