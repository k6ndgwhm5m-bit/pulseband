// TODAY'S STEPS, MOVING WITH THE WALK.
//
// The stored count only changes after a derive. While the band's motion is
// arriving, `AppState.stepsSoFarToday` puts the walk in progress through the
// same ladder as the stored spans, and every screen that prints today's steps
// draws from here so they cannot disagree.
//
// It rebuilds ALONE: the tick is once a second, and a `watch` in a screen would
// rebuild that whole screen with it.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/metric.dart' show Metric;
import '../state/app_state.dart';

/// Today's count so far, which sensors it came from, and whether the band is
/// counting this second.
typedef StepsSoFar = ({int total, bool strap, bool phone, bool counting});

/// [a]'s count so far today, or null when nothing has counted.
StepsSoFar? stepsSoFarOf(AppState a) {
  final s = a.stepsSoFarToday;
  return s == null
      ? null
      : (
          total: s.total,
          strap: s.strap > 0,
          phone: s.phone > 0,
          counting: a.countingStepsLive,
        );
}

/// The number to print for today: the live total once it has passed the stored
/// one. Null when neither exists. A day another device's own counter answered
/// for ([stored] says so) is left alone.
double? stepsShown(Metric stored, StepsSoFar? live) {
  final v = stored.value;
  if (live == null || !_countedInSpans(stored)) return v?.toDouble();
  if (v != null && v >= live.total) return v.toDouble();
  return live.total.toDouble();
}

/// Whether [live] may describe a day whose stored count is [stored].
bool stepsAreLive(Metric stored, StepsSoFar? live) =>
    live != null && live.counting && _countedInSpans(stored);

bool _countedInSpans(Metric m) =>
    !m.inputsUsed.contains('wearable_pedometer') &&
    !m.inputsUsed.contains('band_step_counter');

class LiveSteps extends StatefulWidget {
  final Widget Function(BuildContext, StepsSoFar?) builder;
  const LiveSteps({super.key, required this.builder});

  @override
  State<LiveSteps> createState() => _LiveStepsState();
}

class _LiveStepsState extends State<LiveSteps> {
  /// Null where there is no app behind the screen (the gallery, a guide demo).
  AppState? _app;

  /// A band that goes silent sends nothing to rebuild on, so without this the
  /// count would go on reading as live.
  Timer? _stale;

  @override
  void initState() {
    super.initState();
    try {
      _app = context.read<AppState>();
    } catch (_) {
      _app = null;
    }
    _app?.retainLiveStepsView();
  }

  @override
  void dispose() {
    _stale?.cancel();
    _app?.releaseLiveStepsView();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) {
    if (_app == null) return widget.builder(c, null);
    final now = c.select<AppState, StepsSoFar?>(stepsSoFarOf);
    if (now != null && now.counting && _stale?.isActive != true) {
      _stale = Timer(AppState.liveStepsMaxAge * 1.05, () {
        if (mounted) setState(() {});
      });
    }
    return widget.builder(c, now);
  }
}
