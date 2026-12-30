// Playing with the buddy: every throw is caught in the end, the ball comes back
// to be thrown again, and nothing keeps running once it lies still.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:openstrap_edge/state/prefs.dart';
import 'package:openstrap_edge/ui2/screens/buddy_mascot.dart';
import 'package:openstrap_edge/ui2/screens/buddy_play.dart';
import 'package:openstrap_edge/ui2/ui2.dart';

const _area = Size(358, 560);

void _run(BuddyGame g, bool Function() until) {
  for (var i = 0; i < 60 * 30 && !until(); i++) {
    g.step(1 / 60);
    expect(g.ball.dx, inInclusiveRange(BuddyGame.ballR, _area.width - BuddyGame.ballR));
    expect(g.ball.dy, lessThanOrEqualTo(_area.height));
    expect(g.buddyX, inInclusiveRange(BuddyGame.buddy / 2, _area.width - BuddyGame.buddy / 2));
  }
  expect(until(), isTrue, reason: '${g.phase} ${g.ball} ${g.v}');
}

Future<BuddyPlayScreenState> _show(WidgetTester t, {bool still = false}) async {
  t.view.physicalSize = const Size(390 * 3, 844 * 3);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    theme: buildTheme(Brightness.light),
    home: Builder(
      builder: (c) => MediaQuery(
        data: MediaQuery.of(c).copyWith(disableAnimations: still),
        child: const BuddyPlayScreen(),
      ),
    ),
  ));
  await t.pump();
  return t.state<BuddyPlayScreenState>(find.byType(BuddyPlayScreen));
}

Finder _ball() => find.byWidgetPredicate(
    (w) => w is Semantics && w.properties.label == 'Throw the ball');

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs.reload();
  });

  test('any throw is caught once, and the ball comes to rest', () {
    for (final v in const [
      Offset.zero,
      Offset(-300, -900),
      Offset(1900, 0),
      Offset(-90000, -90000),
      Offset(0, 1500),
    ]) {
      final g = BuddyGame()..layout(_area);
      expect(g.grab(g.ball), isTrue);
      g.drag(const Offset(300, 200));
      expect(g.catches, 0);
      g.release(v);
      _run(g, () => g.phase == PlayPhase.caught);
      expect(g.catches, 1);
      expect(g.grab(g.ball), isFalse, reason: 'it is his for a moment');
      _run(g, () => g.phase == PlayPhase.rest);
      expect(g.catches, 1);
      expect(g.moving, isFalse);
      g.dispose();
    }
  });

  test('a touch beside the ball does not take it; one in the air can be caught',
      () {
    final g = BuddyGame()..layout(_area);
    expect(g.grab(const Offset(20, 20)), isFalse);
    g.toss();
    for (var i = 0; i < 10; i++) {
      g.step(1 / 60);
    }
    expect(g.grab(g.ball), isTrue);
    expect(g.catches, 0);
    g.dispose();
  });

  testWidgets('a flick: he looks, catches and jumps, then all is still',
      (t) async {
    final s = await _show(t);
    expect(find.text('0'), findsOneWidget);
    expect(s.moving, isFalse);
    await t.flingFrom(t.getCenter(_ball()), const Offset(-120, -160), 900);
    await t.pump();
    expect(s.moving, isTrue);
    final mascot = t.state<BuddyMascotState>(find.byType(BuddyMascot));
    for (var i = 0; i < 1200 && s.game.catches == 0; i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
    await t.pump();
    expect(find.text('1'), findsOneWidget);
    expect(mascot.life.move, BuddyMove.jump);
    for (var i = 0; i < 1200 && s.moving; i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(s.moving, isFalse);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('a tap on the ball throws it', (t) async {
    final s = await _show(t);
    await t.tap(_ball());
    await t.pump();
    expect(s.game.phase, PlayPhase.thrown);
    expect(s.game.v.dy, lessThan(-500));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('a screen reader can throw it too', (t) async {
    final handle = t.ensureSemantics();
    final s = await _show(t);
    t.semantics.tap(find.semantics.byLabel('Throw the ball'));
    await t.pump();
    expect(s.game.phase, PlayPhase.thrown);
    await t.pumpWidget(const SizedBox());
    handle.dispose();
  });

  testWidgets('leaving without having played is clean', (t) async {
    await _show(t);
    await t.pumpWidget(const SizedBox());
    expect(t.takeException(), isNull);
  });

  testWidgets('reduced motion: caught at once, with nothing running',
      (t) async {
    final s = await _show(t, still: true);
    await t.tap(_ball());
    await t.pump();
    expect(s.game.catches, 1);
    expect(s.moving, isFalse);
    expect(find.text('1'), findsOneWidget);
  });

  testWidgets('stroking him gives hearts, once per touch', (t) async {
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.light),
      home: const Center(child: BuddyMascot(size: 132, semanticLabel: 'Buddy')),
    ));
    await t.pump(const Duration(seconds: 2));
    final s = t.state<BuddyMascotState>(find.byType(BuddyMascot));
    final g = await t.startGesture(t.getCenter(find.byType(BuddyMascot)));
    await g.moveBy(const Offset(30, 0));
    expect(s.life.move, isNot(BuddyMove.love));
    for (var i = 0; i < 3; i++) {
      await g.moveBy(const Offset(-50, 0));
      await g.moveBy(const Offset(50, 0));
    }
    expect(s.life.move, BuddyMove.love);
    await g.up();
    await t.pump(const Duration(seconds: 2));
    final down = await t.startGesture(t.getCenter(find.byType(BuddyMascot)));
    for (var i = 0; i < 6; i++) {
      await down.moveBy(const Offset(0, 60));
    }
    expect(s.life.move, isNot(BuddyMove.love), reason: 'that is a scroll');
    await down.up();
    await t.pumpWidget(const SizedBox());
  });
}
