// WHOOP's own Apple Health samples as past days: only WHOOP's count, a night
// belongs to the day woken into, overlaps count once, a value out of range is
// dropped, and what was not recorded stays absent.
import 'package:flutter_test/flutter_test.dart';
import 'package:health/health.dart';
import 'package:openstrap_edge/health/whoop_health_history.dart';

const _own = 'com.example.pulseband';

HealthDataPoint _p(HealthDataType type, DateTime a, DateTime b,
        {num v = 0, String app = 'WHOOP', String id = 'com.whoop.iphone'}) =>
    HealthDataPoint(
      uuid: '$type-$a-$app',
      value: NumericHealthValue(numericValue: v),
      type: type,
      unit: HealthDataUnit.NO_UNIT,
      dateFrom: a,
      dateTo: b,
      sourcePlatform: HealthPlatformType.appleHealth,
      sourceDeviceId: '',
      sourceId: id,
      sourceName: app,
    );

Map<String, Map<String, dynamic>> _days(List<HealthDataPoint> p) =>
    whoopDaysFrom(p, ownId: _own, before: '2026-12-01');

void main() {
  final night = [
    _p(HealthDataType.SLEEP_LIGHT, DateTime(2026, 11, 9, 23),
        DateTime(2026, 11, 10, 3)),
    _p(HealthDataType.SLEEP_DEEP, DateTime(2026, 11, 10, 3),
        DateTime(2026, 11, 10, 5)),
    _p(HealthDataType.SLEEP_REM, DateTime(2026, 11, 10, 5),
        DateTime(2026, 11, 10, 6)),
  ];

  test('a night is the day woken into, with its stages', () {
    final d = _days(night);
    expect(d.keys, ['2026-11-10']);
    final n = d['2026-11-10']!;
    expect(n['asleepMin'], 420);
    expect(n['lightMin'], 240);
    expect(n['deepMin'], 120);
    expect(n['remMin'], 60);
    // Nothing said how long they lay awake or in bed.
    expect(n['inBedMin'], isNull);
    expect(n['awakeMin'], isNull);
  });

  test('the same sleep recorded twice counts once', () {
    final d = _days([
      ...night,
      _p(HealthDataType.SLEEP_ASLEEP, DateTime(2026, 11, 9, 23),
          DateTime(2026, 11, 10, 6)),
    ]);
    expect(d['2026-11-10']!['asleepMin'], 420);
  });

  test('other apps, and this app, are left out', () {
    final a = DateTime(2026, 11, 10, 6);
    expect(
        _days([
          _p(HealthDataType.RESTING_HEART_RATE, a, a,
              v: 50, app: 'Watch', id: 'com.apple.health'),
          _p(HealthDataType.RESTING_HEART_RATE, a, a,
              v: 50, app: 'My WHOOP', id: _own),
        ]),
        isEmpty);
  });

  test('oxygen is a percent; out of range is dropped, not clamped', () {
    final a = DateTime(2026, 11, 10, 6);
    final d = _days([
      _p(HealthDataType.BLOOD_OXYGEN, a, a, v: .96),
      _p(HealthDataType.RESTING_HEART_RATE, a, a, v: 300),
    ]);
    expect(d['2026-11-10']!['spo2'], closeTo(96, 1e-9));
    expect(d['2026-11-10']!.containsKey('rhr'), isFalse);
  });

  test('a nap is no night, and today is left to the band', () {
    expect(
        _days([
          _p(HealthDataType.SLEEP_ASLEEP, DateTime(2026, 11, 10, 14),
              DateTime(2026, 11, 10, 15)),
          _p(HealthDataType.SLEEP_ASLEEP, DateTime(2026, 11, 30, 23),
              DateTime(2026, 12, 1, 7)),
        ]),
        isEmpty);
  });
}
