// The buddy's character: a tap makes him play, he dozes off when left alone
// (nothing may keep repainting an idle screen), a tap wakes him, and reduced
// motion keeps him still.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/coach/coach_prompt.dart' show BuddyTone;
import 'package:openstrap_edge/ui2/screens/buddy_mascot.dart';
import 'package:openstrap_edge/ui2/ui2.dart';

Future<void> _show(WidgetTester t, Widget mascot, {bool still = false}) =>
    t.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: still),
        child: Scaffold(body: Center(child: mascot)),
      ),
    ));

BuddyMascotState _state(WidgetTester t) =>
    t.state<BuddyMascotState>(find.byType(BuddyMascot));

void main() {
  Widget buddy({BuddyTone? tone}) =>
      BuddyMascot(size: 160, tone: tone, semanticLabel: 'Your buddy');

  testWidgets('taps go through his moves, then he dozes and a tap wakes him',
      (t) async {
    await _show(t, buddy());
    final s = _state(t);
    expect(s.life.move, BuddyMove.wave, reason: 'he says hello');
    final seen = <BuddyMove>{};
    for (var i = 0; i < 4; i++) {
      await t.tap(find.byType(BuddyMascot));
      seen.add(s.life.move);
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(seen, {
      BuddyMove.wave, BuddyMove.jump, BuddyMove.love, BuddyMove.spin,
    });
    await t.pumpAndSettle();
    expect(s.moving, isFalse);
    expect(s.life.asleep, isTrue);
    await t.tap(find.byType(BuddyMascot));
    await t.pump();
    expect(s.life.asleep, isFalse);
    expect(s.moving, isTrue);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('held while awake he makes his next move, motion off too',
      (t) async {
    for (final still in [false, true]) {
      var taps = 0;
      await _show(
          t,
          BuddyMascot(
              key: ValueKey(still),
              size: 56,
              semanticLabel: 'Your buddy',
              onTap: () => taps++),
          still: still);
      final s = _state(t);
      expect(s.life.move, BuddyMove.wave);
      await t.longPress(find.byType(BuddyMascot));
      expect(s.life.move, BuddyMove.jump);
      expect(taps, 0);
      await t.tap(find.byType(BuddyMascot));
      expect(taps, 1);
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('his eyes go to the finger and come back', (t) async {
    await _show(t, buddy());
    final s = _state(t);
    final box = t.getRect(find.byType(BuddyMascot));
    final g = await t.startGesture(box.topLeft + const Offset(10, 10));
    expect(s.life.target.dx, lessThan(-0.8));
    expect(s.life.target.dy, lessThan(-0.8));
    await g.up();
    expect(s.life.target, Offset.zero);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('a new personality makes him jump', (t) async {
    await _show(t, buddy(tone: BuddyTone.calm));
    await t.pumpAndSettle();
    await _show(t, buddy(tone: BuddyTone.tough));
    expect(_state(t).life.move, BuddyMove.jump);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('working on an answer keeps him up', (t) async {
    await _show(t, const BuddyMascot(size: 32, thinking: true));
    for (var i = 0; i < 40; i++) {
      await t.pump(const Duration(seconds: 1));
    }
    expect(_state(t).moving, isTrue);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('in a row he rests, takes no taps and says nothing', (t) async {
    await _show(t, const BuddyMascot(size: 40));
    expect(
        find.descendant(
            of: find.byType(BuddyMascot), matching: find.byType(Pressable)),
        findsNothing);
    await t.pumpAndSettle();
    expect(_state(t).moving, isFalse);
    expect(_state(t).life.asleep, isFalse);
  });

  testWidgets('reduced motion: no clock, and a tap still changes his face',
      (t) async {
    await _show(t, buddy(), still: true);
    final s = _state(t);
    expect(s.moving, isFalse);
    var painted = 0;
    s.life.addListener(() => painted++);
    await t.tap(find.byType(BuddyMascot));
    expect(s.life.move, BuddyMove.jump);
    expect(painted, 1);
    expect(s.moving, isFalse);
  });

  testWidgets('behind another tab he stops, and goes on when it is opened again',
      (t) async {
    Widget tabs(int open) => IndexedStack(
        index: open, children: [buddy(), const SizedBox(width: 9, height: 9)]);
    await _show(t, tabs(0));
    final s = _state(t);
    expect(s.moving, isTrue);
    await _show(t, tabs(1));
    await t.pump();
    expect(s.moving, isFalse);
    // The app's own theme fade (a new theme each _show) ends; an awake buddy
    // would still be moving here.
    await t.pump(const Duration(milliseconds: 500));
    await t.pump();
    expect(t.binding.transientCallbackCount, 0);
    await _show(t, tabs(0));
    await t.pump();
    expect(s.moving, isTrue);
    await t.pumpWidget(const SizedBox());
  });
}
