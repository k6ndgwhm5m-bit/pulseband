// A WHOOP 4.0 has no step counter, so its steps are counted from the motion
// stream. All-day counting keeps that stream on in the background, stores the
// count while the connection is still running, and tries again after a weak
// link paused it.
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/data/db.dart';
import 'package:openstrap_edge/state/app_state.dart';
import 'package:openstrap_protocol/openstrap_protocol.dart' show BandProfile;
import 'package:shared_preferences/shared_preferences.dart';

import 'support/app_state_live_harness.dart' show LiveRig;
import 'support/app_state_workout_harness.dart';

const _db = 'all_day_band_steps_test';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late PlatformSpies spies;
  setUp(() async {
    await workoutDbSetUp(_db);
    spies = PlatformSpies();
  });
  tearDown(() async {
    spies.dispose();
    await workoutDbTearDown(_db);
  });

  test('a WHOOP 4.0 keeps counting in the background only while switched on',
      () async {
    final rig = LiveRig(band: BandProfile.gen4);
    addTearDown(rig.dispose);
    await rig.app.pauseForBackground();
    expect(rig.app.debugLiveOwners.passiveStrapSteps, isFalse);
    expect(await rig.app.setBandStepsAllDay(true), isTrue);
    expect(rig.app.debugLiveOwners.passiveStrapSteps, isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('band_steps_all_day'), isTrue);
    await rig.app.setBandStepsAllDay(false);
    expect(rig.app.debugLiveOwners.passiveStrapSteps, isFalse);
  });

  test('a WHOOP 5.0 counts on its own chip and is never asked to stream',
      () async {
    final rig = LiveRig();
    addTearDown(rig.dispose);
    await rig.app.setBandStepsAllDay(true);
    expect(rig.app.debugLiveOwners.passiveStrapSteps, isFalse);
  });

  test('a paused motion stream is tried again soon, then less often', () async {
    final rig = LiveRig(band: BandProfile.gen4);
    addTearDown(rig.dispose);
    rig.app.bandStepsAllDay = true;
    rig.engine.state.standardHrFallback = true;
    const minute = 60 * 1000;
    rig.app.debugRetryPausedStepStream(1000 * minute);
    rig.app.debugRetryPausedStepStream(1004 * minute);
    await pumpEventQueue();
    expect(rig.engine.state.standardHrFallback, isTrue);
    rig.app.debugRetryPausedStepStream(1005 * minute);
    await pumpEventQueue();
    await rig.settle();
    expect(rig.engine.state.standardHrFallback, isFalse);

    // Still too weak: the next wait is twice as long.
    rig.engine.state.standardHrFallback = true;
    rig.app.debugRetryPausedStepStream(1006 * minute);
    rig.app.debugRetryPausedStepStream(1015 * minute);
    await pumpEventQueue();
    expect(rig.engine.state.standardHrFallback, isTrue);
    rig.app.debugRetryPausedStepStream(1016 * minute);
    await pumpEventQueue();
    await rig.settle();
    expect(rig.engine.state.standardHrFallback, isFalse);
  });

  test('steps are stored while the session runs, and never twice', () async {
    final app = AppState.forTesting();
    addTearDown(app.dispose);
    var cursor = nowMs() - 12 * 60 * 1000;
    var frame = 0;
    void walk(int minutes) {
      for (var i = 0; i < minutes * 600; i++) {
        app.debugFeedLiveAccel(walkFrame(frame++, 10), recTs: 1, atMs: cursor);
        cursor += 100;
      }
    }

    Future<List<Map<String, Object?>>> rows() async =>
        (await LocalDb.instance).query('live_coverage', orderBy: 'start_ts');
    int steps(List<Map<String, Object?>> r) =>
        r.fold(0, (a, x) => a + (x['steps'] as num).toInt());

    walk(5);
    await Future.wait([app.bankLiveSteps(), app.bankLiveSteps()]);
    final mid = await rows();
    expect(steps(mid), greaterThan(300), reason: 'stored before the end');

    walk(5);
    await app.debugFinalizeLivePedometer();
    final end = await rows();
    // The same ten minutes, stored only at the end.
    expect(steps(end), closeTo(2 * steps(mid), 0.25 * steps(mid)));
    for (var i = 1; i < end.length; i++) {
      expect(end[i]['start_ts'] as int,
          greaterThanOrEqualTo(end[i - 1]['end_ts'] as int));
    }
    await app.bankLiveSteps();
    expect(await rows(), hasLength(end.length));
  });
}
