// Home starts short: rings, buddy, steps. The rest is one tap away and stays
// open once asked for.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:openstrap_edge/coach/coach_config.dart';
import 'package:openstrap_edge/data/day_label.dart';
import 'package:openstrap_edge/data/local_repository.dart';
import 'package:openstrap_edge/state/app_state.dart';
import 'package:openstrap_edge/state/home_layout.dart';
import 'package:openstrap_edge/state/prefs.dart';
import 'package:openstrap_edge/ui2/screens/buddy.dart';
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

void main() {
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
    expect(find.byType(BuddyCard), findsOneWidget);
    expect(find.text('Steps'), findsWidgets);
    expect(find.byType(TodayLiveHr), findsNothing);

    await t.tap(find.text('Show more'));
    await settle();
    expect(find.byType(TodayLiveHr), findsOneWidget);
    expect(Prefs.getBool(Prefs.homeShowAll, false), isTrue);

    await t.tap(find.text('Show less'));
    await settle();
    expect(find.byType(TodayLiveHr), findsNothing);
    expect(t.takeException(), isNull);
  });
}
