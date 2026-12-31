// The buddy's positions: every one can be chosen, and the camera screen says
// what the joints it was sent mean, aloud once and not over and over.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:openstrap_edge/pose/pose_check.dart';
import 'package:openstrap_edge/state/prefs.dart';
import 'package:openstrap_edge/ui2/screens/buddy_poses.dart';
import 'package:openstrap_edge/ui2/screens/buddy_stance.dart';
import 'package:openstrap_edge/ui2/screens/pose_camera.dart';
import 'package:openstrap_edge/ui2/ui2.dart';
import 'package:openstrap_edge/voice/buddy_voice.dart';

const _codec = StandardMethodCodec();

Future<void> _native(WidgetTester t, String channel, String method,
    [Object? args]) async {
  await t.binding.defaultBinaryMessenger.handlePlatformMessage(
      channel, _codec.encodeMethodCall(MethodCall(method, args)), (_) {});
  await t.pump();
}

Future<void> _pump(WidgetTester t, Widget home) async {
  t.view.physicalSize = const Size(390 * 3, 844 * 3);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  await t.pumpWidget(
      MaterialApp(theme: buildTheme(Brightness.light), home: home));
  await t.pump();
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs.reload();
  });

  testWidgets('each position is shown with how to do it; no camera on Android',
      (t) async {
    await _pump(t, const BuddyPosesScreen());
    for (final s in Stance.values) {
      final chip = find.text(stanceName(s, null));
      await t.ensureVisible(chip);
      await t.tap(chip);
      await t.pump();
      expect(find.text(stanceHow(s, null)), findsOneWidget);
      expect(t.widget<BuddyStance>(find.byType(BuddyStance)).stance, s);
    }
    expect(find.text('Check my position'), findsNothing);
    expect(t.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  group('camera', () {
    late List<MethodCall> camera, voice;
    late int id;

    Future<void> open(WidgetTester t, Stance s) async {
      camera = [];
      voice = [];
      id = -1;
      final m = t.binding.defaultBinaryMessenger;
      m.setMockMethodCallHandler(SystemChannels.platform_views, (call) async {
        if (call.method == 'create') {
          id = (call.arguments as Map)['id'] as int;
          m.setMockMethodCallHandler(
              MethodChannel('${kPoseCameraView}_$id'), (c) async {
            camera.add(c);
            return null;
          });
          // Android answers with the texture it draws into.
          return 1;
        }
        return null;
      });
      m.setMockMethodCallHandler(BuddyVoice.channel, (c) async {
        voice.add(c);
        return null;
      });
      addTearDown(() {
        m.setMockMethodCallHandler(SystemChannels.platform_views, null);
        m.setMockMethodCallHandler(BuddyVoice.channel, null);
      });
      await _pump(t, PoseCameraScreen(stance: s));
      await t.pump();
    }

    String channel() => '${kPoseCameraView}_$id';

    /// The same body for longer than a cue takes to settle. The screen reads a
    /// real clock, so real time has to pass.
    Future<void> body(WidgetTester t, Object? b) async {
      for (var i = 0; i < 5; i++) {
        await _native(t, channel(), 'body', b);
        await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 110)));
      }
      await _native(t, channel(), 'body', b);
    }

    final level = {
      'shoulderL': [.7, .7, .9],
      'hipL': [.45, .75, .9],
      'ankleL': [.2, .8, .9],
    };
    final sagging = {...level, 'hipL': [.45, .87, .9]};
    List<Object?> said() => [
          for (final c in voice)
            if (c.method == 'speak') (c.arguments as Map)['text'],
        ];

    testWidgets('a sagging plank is corrected, on screen and once aloud',
        (t) async {
      await open(t, Stance.plank);
      expect(camera.single.method, 'start');
      expect(find.text('I can’t see you yet'), findsOneWidget);
      expect(find.text('Stand the phone up and turn side-on to it'),
          findsOneWidget);
      await body(t, sagging);
      expect(find.text('Lift your hips'), findsOneWidget);
      expect(said(), ['Lift your hips.']);
      await _native(t, BuddyVoice.channel.name, 'spoken',
          {'turn': (voice.last.arguments as Map)['turn']});
      await body(t, sagging);
      expect(said(), hasLength(1));
      await body(t, level);
      expect(find.text('That’s it'), findsOneWidget);
      expect(find.text('seconds'), findsNothing); // not one whole second yet
      expect(t.takeException(), isNull);
    }, variant: const TargetPlatformVariant(
        {TargetPlatform.iOS, TargetPlatform.android}));

    testWidgets('switched off, it says nothing, and stays off', (t) async {
      await open(t, Stance.plank);
      await t.tap(find.byWidgetPredicate((w) =>
          w is Pressable && w.semanticLabel == 'Stop saying it aloud'));
      await t.pump();
      await body(t, sagging);
      expect(find.text('Lift your hips'), findsOneWidget);
      expect(said(), isEmpty);
      expect(Prefs.getBool(Prefs.poseVoice, true), isFalse);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    testWidgets('no permission says how to give it', (t) async {
      await open(t, Stance.squat);
      await _native(t, channel(), 'problem', 'denied');
      expect(find.text('No camera access'), findsOneWidget);
      expect(find.text('Open Settings'), findsOneWidget);
      expect(find.byType(UiKitView), findsNothing);
      expect(find.byType(BuddyStance), findsNothing);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
  });
}
