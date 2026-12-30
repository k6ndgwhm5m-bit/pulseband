// Glitches seen on a simulated iPhone, each pinned to what the screen should
// have shown instead.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:openstrap_edge/coach/coach_config.dart';
import 'package:openstrap_edge/data/day_label.dart';
import 'package:openstrap_edge/data/local_repository.dart';
import 'package:openstrap_edge/models/metric.dart';
import 'package:openstrap_edge/state/app_state.dart';
import 'package:openstrap_edge/ui2/screens/buddy.dart';
import 'package:openstrap_edge/ui2/screens/driver_breakdown.dart';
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

Widget _app(Widget home) =>
    MaterialApp(theme: buildTheme(Brightness.light), home: home);

void _screen(WidgetTester t, double height) {
  t.view.physicalSize = Size(390 * 3, height * 3);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
}

ReadinessData _recovery(Metric score, double contribution) => ReadinessData(
      readiness: score,
      breakdown: [
        {
          'label': 'hrv',
          'weight': .4,
          'used': true,
          'past_mdc': true,
          'weighted_contribution': contribution,
        },
      ],
      inputsUsed: 1,
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('a difference that rounds to nothing carries no sign', () {
    expect(signed(0, '0'), '0');
    expect(signed(-0.02, '0.0'), '0.0');
    expect(signed(3, '3'), '+3');
    expect(signed(-10, '10'), '−10');
  });

  testWidgets('a detail page runs under the home indicator, and its end clears '
      'it', (t) async {
    _screen(t, 800);
    t.view.padding = const FakeViewPadding(bottom: 34 * 3);
    t.view.viewPadding = const FakeViewPadding(bottom: 34 * 3);
    await t.pumpWidget(_app(Builder(
      builder: (c) => detailScaffold(c, 'Page', [
        for (var i = 0; i < 30; i++) SizedBox(height: 60, child: Text('row $i')),
      ]),
    )));
    expect(t.getRect(find.byType(ListView)).bottom, 800);
    await t.drag(find.byType(ListView), const Offset(0, -4000));
    await t.pumpAndSettle();
    expect(t.getRect(find.text('row 29')).bottom, lessThan(800 - 34));
  });

  testWidgets('with no recovery score, nothing is said to have moved it',
      (t) async {
    _screen(t, 3000);
    await t.pumpWidget(
        _app(ReadinessDetail(data: _recovery(Metric.empty, -6.2))));
    await t.pumpAndSettle();
    expect(find.textContaining('outside your usual range'), findsOneWidget);
    expect(find.textContaining('your score down'), findsNothing);
    expect(find.text('−6.2'), findsNothing);
  });

  testWidgets('an input that moved the score by 0.0 lifted nothing',
      (t) async {
    _screen(t, 3000);
    const score = Metric(value: 74, confidence: .8, tier: MetricTier.high);
    await t.pumpWidget(_app(ReadinessDetail(data: _recovery(score, 0.01))));
    await t.pumpAndSettle();
    expect(find.textContaining('lifting your score'), findsNothing);
    expect(find.text('+0.0'), findsNothing);
    expect(find.text('0.0'), findsOneWidget);

    await t.pumpWidget(_app(
        ReadinessDetail(key: UniqueKey(), data: _recovery(score, -6.2))));
    await t.pumpAndSettle();
    expect(find.textContaining('pulling your score down'), findsOneWidget);
    expect(find.text('−6.2'), findsOneWidget);
  });

  testWidgets('a reading in the middle of its history is not called outside it',
      (t) async {
    _screen(t, 3000);
    const score = Metric(value: 74, confidence: .8, tier: MetricTier.high);
    await t.pumpWidget(_app(ReadinessDetail(data: _recovery(score, 0.01))));
    await t.pumpAndSettle();
    expect(find.textContaining('no, outside your usual range'), findsNothing);
    expect(find.textContaining('yes, within your usual range'), findsOneWidget);
  });

  testWidgets('"right on your usual" and "outside your usual" never meet',
      (t) async {
    List<DriverFacts> facts(double contribution, double value) => driverFacts(
          breakdown: [
            {
              'label': 'resp',
              'used': true,
              'weight': .18,
              'weighted_contribution': contribution,
              'past_mdc': true,
            },
          ],
          baselines: {
            'resp': {
              'value': value,
              'baseline': 13.5,
              'spread': .01,
              'delta': value - 13.5,
              'mdc_multiples': .1,
            },
          },
        );
    late BuildContext c;
    await t.pumpWidget(_app(Builder(builder: (x) {
      c = x;
      return const SizedBox();
    })));
    String said(List<DriverFacts> f) => driverQualifiers(c, f.single).join(' · ');

    // In the middle of the history: inside the usual, and it moved nothing.
    expect(driverValueLine(c, facts(0, 13.52).single),
        contains('right on your usual'));
    expect(said(facts(0, 13.52)), contains('within your usual spread'));
    expect(splitDrivers(facts(0.02, 13.52)).neither, hasLength(1));
    // Off the middle, but by less than the figure shows: no claim either way.
    expect(said(facts(2, 13.52)), isNot(contains('usual spread')));
    // A difference that can be read keeps its verdict.
    expect(said(facts(2, 14.5)), contains('outside your usual spread'));
  });

  testWidgets('a day with no steps says so plainly', (t) async {
    _screen(t, 3000);
    await t.pumpWidget(_app(const DayStepsDetail(
      data: DayStepsData(
        bandHasNoCounter: true,
        note: 'no step count: nothing that can resolve gait measured this day. '
            'A 1 Hz wrist stream cannot count steps, so no number is shown '
            'instead of an invented one',
      ),
    )));
    await t.pumpAndSettle();
    expect(find.textContaining('gait'), findsNothing);
    expect(find.textContaining('1 Hz'), findsNothing);
    expect(find.textContaining('Nothing that can count steps recorded'),
        findsOneWidget);
  });

  testWidgets('the Steps card and the buddy card do not touch', (t) async {
    final app = AppState.forTesting();
    addTearDown(app.dispose);
    app.repo = _Repo();
    _screen(t, 6000);
    await t.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: app),
        ChangeNotifierProvider(create: (_) => CoachConfig()),
      ],
      child: _app(const Scaffold(body: HomeScreen(hour: 9))),
    ));
    for (var i = 0; i < 40; i++) {
      await t.pump(const Duration(milliseconds: 20));
    }
    final steps = find.ancestor(
        of: find.text('Steps'), matching: find.byType(SignalCard));
    expect(
        t.getTopLeft(find.byType(BuddyCard)).dy -
            t.getBottomLeft(steps.first).dy,
        S.x3);
  });
}
