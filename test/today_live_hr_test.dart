// The live heart rate on Today: the number and its graph move with each beat,
// the card goes when the link does, and it holds the stream only while mounted.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/data/models.dart';
import 'package:openstrap_edge/state/app_state.dart';
import 'package:openstrap_edge/sync/paired_device.dart' show PairedDevice;
import 'package:openstrap_edge/ui2/ui2.dart';
import 'package:provider/provider.dart';

void main() {
  Finder graph() => find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is LineChart);

  Future<void> show(WidgetTester t, AppState app) =>
      t.pumpWidget(ChangeNotifierProvider<AppState>.value(
        value: app,
        child: MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: const Scaffold(body: TodayLiveHr()),
        ),
      ));

  testWidgets('beats draw a number and a graph that follow the band',
      (t) async {
    final app = AppState.forTesting();
    addTearDown(app.dispose);
    app.paired = PairedDevice('r1', 's1', generation: 'gen4');
    app.device.connection = 'connected';
    final now = DateTime.now().millisecondsSinceEpoch;
    void beat(int hr, int i) => app.debugFeedEngineState(
        '',
        DeviceState()
          ..connection = 'connected'
          ..liveHr = hr
          ..liveHrAt = now - 5000 + i * 1000);
    for (final (i, hr) in [61, 64, 70].indexed) {
      beat(hr, i);
    }
    await show(t, app);
    await t.pumpAndSettle();
    expect(find.text('70'), findsOneWidget);
    expect(graph(), findsOneWidget);
    LineChart line() =>
        t.widget<CustomPaint>(graph()).painter! as LineChart;
    expect(line().d, [61, 64, 70]);

    beat(75, 3);
    app.notifyListeners();
    await t.pumpAndSettle();
    expect(find.text('75'), findsOneWidget);
    expect(line().d, [61, 64, 70, 75]);
  });

  testWidgets('no band, no card and no number', (t) async {
    final app = AppState.forTesting();
    addTearDown(app.dispose);
    await show(t, app);
    await t.pumpAndSettle();
    expect(find.byType(LiveHrCard), findsNothing);
  });

  testWidgets('connected without a beat says so', (t) async {
    final app = AppState.forTesting();
    addTearDown(app.dispose);
    app.paired = PairedDevice('r1', 's1', generation: 'gen4');
    app.device.connection = 'connected';
    await show(t, app);
    await t.pumpAndSettle();
    expect(find.text('No live reading'), findsOneWidget);
    expect(graph(), findsNothing);
  });
}
