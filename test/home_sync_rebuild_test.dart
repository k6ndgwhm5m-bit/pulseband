// A sync in flight is a ring around the avatar, not a card. The download window
// moves with every banked batch, so only the avatar may rebuild for it.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/ui2/screens/screens.dart';
import 'package:openstrap_edge/ui2/ui2.dart';

import 'support/loading_tabs_repo.dart';

/// A real band time: the ring does not count from an unset clock.
const _t0 = 1790000000;

class _Syncing extends LoadingTabsApp {
  int frontier = 100;
  bool on = true, counted = true;

  @override
  bool get syncingNow => on;

  @override
  ({int? oldest, int? newest, int? frontier}) get downloadWindow =>
      counted
          ? (oldest: _t0, newest: _t0 + 1000, frontier: _t0 + frontier)
          : (oldest: null, newest: null, frontier: null);

  void moved() => notifyListeners();
}

void main() {
  final ring = find.byKey(const ValueKey('sync-ring'));
  double value(WidgetTester t) =>
      (t.widget<CustomPaint>(ring).painter! as Ring).v;

  testWidgets('a banked batch fills the ring and does not rebuild Home',
      (t) async {
    final app = _Syncing();
    await mountLoadingTab(t, LoadingTabsRepo(), const HomeScreen(hour: 9),
        providedApp: app);
    final rings = t.widget(find.byType(RingTrio));
    expect(find.widgetWithText(StatusCard, 'Syncing with your band'),
        findsNothing);
    expect(value(t), closeTo(.1, .001));

    app.frontier = 900;
    app.moved();
    await t.pump();

    expect(value(t), closeTo(.9, .001));
    expect(t.widget(find.byType(RingTrio)), same(rings));
  });

  testWidgets('with no count yet the ring turns, unless motion is reduced',
      (t) async {
    final app = _Syncing()..counted = false;
    await mountLoadingTab(t, LoadingTabsRepo(), const HomeScreen(hour: 9),
        providedApp: app);
    final turning = find.ancestor(
        of: ring, matching: find.byType(RotationTransition)).first;
    bool spins() =>
        t.widget<RotationTransition>(turning).turns.isAnimating;
    expect(value(t), .25);
    final still = MediaQuery.disableAnimationsOf(t.element(ring));
    expect(spins(), !still);

    app.counted = true;
    app.moved();
    await t.pump();
    expect(spins(), isFalse);
  });

  testWidgets('the ring goes when the sync ends, and nothing moves',
      (t) async {
    final handle = t.ensureSemantics();
    final app = _Syncing();
    await mountLoadingTab(t, LoadingTabsRepo(), const HomeScreen(hour: 9),
        providedApp: app);
    final button = find.bySemanticsLabel(
        RegExp(r'^Profile and settings\. Syncing with your band'));
    expect(button, findsOneWidget);
    final size = t.getSize(button);

    app.on = false;
    app.moved();
    await loadingFrames(t);

    expect(ring, findsNothing);
    final idle = find.bySemanticsLabel('Profile and settings');
    expect(idle, findsOneWidget);
    expect(t.getSize(idle), size);
    handle.dispose();
  });
}
