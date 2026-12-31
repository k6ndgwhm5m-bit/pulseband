// The pairing screen's band picture, and the card that slides up once a band
// has paired. The card outlives the screen that opened it.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:openstrap_edge/state/app_state.dart';
import 'package:openstrap_edge/ui2/onboarding/pairing.dart';
import 'package:openstrap_edge/ui2/pairing/band_hero.dart';
import 'package:openstrap_edge/ui2/pairing/connected_card.dart';
import 'package:openstrap_edge/ui2/ui2.dart';

class _Pairs extends AppState {
  _Pairs() : super.forTesting();

  @override
  Future<bool> accessorySetupSupported() async => true;

  @override
  Future<void> pairViaAccessorySetup({String? serial}) async {}
}

Future<void> _frames(WidgetTester t) async {
  for (var i = 0; i < 30; i++) {
    await t.pump(const Duration(milliseconds: 32));
  }
}

Future<void> _open(WidgetTester t, AppState app) async {
  await t.pumpWidget(MaterialApp(
    theme: buildTheme(Brightness.light),
    home: Builder(
      builder: (c) => Scaffold(
        body: TextButton(
          onPressed: () => showConnectedCard(Overlay.of(c), app),
          child: const Text('open'),
        ),
      ),
    ),
  ));
  await t.tap(find.text('open'));
  await _frames(t);
  expect(find.byType(ConnectedCard), findsOneWidget);
}

Future<void> _hero(WidgetTester t, BandHeroState state,
    {bool still = false}) async {
  await t.pumpWidget(MaterialApp(
    theme: buildTheme(Brightness.light),
    builder: (c, child) => MediaQuery(
        data: MediaQuery.of(c).copyWith(disableAnimations: still),
        child: child!),
    home: Scaffold(body: Center(child: BandHero(state))),
  ));
  await _frames(t);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('a pairing shows the card, and it outlives the pairing screen',
      (t) async {
    final app = _Pairs();
    addTearDown(app.dispose);
    await t.pumpWidget(ChangeNotifierProvider<AppState>.value(
      value: app,
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Builder(
          builder: (c) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(c).push(MaterialPageRoute<void>(
                  builder: (_) => const PairingScreen())),
              child: const Text('under'),
            ),
          ),
        ),
      ),
    ));
    await t.tap(find.text('under'));
    await _frames(t);
    await t.tap(find.text('Find my band'));
    await _frames(t);
    expect(find.byType(PairingScreen), findsNothing);
    expect(find.byType(ConnectedCard), findsOneWidget);
    // Paired, and no link yet: it may not claim one, nor a charge.
    expect(find.text('Paired'), findsOneWidget);
    expect(find.text('Connected'), findsNothing);
    expect(find.textContaining('%'), findsNothing);

    await t.tap(find.text('Done'));
    await _frames(t);
    expect(find.byType(ConnectedCard), findsNothing);
    expect(find.text('under'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('left alone, the card goes away by itself', (t) async {
    final app = _Pairs();
    addTearDown(app.dispose);
    await _open(t, app);
    await t.pump(Motion.connectedStay);
    await _frames(t);
    expect(find.byType(ConnectedCard), findsNothing);
  });

  testWidgets('it can be swiped down', (t) async {
    final app = _Pairs();
    addTearDown(app.dispose);
    await _open(t, app);
    await t.fling(find.byKey(const ValueKey('connected-card')),
        const Offset(0, 500), 2000);
    await _frames(t);
    expect(find.byType(ConnectedCard), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('the rings move only while the phone is looking', (t) async {
    await _hero(t, BandHeroState.ready);
    expect(t.hasRunningAnimations, isFalse);
    await _hero(t, BandHeroState.searching);
    expect(t.hasRunningAnimations, isTrue);
    await _hero(t, BandHeroState.connected);
    expect(t.hasRunningAnimations, isFalse);
    await _hero(t, BandHeroState.searching, still: true);
    expect(t.hasRunningAnimations, isFalse);
  });
}
