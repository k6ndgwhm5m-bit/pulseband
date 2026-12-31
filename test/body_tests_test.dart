// The body test pages, and one whole test in front of a pretend camera.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:openstrap_edge/pose/body_test.dart';
import 'package:openstrap_edge/pose/body_test_log.dart';
import 'package:openstrap_edge/pose/pose_check.dart';
import 'package:openstrap_edge/state/prefs.dart';
import 'package:openstrap_edge/theme/theme_controller.dart';
import 'package:openstrap_edge/ui2/screens/body_tests.dart';
import 'package:openstrap_edge/ui2/screens/buddy_poses.dart';
import 'package:openstrap_edge/ui2/screens/pose_camera.dart';
import 'package:openstrap_edge/ui2/ui2.dart';
import 'package:openstrap_edge/voice/buddy_voice.dart';

const _codec = StandardMethodCodec();

Future<void> _pump(WidgetTester t, Widget home) async {
  t.view.physicalSize = const Size(390 * 3, 844 * 3);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  // Above the navigator, as in the app: pages opened from here read it too.
  final theme = ThemeController.seed(AppThemeChoice.light, Brightness.light);
  addTearDown(theme.dispose);
  await t.pumpWidget(ChangeNotifierProvider<ThemeController>.value(
      value: theme,
      child: MaterialApp(theme: buildTheme(Brightness.light), home: home)));
  await t.pump();
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs.reload();
  });

  testWidgets('every test is listed, with its last result', (t) async {
    BodyTestLog.add(BodyTest.balanceLeft, 42, DateTime(2026, 12, 30));
    BodyTestLog.add(BodyTest.forwardBend, 95, DateTime(2026, 12, 30));
    await _pump(t, const BodyTestsScreen());
    for (final test in BodyTest.values) {
      await t.scrollUntilVisible(find.text(bodyTestName(test, null)), 80,
          scrollable: find.byType(Scrollable).first);
    }
    expect(find.text('95°'), findsOneWidget);
    await t.scrollUntilVisible(find.text('42 seconds'), -80,
        scrollable: find.byType(Scrollable).first);
    expect(t.takeException(), isNull);
  });

  testWidgets('a test shows how it goes and earlier results; nothing '
      'to start without the camera', (t) async {
    BodyTestLog.add(BodyTest.chairStand, 14, DateTime(2026, 12, 1));
    BodyTestLog.add(BodyTest.chairStand, 12, DateTime(2026, 12, 30));
    await _pump(t, const BodyTestPage(test: BodyTest.chairStand));
    expect(find.text(bodyTestHow(BodyTest.chairStand, null)), findsOneWidget);
    expect(find.text('Last'), findsOneWidget);
    expect(find.text('Best'), findsOneWidget);
    expect(find.text('14 reps'), findsWidgets);
    expect(find.text('Start test'), findsNothing);
    expect(t.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('without a result there is nothing to compare', (t) async {
    await _pump(t, const BodyTestPage(test: BodyTest.plank));
    expect(find.text('Last'), findsNothing);
    expect(find.text('Start test'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('the poses lead to the tests', (t) async {
    await _pump(t, const BuddyPosesScreen());
    await t.ensureVisible(find.text('Body tests'));
    await t.tap(find.text('Body tests'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(BodyTestsScreen), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('a plank from start to a saved result', (t) async {
    BodyTestLog.add(BodyTest.plank, 30, DateTime(2026, 12, 1));
    final m = t.binding.defaultBinaryMessenger;
    final said = <Object?>[];
    var id = -1;
    m.setMockMethodCallHandler(SystemChannels.platform_views, (call) async {
      if (call.method == 'create') {
        id = (call.arguments as Map)['id'] as int;
        m.setMockMethodCallHandler(
            MethodChannel('${kPoseCameraView}_$id'), (_) async => null);
      }
      return null;
    });
    m.setMockMethodCallHandler(BuddyVoice.channel, (c) async {
      if (c.method == 'speak') said.add((c.arguments as Map)['text']);
      return null;
    });
    addTearDown(() {
      m.setMockMethodCallHandler(SystemChannels.platform_views, null);
      m.setMockMethodCallHandler(BuddyVoice.channel, null);
    });
    await _pump(t, const BodyTestCameraScreen(test: BodyTest.plank));
    await t.pump();
    expect(find.text('Finish'), findsNothing);

    // The page reads a real clock, so real time has to pass.
    Future<void> lie(int ms) async {
      final w = Stopwatch()..start();
      while (w.elapsedMilliseconds < ms) {
        await m.handlePlatformMessage(
            '${kPoseCameraView}_$id',
            _codec.encodeMethodCall(const MethodCall('body', {
              'shape': .5625,
              'shoulderL': [.45, .7, .9],
              'hipL': [.28, .75, .9],
              'ankleL': [.1, .8, .9],
            })),
            (_) {});
        await t.pump();
        await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 90)));
      }
    }

    await lie(1700);
    expect(find.text('Get ready'), findsOneWidget);
    await lie(5200);
    expect(find.text('That’s it'), findsOneWidget);
    await t.tap(find.text('Finish'));
    await t.pump();
    final result = BodyTestLog.of(BodyTest.plank).last.value;
    expect(result, inInclusiveRange(1, 4));
    expect(BodyTestLog.of(BodyTest.plank), hasLength(2));
    expect(find.text('$result'), findsOneWidget);
    // Compared with the one before, not with itself.
    expect(find.textContaining('Last: 30 seconds'), findsOneWidget);
    expect('${said.first}', startsWith('Get ready'));
    expect('${said.last}', startsWith('$result seconds'));

    await t.tap(find.text('Try again'));
    await t.pump();
    expect(find.text('Done'), findsNothing);
    expect(t.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  test('the lines land where the picture shows the joint', () {
    const size = Size(390, 844);
    const shape = 9 / 16;
    final middle = BodyOutlinePainter.place(
        const JointAt(shape / 2, .5), shape, size,
        mirrored: false);
    expect(middle.dx, closeTo(195, .01));
    expect(middle.dy, closeTo(422, .01));
    // Mirrored, the left of the picture is on the right of the screen.
    final left = BodyOutlinePainter.place(
        const JointAt(.1, .25), shape, size,
        mirrored: true);
    final plain = BodyOutlinePainter.place(
        const JointAt(.1, .25), shape, size,
        mirrored: false);
    expect(left.dx, closeTo(390 - plain.dx, .01));
    expect(left.dy, closeTo(211, .01));
  });
}
