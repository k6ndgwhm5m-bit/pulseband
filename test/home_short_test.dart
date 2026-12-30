// Home starts short: rings, steps, live heart rate. The rest is one tap away and stays
// open once asked for.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:openstrap_edge/coach/coach_config.dart';
import 'package:openstrap_edge/data/day_label.dart';
import 'package:openstrap_edge/data/live_coverage_policy.dart'
    show CoverageSpan;
import 'package:openstrap_edge/data/local_repository.dart';
import 'package:openstrap_edge/state/app_state.dart';
import 'package:openstrap_edge/state/home_layout.dart';
import 'package:openstrap_edge/state/prefs.dart';
import 'package:openstrap_edge/sync/paired_device.dart' show PairedDevice;
import 'package:openstrap_edge/ui2/screens/buddy_mascot.dart';
import 'package:openstrap_edge/ui2/screens/screens.dart';
import 'package:openstrap_edge/ui2/ui2.dart';

class _Repo extends LocalRepository {
  @override
  Future<Map<String, dynamic>> getToday() async => {
        'daily': {
          'steps': {'value': 40, 'confidence': .8, 'tier': 'ESTIMATE'},
        },
        'sleep': const {},
        'step_goal': 10000,
        'status': {'today_day': todayLabel()},
      };
  @override
  Future<Map<String, dynamic>> getInsights() async => const {};
  @override
  Future<Map<String, dynamic>> getProfile() async =>
      {'name': 'Alex', 'step_goal': 10000};
  @override
  Future<List<String>> availableDays() async => [todayLabel()];
}

/// A morning with nothing worked out yet.
class _EmptyRepo extends _Repo {
  @override
  Future<Map<String, dynamic>> getToday() async => {
        'daily': const {},
        'sleep': const {},
        'status': {'today_day': todayLabel()},
      };
}

void main() {
  testWidgets('a day with nothing stored yet still shows the walk so far',
      (t) async {
    SharedPreferences.setMockInitialValues({});
    await Prefs.reload();
    final app = AppState.forTesting();
    addTearDown(app.dispose);
    app.paired = PairedDevice('r1', 's1', generation: 'gen4');
    app.repo = _EmptyRepo();
    t.view.physicalSize = const Size(390 * 3, 6000 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: app),
        ChangeNotifierProvider(create: (_) => CoachConfig()),
      ],
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        home: const Scaffold(body: HomeScreen(hour: 9)),
      ),
    ));
    for (var i = 0; i < 40; i++) {
      await t.pump(const Duration(milliseconds: 20));
    }
    // The card is on Home before anything has counted, and claims nothing.
    final tile = find.ancestor(
        of: find.text('Steps'), matching: find.byType(SignalCard));
    expect(tile, findsOneWidget);
    expect(find.descendant(of: tile, matching: find.text('No count')),
        findsOneWidget);
    expect(find.text('64'), findsNothing);
    final at = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    app.debugSetTodaySpans([
      CoverageSpan(startTs: at - 1, endTs: at, steps: 64, fromBand: true),
    ]);
    // "No count" fades out and the number fades in.
    for (var i = 0; i < 40; i++) {
      await t.pump(const Duration(milliseconds: 20));
    }
    expect(find.text('64'), findsOneWidget);
    expect(tile, findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('the rest of Home waits behind Show more, and the choice is kept',
      (t) async {
    SharedPreferences.setMockInitialValues({});
    await Prefs.reload();
    HomeLayout.debugShowAll = null;
    addTearDown(() => HomeLayout.debugShowAll = true);
    final app = AppState.forTesting();
    addTearDown(app.dispose);
    app.repo = _Repo();
    t.view.physicalSize = const Size(390 * 3, 6000 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: app),
        ChangeNotifierProvider(create: (_) => CoachConfig()),
      ],
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        home: const Scaffold(body: HomeScreen(hour: 9)),
      ),
    ));
    Future<void> settle() async {
      for (var i = 0; i < 40; i++) {
        await t.pump(const Duration(milliseconds: 20));
      }
    }

    await settle();
    // The buddy stands beside the tabs, not in the page.
    expect(find.byType(BuddyMascot), findsNothing);
    final tile = find.ancestor(
        of: find.text('Steps'), matching: find.byType(SignalCard));
    expect(tile, findsOneWidget);
    // The two live readings are there without asking, steps first.
    expect(find.byType(TodayLiveHr), findsOneWidget);
    expect(t.getTopLeft(tile).dy,
        lessThan(t.getTopLeft(find.byType(TodayLiveHr)).dy));
    expect(find.text('Show more'), findsOneWidget);

    await t.tap(find.text('Show more'));
    await settle();
    expect(find.byType(TodayLiveHr), findsOneWidget);
    expect(Prefs.getBool(Prefs.homeShowAll, false), isTrue);

    await t.tap(find.text('Show less'));
    await settle();
    expect(find.text('Show more'), findsOneWidget);
    expect(find.byType(TodayLiveHr), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
