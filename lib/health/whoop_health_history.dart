// whoop_health_history.dart — the history the WHOOP app saved into Apple
// Health, brought in as imported WHOOP days.
//
// For someone whose membership ended: WHOOP's own app no longer shows the
// history, but what it wrote to Apple Health is still on the phone.
//
//   * ONLY WHAT WHOOP SAVED. Samples from any other app are ignored.
//   * NO RECOVERY, NO STRAIN: Apple Health has no such types, so those stay
//     absent. HRV is left out too: Apple stores SDNN and every HRV number here
//     is RMSSD, a different quantity.
//   * NO DAY CALORIES: the energy WHOOP saves may cover workouts only, and a
//     partial sum would read as a whole day. Workouts keep their own energy.
//   * A day the band measured, or the CSV export filled, is never replaced
//     (WhoopImporter.writeHealthStoreDays).

import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:health/health.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../compute/derivation_engine.dart' show DerivationEngine;
import '../compute/profile.dart';
import '../data/day_label.dart';
import '../data/db.dart';
import '../data/storage_operation.dart';
import '../import/whoop_import.dart';
import '../sync/reset_gate.dart';
import 'health_rhr_seed.dart' show isOwnHealthSample;
import 'health_workout_import.dart' show deletedUuids, workoutsFrom;

/// How far back to look. WHOOP 4.0 shipped in 2021.
const int kWhoopHistoryYears = 8;

/// The band keeps about two weeks of raw seconds, so a day this recent may
/// still arrive from it and must stay open.
const int kWhoopHistoryOpenDays = 21;

/// Shorter sleeps cannot be told from a nap, and a nap is not the day's sleep.
const int kMinNightSec = 3 * 3600;

/// Apart by more than this and two stretches are two sleeps.
const int _kSessionGapSec = 90 * 60;

const List<HealthDataType> kWhoopHistoryTypes = [
  HealthDataType.SLEEP_IN_BED,
  HealthDataType.SLEEP_ASLEEP,
  HealthDataType.SLEEP_LIGHT,
  HealthDataType.SLEEP_DEEP,
  HealthDataType.SLEEP_REM,
  HealthDataType.SLEEP_AWAKE,
  HealthDataType.RESTING_HEART_RATE,
  HealthDataType.RESPIRATORY_RATE,
  HealthDataType.BLOOD_OXYGEN,
  HealthDataType.WORKOUT,
];

/// Saved by the WHOOP app, and not by this one.
bool isWhoopSample(HealthDataPoint p, String ownId) =>
    !isOwnHealthSample(p.sourceId, p.sourceName, ownId) &&
    (p.sourceName.toLowerCase().contains('whoop') ||
        p.sourceId.toLowerCase().contains('whoop'));

typedef _Seg = ({int start, int end, HealthDataType type});

/// One night's fields, or null when [segs] is no night.
({int start, int end, Map<String, dynamic> fields})? _nightOf(
    List<_Seg> segs) {
  // Overlapping samples are resolved to one state per moment, so a second
  // counts once: the specific stage first, plain "asleep" last.
  const order = [
    HealthDataType.SLEEP_AWAKE,
    HealthDataType.SLEEP_DEEP,
    HealthDataType.SLEEP_REM,
    HealthDataType.SLEEP_LIGHT,
    HealthDataType.SLEEP_ASLEEP,
    HealthDataType.SLEEP_IN_BED,
  ];
  final cuts = {
    for (final s in segs) ...[s.start, s.end],
  }.toList()
    ..sort();
  final secs = <HealthDataType, int>{};
  int? onset, wake;
  for (var i = 0; i + 1 < cuts.length; i++) {
    final a = cuts[i], b = cuts[i + 1];
    HealthDataType? state;
    for (final t in order) {
      if (segs.any((s) => s.type == t && s.start <= a && s.end >= b)) {
        state = t;
        break;
      }
    }
    if (state == null) continue;
    secs[state] = (secs[state] ?? 0) + b - a;
    if (state != HealthDataType.SLEEP_AWAKE &&
        state != HealthDataType.SLEEP_IN_BED) {
      onset ??= a;
      wake = b;
    }
  }
  int of(HealthDataType t) => secs[t] ?? 0;
  final light = of(HealthDataType.SLEEP_LIGHT);
  final deep = of(HealthDataType.SLEEP_DEEP);
  final rem = of(HealthDataType.SLEEP_REM);
  final plain = of(HealthDataType.SLEEP_ASLEEP);
  final awake = of(HealthDataType.SLEEP_AWAKE);
  final asleep = light + deep + rem + plain;
  if (onset == null || wake == null || asleep < kMinNightSec) return null;
  // Stages only when they cover the sleep; a part would read as the whole.
  final staged = plain <= 60 && deep + rem > 0;
  final hasBed = segs.any((s) => s.type == HealthDataType.SLEEP_IN_BED);
  // Without an in-bed or awake record there is nothing to say about time awake,
  // and an efficiency of 100% would be made up.
  final inBed = hasBed || awake > 0 ? cuts.last - cuts.first : null;
  return (
    start: cuts.first,
    end: cuts.last,
    fields: {
      'asleepMin': asleep / 60,
      'inBedMin': inBed == null ? null : inBed / 60,
      'lightMin': staged ? light / 60 : null,
      'deepMin': staged ? deep / 60 : null,
      'remMin': staged ? rem / 60 : null,
      'awakeMin': awake > 0 ? awake / 60 : null,
      'sleepOnset': onset,
      'sleepWake': wake,
    },
  );
}

/// WHOOP's samples as day → fields, keyed by the local date woken into. Pure.
///
/// [before] is the first day label left out: today is still being measured.
Map<String, Map<String, dynamic>> whoopDaysFrom(
  Iterable<HealthDataPoint> points, {
  required String ownId,
  required String before,
}) {
  int sec(DateTime t) => t.millisecondsSinceEpoch ~/ 1000;
  String label(int s) =>
      dayLabelOf(DateTime.fromMillisecondsSinceEpoch(s * 1000));
  final segs = <_Seg>{};
  final readings = <({HealthDataPoint p, String key, double v})>[];
  for (final p in points) {
    if (!isWhoopSample(p, ownId)) continue;
    final a = sec(p.dateFrom), b = sec(p.dateTo);
    switch (p.type) {
      case HealthDataType.SLEEP_IN_BED ||
            HealthDataType.SLEEP_ASLEEP ||
            HealthDataType.SLEEP_LIGHT ||
            HealthDataType.SLEEP_DEEP ||
            HealthDataType.SLEEP_REM ||
            HealthDataType.SLEEP_AWAKE:
        // A single stretch longer than a day is a bad record.
        if (b > a && b - a <= 24 * 3600) {
          segs.add((start: a, end: b, type: p.type));
        }
      case HealthDataType.RESTING_HEART_RATE ||
            HealthDataType.RESPIRATORY_RATE ||
            HealthDataType.BLOOD_OXYGEN:
        final raw = p.value;
        if (raw is! NumericHealthValue) continue;
        var v = raw.numericValue.toDouble();
        final (key, lo, hi) = switch (p.type) {
          HealthDataType.RESTING_HEART_RATE => ('rhr', 30.0, 120.0),
          HealthDataType.RESPIRATORY_RATE => ('resp', 4.0, 40.0),
          _ => ('spo2', 70.0, 100.0),
        };
        // HealthKit keeps oxygen as a fraction.
        if (key == 'spo2' && v <= 1) v *= 100;
        // Out of range is dropped, never clamped.
        if (!(v >= lo && v <= hi)) continue;
        readings.add((p: p, key: key, v: v));
      default:
        break;
    }
  }

  final out = <String, Map<String, dynamic>>{};
  final nights = <({int start, int end, String day})>[];
  final sorted = segs.toList()..sort((a, b) => a.start.compareTo(b.start));
  void close(List<_Seg> s) {
    final n = _nightOf(s);
    if (n == null) return;
    final day = label(n.fields['sleepWake'] as int);
    if (day.compareTo(before) >= 0) return;
    nights.add((start: n.start, end: n.end, day: day));
    final held = out[day];
    // Two long sleeps on one date: the longer one is the night.
    if (held == null ||
        (n.fields['asleepMin'] as double) > (held['asleepMin'] as double)) {
      out[day] = n.fields;
    }
  }

  var group = <_Seg>[];
  var groupEnd = 0;
  for (final s in sorted) {
    if (group.isNotEmpty && s.start - groupEnd > _kSessionGapSec) {
      close(group);
      group = [];
      groupEnd = 0;
    }
    group.add(s);
    if (s.end > groupEnd) groupEnd = s.end;
  }
  if (group.isNotEmpty) close(group);

  // Oldest first, so the latest reading of a day is the one kept.
  readings.sort((a, b) => a.p.dateTo.compareTo(b.p.dateTo));
  var n = 0;
  for (final r in readings) {
    final a = sec(r.p.dateFrom), b = sec(r.p.dateTo);
    // A reading taken in a night belongs to the day woken into, even when its
    // own time is before midnight. Both lists run forward in time.
    while (n < nights.length && nights[n].end < b) {
      n++;
    }
    final day = n < nights.length && a >= nights[n].start
        ? nights[n].day
        : label(b);
    if (day.compareTo(before) >= 0) continue;
    (out[day] ??= {})[r.key] = r.v;
  }
  return out;
}

class WhoopHistoryResult {
  /// WHOOP days and workouts now in the app from this read.
  final int days, workouts;

  /// Days left alone: the band measured them, or the CSV export filled them.
  final int kept;

  /// The rows are in, but the summaries built from them failed.
  final Object? finalizeError;

  const WhoopHistoryResult(this.days, this.workouts, this.kept,
      [this.finalizeError]);

  /// WHOOP saved nothing there, or the read was not allowed. HealthKit does
  /// not say which.
  bool get foundNothing => days == 0 && workouts == 0 && kept == 0;
}

class WhoopHealthHistory {
  WhoopHealthHistory({Health? health, bool? isApple, String? ownId})
      : _health = health ?? Health(),
        _isApple = isApple ?? Platform.isIOS,
        _ownId = ownId;

  final Health _health;
  final bool _isApple;
  final String? _ownId;

  /// Shows the system sheet for types not decided yet. True does NOT mean
  /// allowed: HealthKit never tells an app that a read was refused.
  Future<bool> requestPermission() async {
    if (!_isApple) return false;
    try {
      await _health.configure();
      return await _health.requestAuthorization(
        kWhoopHistoryTypes,
        permissions: [
          for (final _ in kWhoopHistoryTypes) HealthDataAccess.READ,
        ],
      );
    } catch (e) {
      debugPrint('[whoop_history] permission: $e');
      return false;
    }
  }

  Future<WhoopHistoryResult> import({
    DerivationEngine? engine,
    Profile? profile,
    DateTime? now,
    void Function(int days)? onProgress,
  }) async {
    if (!_isApple) return const WhoopHistoryResult(0, 0, 0);
    final gen = ResetGate.generation;
    if (ResetGate.active) {
      throw StateError('The import was cancelled because app data was reset.');
    }
    final end = now ?? DateTime.now();
    // Failing here stops the import: without our own id, our own samples
    // could not be told apart.
    final ownId = _ownId ?? (await PackageInfo.fromPlatform()).packageName;
    final mine = <HealthDataPoint>[];
    // In quarters, keeping only WHOOP's samples, so another app's years of
    // readings are never all in memory. A failed quarter stops the import:
    // carrying on would leave a silent hole.
    for (var m = kWhoopHistoryYears * 12; m > 0; m -= 3) {
      final a = DateTime(end.year, end.month - m, end.day);
      final b = m <= 3 ? end : DateTime(end.year, end.month - m + 3, end.day);
      final got = await _health.getHealthDataFromTypes(
        types: kWhoopHistoryTypes,
        startTime: a,
        endTime: b,
      );
      mine.addAll(got.where((p) => isWhoopSample(p, ownId)));
    }
    if (mine.isEmpty) return const WhoopHistoryResult(0, 0, 0);

    final days = whoopDaysFrom(mine, ownId: ownId, before: todayLabel(end));
    final gone = await deletedUuids();
    final workouts = [
      for (final w in workoutsFrom(mine, ownApp: ownId))
        if (!gone.contains(w.uuid)) w.toRow(),
    ];
    return withStorageOperation(() async {
      if (ResetGate.active || ResetGate.changedSince(gen)) {
        throw StateError(
            'The import was cancelled because app data was reset.');
      }
      final r = await WhoopImporter.writeHealthStoreDays(
        days,
        openFrom: dayLabelOf(DateTime(
            end.year, end.month, end.day - kWhoopHistoryOpenDays)),
        resetGeneration: gen,
        onProgress: onProgress,
      );
      await LocalDb.putImportedWorkouts(workouts);
      Object? failed;
      if (engine != null && profile != null && r.written > 0) {
        try {
          await engine.finalizeImport(profile);
        } catch (e) {
          failed = e;
        }
      }
      return WhoopHistoryResult(r.written, workouts.length, r.kept, failed);
    });
  }
}
