// Buddy Run on screen: with taps from start to finish, and with the camera
// only once somebody stands in the picture.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:openstrap_edge/state/prefs.dart';
import 'package:openstrap_edge/theme/theme_controller.dart';
import 'package:openstrap_edge/ui2/screens/buddy_play.dart';
import 'package:openstrap_edge/ui2/screens/pose_camera.dart';
import 'package:openstrap_edge/ui2/ui2.dart';
import 'package:openstrap_edge/voice/buddy_voice.dart';

Future<void> _pump(WidgetTester t, Widget home, {double text = 1}) async {
  t.view.physicalSize = const Size(390 * 3, 844 * 3);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  await t.pumpWidget(ChangeNotifierProvider(
      create: (_) =>
          ThemeController.seed(AppThemeChoice.light, Brightness.light),
      child: MaterialApp(
      theme: buildTheme(Brightness.light),
      builder: (c, child) => MediaQuery(
          data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(text)),
          child: child!),
      home: home)));
  await t.pump();
}

/// Time passing in pictures of 50 ms.
Future<void> _run(WidgetTester t, double seconds) async {
  for (var i = 0; i < seconds * 20; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs.reload();
  });

  testWidgets('taps play a whole round, and it can be played again',
      (t) async {
    await _pump(
        t,
        BuddyRunScreen(
            camera: false, seconds: 12, random: math.Random(1)));
    await _run(t, .2);
    expect(find.textContaining('Get ready'), findsOneWidget);
    await _run(t, 3.2);
    // Every button at every moment: whatever comes is answered.
    var presses = 0;
    while (find.text('Nice run!').evaluate().isEmpty && presses++ < 60) {
      for (final icon in [
        LucideIcons.arrowUp,
        LucideIcons.arrowDown,
        LucideIcons.star
      ]) {
        final b = find.byIcon(icon);
        if (b.evaluate().isNotEmpty) await t.tap(b, warnIfMissed: false);
      }
      await _run(t, .6);
    }
    expect(find.text('Nice run!'), findsOneWidget);
    expect(find.text('Score 0'), findsNothing);
    // A best score is one you moved for.
    expect(Prefs.getInt('${Prefs.buddyRunBest}_12', 0), 0);
    await t.tap(find.text('Play again'));
    await _run(t, .3);
    expect(find.textContaining('Get ready'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('without jumping there is no jump button; large text fits',
      (t) async {
    await _pump(
        t, const BuddyRunScreen(camera: false, jumps: false),
        text: 2);
    await _run(t, 4);
    expect(find.byIcon(LucideIcons.arrowUp), findsNothing);
    expect(find.byIcon(LucideIcons.arrowDown), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('without the camera there are taps; the choice of jumping is kept',
      (t) async {
    await _pump(t, const BuddyPlayScreen());
    expect(find.text('Start'), findsNothing);
    await t.tap(find.text('No jumping'));
    await t.pump();
    expect(Prefs.getBool(Prefs.buddyRunJumps, true), isFalse);
    await t.tap(find.text('2 min'));
    await t.pump();
    final play = find.text('Play with taps');
    await t.ensureVisible(play);
    await t.tap(play);
    await _run(t, 1);
    final game = t.widget<BuddyRunScreen>(find.byType(BuddyRunScreen));
    expect((game.camera, game.seconds, game.jumps), (false, 120, false));
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('with the camera it waits for somebody to stand there',
      (t) async {
    const codec = StandardMethodCodec();
    var id = -1;
    final m = t.binding.defaultBinaryMessenger;
    m.setMockMethodCallHandler(SystemChannels.platform_views, (call) async {
      if (call.method == 'create') {
        id = (call.arguments as Map)['id'] as int;
        m.setMockMethodCallHandler(
            MethodChannel('${kPoseCameraView}_$id'), (_) async => null);
      }
      return null;
    });
    m.setMockMethodCallHandler(BuddyVoice.channel, (_) async => null);
    addTearDown(() {
      m.setMockMethodCallHandler(SystemChannels.platform_views, null);
      m.setMockMethodCallHandler(BuddyVoice.channel, null);
    });
    await _pump(t, const BuddyRunScreen(camera: true));
    await _run(t, 1);
    expect(find.textContaining('Step back'), findsOneWidget);
    // The camera's pictures come on a real clock.
    for (var i = 0; i < 10; i++) {
      await m.handlePlatformMessage(
          '${kPoseCameraView}_$id',
          codec.encodeMethodCall(const MethodCall('body', {
            'shoulderL': [.4, .3, .9],
            'shoulderR': [.6, .3, .9],
            'hipL': [.45, .55, .9],
            'hipR': [.55, .55, .9],
          })),
          (_) {});
      await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)));
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(find.textContaining('Get ready'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
}
