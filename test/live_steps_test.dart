// Today's steps while the wearer is still walking: the walk in progress is put
// through the same ladder as the stored spans, so it moves with each step, is
// never counted twice, and never replaces a count it does not belong to.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/data/db.dart';
import 'package:openstrap_edge/data/live_coverage_policy.dart'
    show CoverageSpan;
import 'package:openstrap_edge/models/metric.dart' show Metric;
import 'package:openstrap_edge/state/app_state.dart';
import 'package:openstrap_edge/sync/paired_device.dart' show PairedDevice;
import 'package:openstrap_edge/ui2/ui2.dart';
import 'package:provider/provider.dart';

import 'support/app_state_workout_harness.dart';

const _db = 'live_steps_test';

AppState _app({String generation = 'gen4'}) {
  final app = AppState.forTesting();
  addTearDown(app.dispose);
  app.paired = PairedDevice('r1', 's1', generation: generation);
  return app;
}

int _todayTs() => nowMs() ~/ 1000;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the count', () {
    late PlatformSpies spies;
    setUp(() async {
      await workoutDbSetUp(_db);
      spies = PlatformSpies();
    });
    tearDown(() async {
      spies.dispose();
      await workoutDbTearDown(_db);
    });

    test('moves inside the first minute, and storing it changes nothing',
        () async {
      final app = _app();
      await app.refreshStepsSoFar();
      expect(app.stepsSoFarToday, isNull, reason: 'nothing walked yet');

      final start = nowMs() - 150 * 1000;
      if (DateTime.fromMillisecondsSinceEpoch(start).day !=
          DateTime.now().day) {
        return; // The walk would belong to yesterday.
      }
      var cursor = start;
      var frame = 0;
      void walk(int seconds) {
        for (var i = 0; i < seconds * 10; i++) {
          app.debugFeedLiveAccel(walkFrame(frame++, 10), atMs: cursor);
          cursor += 100;
        }
      }

      walk(30);
      final half = app.stepsSoFarToday!;
      expect(half.total, greaterThan(20));
      expect(half.phone, 0);
      walk(20);
      expect(app.stepsSoFarToday!.total, greaterThan(half.total));
      walk(100);
      final walked = app.stepsSoFarToday!.total;
      expect(app.countingStepsLiveAt(cursor), isTrue);
      expect(app.countingStepsLiveAt(cursor + 10000), isFalse);

      await app.debugFinalizeLivePedometer();
      final stored = app.stepsSoFarToday!.total;
      expect(stored, closeTo(walked, 12), reason: 'not twice, not gone');
      await app.refreshStepsSoFar();
      expect(app.stepsSoFarToday!.total, stored);
      final day = DateTime.now();
      final rows = await LocalDb.coverageSpansForDay(
          '${day.year}-${'${day.month}'.padLeft(2, '0')}-'
          '${'${day.day}'.padLeft(2, '0')}');
      expect(rows.fold<int>(0, (a, s) => a + s.steps), stored,
          reason: 'what the screen said is what was stored');
    });

    test('keeps counting evenly from one minute into the next', () async {
      final app = _app();
      final start = nowMs() - 200 * 1000;
      var cursor = start;
      var frame = 0;
      final perSecond = <int>[];
      for (var s = 0; s < 190; s++) {
        for (var i = 0; i < 10; i++) {
          app.debugFeedLiveAccel(walkFrame(frame++, 10), atMs: cursor);
          cursor += 100;
        }
        perSecond.add(app.liveStrapRawSteps);
      }
      // Two steps a second, once the walk is recognised, across both minute
      // ends: never back, never standing still, never a jump.
      for (var s = 15; s < perSecond.length; s++) {
        expect(perSecond[s] - perSecond[s - 1], inInclusiveRange(1, 4),
            reason: 'second $s: ${perSecond[s - 1]} to ${perSecond[s]}');
      }
      expect(perSecond.last, closeTo(380, 12));
    });

    test('a short walk across a minute end is counted, once', () async {
      final app = _app();
      var cursor = nowMs() - 200 * 1000;
      var frame = 0;
      void feed(int seconds, {required bool walking}) {
        for (var i = 0; i < seconds * 10; i++) {
          app.debugFeedLiveAccel(
              walking ? walkFrame(frame++, 10) : List.filled(10, 1.0),
              atMs: cursor);
          cursor += 100;
        }
      }

      feed(54, walking: false);
      feed(12, walking: true);
      feed(54, walking: false);
      final counted = app.liveStrapRawSteps;
      expect(counted, closeTo(24, 8));
      feed(65, walking: false);
      expect(app.liveStrapRawSteps, counted, reason: 'standing adds nothing');
    });

    test('a band that counts on its own chip has no live total here', () async {
      final app = _app(generation: 'gen5');
      final at = _todayTs();
      app.debugSetTodaySpans([
        CoverageSpan(startTs: at - 1, endTs: at, steps: 900, fromBand: true),
      ]);
      expect(app.stepsSoFarToday, isNull);
    });
  });

  group('which number is printed', () {
    const live = (total: 1200, strap: true, phone: false, counting: true);
    Metric stored(num? v, [List<String> from = const []]) =>
        Metric(value: v?.toDouble(), inputsUsed: from);

    test('the larger of stored and live, and nothing for nothing', () {
      expect(stepsShown(stored(1000), live), 1200);
      expect(stepsShown(stored(1300), live), 1300);
      expect(stepsShown(stored(null), live), 1200);
      expect(stepsShown(stored(null), null), isNull);
    });

    test("another device's own counter is left alone", () {
      final chip = stored(1000, ['band_step_counter']);
      expect(stepsShown(chip, live), 1000);
      expect(stepsAreLive(chip, live), isFalse);
      expect(stepsAreLive(stored(1000), live), isTrue);
    });
  });

  testWidgets('a builder follows the count, and works with no app behind it',
      (t) async {
    Widget view() => LiveSteps(
        builder: (_, s) =>
            Text(s == null ? 'none' : '${s.total}',
                textDirection: TextDirection.ltr));
    await t.pumpWidget(view());
    expect(find.text('none'), findsOneWidget);

    final app = _app();
    final at = _todayTs();
    CoverageSpan span(int steps) =>
        CoverageSpan(startTs: at - 1, endTs: at, steps: steps, fromBand: true);
    await t.pumpWidget(ChangeNotifierProvider<AppState>.value(
        value: app, child: view()));
    app.debugSetTodaySpans([span(40)]);
    await t.pump();
    expect(find.text('40'), findsOneWidget);
    app.debugSetTodaySpans([span(64)]);
    await t.pump();
    expect(find.text('64'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
}
