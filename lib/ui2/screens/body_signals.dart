// Steps, blood oxygen, skin temperature, body age and blood pressure in one
// group that is always there: each row shows its real reading and where it came
// from, or says what it still needs and opens the place to get it.
//
// Nothing here is worked out from another number. A WHOOP 4 cannot measure
// blood oxygen or blood pressure, so those two rows only ever show a reading
// another device put in the phone's health app, under that app's name. Skin
// temperature is a distance from the user's own nights, and body age is the
// VO2max-based age the Health overview already states: an estimate, and not
// WHOOP's own age score, whose method is not public.

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../compute/vo2max_standing_read.dart' show fitnessAgeFor;
import '../../data/day_label.dart';
import '../../data/db.dart';
import '../../health/cuff_readings.dart';
import '../../health/health_measurement_import.dart' show kKindBloodOxygen;
import '../../l10n/app_localizations.dart';
import '../../l10n/display_text.dart' show uiText;
import '../../models/metric.dart';
import '../../state/app_state.dart';
import '../profile/devices.dart' show bandLabelFor;
import '../profile/phone_import.dart';
import '../profile/profile.dart' show SetRow, settingsGroup;
import '../profile/settings.dart' show EditProfile;
import '../ui2.dart';
import 'blood_pressure.dart';
import 'health_screen.dart' show HealthData, skinTempText;
import 'home_screen.dart';
import 'metric_detail.dart';

/// One blood-oxygen reading, as the phone's health app handed it over.
typedef OxygenReading = ({double percent, String source, DateTime at});

/// The readings that come from other devices. Null means there is none.
class ImportedSignals {
  const ImportedSignals({this.oxygen, this.pressure});
  final OxygenReading? oxygen;
  final CuffReading? pressure;

  static Future<ImportedSignals> load() async {
    final cuff = await CuffBpData.load();
    final rows =
        await LocalDb.importedMeasurements(kKindBloodOxygen, limit: 1);
    return ImportedSignals(
      oxygen: rows.isEmpty ? null : oxygenFrom(rows.first),
      pressure: cuff.readings.firstOrNull,
    );
  }

  /// Null when the row does not hold a whole reading.
  static OxygenReading? oxygenFrom(Map<String, dynamic> row) {
    final value = row['value'], ts = row['ts'], source = row['source'];
    if (value is! num || ts is! num || source is! String) return null;
    return (
      percent: value.toDouble(),
      source: source,
      at: DateTime.fromMillisecondsSinceEpoch(ts.toInt() * 1000),
    );
  }
}

/// Why there is no skin temperature, in words. The block's own note says how
/// many nights it has when that is the reason.
String skinTempMissing(Object? note) {
  final m = RegExp(r'need_baseline:have=(\d+),need=(\d+)')
      .firstMatch(note?.toString() ?? '');
  if (m != null) {
    final left = int.parse(m[2]!) - int.parse(m[1]!);
    if (left > 0) {
      return left == 1
          ? 'Wear the band for 1 more night'
          : 'Wear the band for $left more nights';
    }
  }
  return 'No reading from your last night';
}

class BodySignals extends StatefulWidget {
  /// The Health screen's own read; null while it is loading or if it failed.
  final HealthData? health;

  /// Handed in by a test; the database otherwise.
  final Future<ImportedSignals> Function()? loader;
  const BodySignals({super.key, this.health, this.loader});

  @override
  State<BodySignals> createState() => _BodySignalsState();
}

class _BodySignalsState extends State<BodySignals> with RevisionReload {
  ImportedSignals? _imported;
  bool _failed = false;
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void reload() => _load();

  Future<void> _load() async {
    final t = beginRead(#imported);
    try {
      final got = await (widget.loader ?? ImportedSignals.load)();
      if (!stillNewest(#imported, t)) return;
      setState(() {
        _imported = got;
        _failed = false;
      });
    } catch (_) {
      // Unreadable is not the same as "you have none": the rows say which.
      if (stillNewest(#imported, t)) setState(() => _failed = true);
    }
  }

  Future<void> _turnOnSteps(BuildContext c) async {
    if (_asking) return;
    _asking = true;
    final messenger = ScaffoldMessenger.of(c);
    final denied = AppLocalizations.of(c)?.settingsStepsPermissionDenied ??
        'Steps stayed off: motion access was not granted. '
            'Allow it in system settings.';
    try {
      final ok = await c.read<AppState>().requestPhoneSteps();
      if (!ok && messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(denied)));
      }
    } catch (_) {
      if (messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(denied)));
      }
    } finally {
      _asking = false;
    }
  }

  /// The live value of something on AppState; null where none is provided.
  T? _app<T>(BuildContext c, T Function(AppState) pick) {
    try {
      return c.select<AppState, T>(pick);
    } on ProviderNotFoundException {
      return null;
    }
  }

  @override
  Widget build(BuildContext c) => settingsGroup(c, 'Body signals', [
        _steps(c),
        _oxygen(c),
        _skinTemp(c),
        _bodyAge(c),
        _pressure(c),
      ]);

  Widget _steps(BuildContext c) =>
      LiveSteps(builder: (c, live) => _stepsRow(c, live));

  Widget _stepsRow(BuildContext c, StepsSoFar? live) {
    final l = AppLocalizations.of(c);
    final counted = widget.health?.daily('steps') ?? Metric.empty;
    final steps = stepsShown(counted, live);
    final phoneOn = _app(c, (a) => a.phoneStepsEnabled) ?? false;
    final name = uiText(c, 'Steps');
    final whoop4 =
        _app(c, (a) => bandLabelFor(a.paired?.generation)) == 'WHOOP 4';
    final bandAllDay = _app(c, (a) => a.bandStepsAllDay) ?? false;
    if (steps != null && !phoneOn && whoop4 && !bandAllDay) {
      // With all-day counting off, a WHOOP 4 counts only while the app is open
      // or a workout runs, so this figure is part of the day and must not pass
      // for all of it.
      return SetRow(LucideIcons.footprints, C.green, name,
          value: thousands(steps),
          sub: 'Only while the app is open. Tap to count with your phone too.',
          onTap: () => _turnOnSteps(c));
    }
    if (steps != null) {
      return SetRow(LucideIcons.footprints, C.green, name,
          value: thousands(steps),
          sub: [
            ?(live != null && steps != counted.value
                ? stepSensorName(strap: live.strap, phone: live.phone, l)
                : stepSensorLabel(counted, l)),
            if (stepsAreLive(counted, live)) l?.stepsLive ?? 'Live',
          ].join(' · '),
          onTap: () => go(c, const MetricDetail('steps')));
    }
    if (!phoneOn && whoop4 && bandAllDay) {
      return SetRow(LucideIcons.footprints, C.green, name,
          value: '—',
          sub: 'Your band counts while it is connected. No steps yet today.',
          onTap: () => go(c, const MetricDetail('steps')));
    }
    if (!phoneOn) {
      return SetRow(LucideIcons.footprints, C.green, name,
          value: 'Turn on',
          sub: whoop4
              ? 'Counts with your phone. Your band counts only while the app '
                  'is open.'
              : 'Counts with your phone',
          onTap: () => _turnOnSteps(c));
    }
    return SetRow(LucideIcons.footprints, C.green, name,
        value: '—',
        sub: 'On. No steps counted yet today.',
        onTap: () => go(c, const MetricDetail('steps')));
  }

  /// A row for a reading only another device can take, when there is none.
  Widget _fromHealthApp(BuildContext c, IconData icon, Color color,
          String name, String device) =>
      SetRow(icon, color, name,
          value: _failed || _imported == null ? '—' : 'Add',
          sub: _failed
              ? 'Could not read your saved readings'
              : _imported == null
                  ? ''
                  : 'Your band can’t measure this. Import it from $device '
                      'through the health app.',
          onTap: () => go(c, const PhoneImport()));

  String _when(BuildContext c, String source, DateTime at) =>
      '$source · ${prettyDay(dayLabelOf(at), AppLocalizations.of(c))}';

  Widget _oxygen(BuildContext c) {
    final name = uiText(c, 'Blood oxygen');
    final r = _imported?.oxygen;
    if (r == null) {
      return _fromHealthApp(
          c, LucideIcons.droplet, C.blue, name, 'an oximeter or a watch');
    }
    final whole = r.percent == r.percent.roundToDouble();
    return SetRow(LucideIcons.droplet, C.blue, name,
        value: '${r.percent.toStringAsFixed(whole ? 0 : 1)}%',
        sub: _when(c, r.source, r.at),
        onTap: () => go(c, const PhoneImport()));
  }

  Widget _skinTemp(BuildContext c) {
    final l = AppLocalizations.of(c);
    final name = uiText(c, 'Skin temperature');
    final today = widget.health?.today;
    final block = (today?['skin_temp'] as Map?)?.cast<String, dynamic>();
    final t = skinTempText(block,
        night: today == null ? null : heldOverNightOf(today),
        units: unitsOf(c),
        l: l);
    return SetRow(LucideIcons.thermometer, C.orange, name,
        value: t == null ? '—' : '${t.value} ${t.unit}'.trim(),
        sub: t?.sub ?? (today == null ? '' : skinTempMissing(block?['note'])),
        onTap: () => go(c, const MetricDetail('skin_temp')));
  }

  Widget _bodyAge(BuildContext c) {
    const name = 'Body age (estimate)';
    final d = widget.health;
    if (d == null) {
      return const SetRow(LucideIcons.gauge, C.orange, name,
          value: '—', chevron: false);
    }
    // From the live profile, so an age or sex edit shows without a reload.
    final profile = _app(c, (a) => a.user) ?? d.profile;
    final vo2 = d.vo2max;
    final age = vo2 == null ? null : fitnessAgeFor(vo2, profile);
    if (age != null) {
      return SetRow(LucideIcons.gauge, C.orange, name,
          value: '${age.round()}',
          sub: 'From your recent runs. Not WHOOP Age.',
          chevron: false);
    }
    if (profile['age'] == null || profile['sex'] == null) {
      return SetRow(LucideIcons.gauge, C.orange, name,
          value: 'Set up',
          sub: 'Add your age and sex, then record a few outdoor runs',
          onTap: () => go(c, const EditProfile()));
    }
    return SetRow(LucideIcons.gauge, C.orange, name,
        value: '—',
        sub: vo2 == null
            ? 'Record a few outdoor runs with the band on'
            : 'No estimate for your age and sex',
        chevron: false);
  }

  Widget _pressure(BuildContext c) {
    final name = AppLocalizations.of(c)?.bpTitle ?? 'Blood pressure';
    final r = _imported?.pressure;
    if (r == null) {
      return _fromHealthApp(
          c, LucideIcons.heartPulse, C.red, name, 'a cuff');
    }
    return SetRow(LucideIcons.heartPulse, C.red, name,
        value: '${r.label} mmHg',
        sub: _when(c, r.source, r.at),
        onTap: () => go(c, const BloodPressureScreen()));
  }
}
