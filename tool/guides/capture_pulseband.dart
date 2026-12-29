// Pictures of the real screens, filled with INVENTED sample data. Opt-in: set
// PREVIEW_DIR. Not a golden and not a behaviour test.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/health/cuff_readings.dart';
import 'package:openstrap_edge/ui2/screens/body_signals.dart';
import 'package:openstrap_edge/ui2/screens/health_screen.dart' show HealthData;

import '../../test/support/bundled_fonts.dart';
import '../../test/support/guide_r2_scenes.dart' show r2OpenDb;
import '../../test/support/live_guide_harness.dart';
import '../../test/support/skeleton_fixture.dart' show skLoadAppFonts;

final _out = Platform.environment['PREVIEW_DIR'];
const _dpr = 2.0;

Map<String, dynamic> _m(num v) =>
    {'value': v, 'confidence': .9, 'tier': 'HIGH'};

class _SampleRepo extends GuideFakeRepo {
  _SampleRepo() : super(withPending: false);

  @override
  Future<Map<String, dynamic>> getToday() async {
    final base = await super.getToday();
    return {
      ...base,
      'daily': {
        ...(base['daily'] as Map<String, dynamic>),
        'sleep': _m(438),
        'hrv': _m(64),
        'resp_rate': _m(14.6),
        'steps': {
          ..._m(6842),
          'inputs_used': ['phone_pedometer'],
        },
      },
      'skin_temp': {'value': 0.3, 'confidence': .8, 'tier': 'ESTIMATE'},
    };
  }

  @override
  Future<Map<String, dynamic>> getProfile() async =>
      const {'name': 'Alex', 'age': 30, 'sex': 'm'};

  @override
  Future<Map<String, dynamic>> getChart(String metric,
      {int? from, int? to, Set<String> signals = const {}}) async {
    final mid = const {
      'resting_hr': 52.0,
      'hrv': 63.0,
      'sleep': 430.0,
      'resp_rate': 14.6,
      'recovery': 68.0,
      'strain': 10.0,
    }[metric];
    if (mid == null) return const {'points': []};
    final n = DateTime.now();
    return {
      'points': [
        for (var i = 29; i >= 0; i--)
          {
            't': DateTime(n.year, n.month, n.day - i, 12)
                    .millisecondsSinceEpoch ~/
                1000,
            'v': mid * (1 + ((i * 7) % 11 - 5) / 60),
          },
      ],
    };
  }
}

Future<void> _png(WidgetTester t, GlobalKey key, String name) async {
  final b = t.renderObject<RenderRepaintBoundary>(find.byKey(key));
  await t.runAsync(() async {
    final image = await b.toImage(pixelRatio: _dpr);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    final f = File('${_out!}/$name.png');
    await f.parent.create(recursive: true);
    await f.writeAsBytes(bytes!.buffer.asUint8List());
  });
}

void main() {
  final skip = _out == null || _out!.isEmpty;
  setUpAll(() async {
    await loadFonts();
    await skLoadAppFonts();
    await r2OpenDb('pulseband_preview.db');
  });

  Future<GlobalKey> open(WidgetTester t, {Widget? home}) async {
    tolerateKnownNextOverflows();
    final key = GlobalKey();
    await pumpLiveGuideApp(t,
        size: const Size(390, 844),
        devicePixelRatio: _dpr,
        brightness: Brightness.dark,
        captureKey: key,
        repo: _SampleRepo(),
        home: home);
    await settleLiveGuide(t, frames: 20);
    return key;
  }

  for (final (i, tab) in ['Today', 'Sleep', 'Activity', 'Health'].indexed) {
    testWidgets('tab $tab', (t) async {
      final key = await open(t);
      if (i > 0) {
        await t.tap(find.text(tab).last);
        await settleLiveGuide(t, frames: 20);
      }
      await _png(t, key, '${i + 1}-${tab.toLowerCase()}');
      if (tab == 'Health') {
        await Scrollable.ensureVisible(t.element(find.byType(BodySignals)),
            alignment: .15);
        await settleLiveGuide(t, frames: 12);
        await _png(t, key, '5-body-signals');
      }
      await t.pumpWidget(const SizedBox());
      await t.pump();
    }, skip: skip);
  }

  testWidgets('body signals with every reading present', (t) async {
    final at = DateTime.now().subtract(const Duration(hours: 3));
    final key = await open(t,
        home: Scaffold(
          body: SafeArea(
            child: ListView(padding: const EdgeInsets.all(16), children: [
              BodySignals(
                health: HealthData(
                  today: {
                    'daily': {
                      'steps': {
                        ..._m(6842),
                        'inputs_used': ['phone_pedometer'],
                      },
                    },
                    'skin_temp': {'value': 0.3, 'confidence': .8},
                  },
                  profile: const {'age': 30, 'sex': 'm'},
                  vo2max: 45,
                ),
                loader: () async => ImportedSignals(
                  oxygen: (percent: 97, source: 'Oximeter app', at: at),
                  pressure: CuffReading(
                      at: at, source: 'Cuff app', systolic: 118, diastolic: 76),
                ),
              ),
            ]),
          ),
        ));
    await _png(t, key, '6-body-signals-filled');
    await t.pumpWidget(const SizedBox());
    await t.pump();
  }, skip: skip);
}
