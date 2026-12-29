// The Health screen's Body signals group: a row shows a real reading with its
// source, or what it still needs, and never a number nobody measured.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/health/cuff_readings.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/ui2/screens/body_signals.dart';
import 'package:openstrap_edge/ui2/screens/health_screen.dart' show HealthData;
import 'package:openstrap_edge/ui2/ui2.dart';

Future<void> _pump(
  WidgetTester t, {
  HealthData? health,
  Future<ImportedSignals> Function()? loader,
}) async {
  t.view.physicalSize = const Size(1170, 2532);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    theme: buildTheme(Brightness.light),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: SingleChildScrollView(
        child: BodySignals(
          health: health,
          loader: loader ?? () async => const ImportedSignals(),
        ),
      ),
    ),
  ));
  await t.pump();
  await t.pump();
}

final _at = DateTime(2026, 12, 18, 7, 40);

void main() {
  testWidgets('nothing measured: every row is there and none has a number',
      (t) async {
    await _pump(t,
        health: const HealthData(today: {
          'skin_temp': {'value': null, 'note': 'need_baseline:have=1,need=3'},
        }));
    for (final name in [
      'Steps',
      'Blood oxygen',
      'Skin temperature',
      'Body age (estimate)',
      'Blood pressure',
    ]) {
      expect(find.text(name), findsOneWidget, reason: name);
    }
    expect(find.text('Wear the band for 2 more nights'), findsOneWidget);
    expect(find.text('Turn on'), findsOneWidget);
    expect(find.text('Add'), findsNWidgets(2));
    expect(find.text('Set up'), findsOneWidget);
    expect(find.textContaining('%'), findsNothing);
    expect(find.textContaining('mmHg'), findsNothing);
  });

  testWidgets('readings show with the app they came from', (t) async {
    await _pump(
      t,
      health: const HealthData(
        today: {
          'daily': {
            'steps': {
              'value': 6400,
              'confidence': 0.9,
              'inputs_used': ['phone_pedometer'],
            },
          },
          'skin_temp': {'value': 0.4, 'confidence': 0.5},
        },
        profile: {'age': 30, 'sex': 'm'},
        vo2max: 45,
      ),
      loader: () async => ImportedSignals(
        oxygen: (percent: 97, source: 'Oximeter app', at: _at),
        pressure: CuffReading(
            at: _at, source: 'Cuff app', systolic: 118, diastolic: 76),
      ),
    );
    expect(find.text('6,400'), findsOneWidget);
    expect(find.text('97%'), findsOneWidget);
    expect(find.textContaining('Oximeter app'), findsOneWidget);
    expect(find.text('118/76 mmHg'), findsOneWidget);
    expect(find.textContaining('Cuff app'), findsOneWidget);
    // A distance from the user's own nights, never degrees.
    expect(find.text('+0.40 SD'), findsOneWidget);
    expect(find.text('From your recent runs. Not WHOOP Age.'), findsOneWidget);
  });

  testWidgets('a failed read is not reported as no readings', (t) async {
    await _pump(t, loader: () async => throw StateError('locked'));
    expect(
        find.text('Could not read your saved readings'), findsNWidgets(2));
    expect(find.text('Add'), findsNothing);
  });

  test('a stored row missing a part is not a reading', () {
    expect(ImportedSignals.oxygenFrom({'value': 97, 'ts': 1}), isNull);
    expect(ImportedSignals.oxygenFrom({'ts': 1, 'source': 'x'}), isNull);
  });
}
