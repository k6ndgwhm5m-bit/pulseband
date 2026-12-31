// live_step_runs.dart — pure, I/O-free: which SPANS of a live session the
// strap's 100 Hz pedometer actually saw walking. No BLE, no DB, no clock.
//
// WHY THIS EXISTS
// `live_coverage` used to get ONE row per connected session, spanning the whole
// wall-clock hull of the link (`deriveLiveCoverageWindow`, deliberately biased
// wide by `kCoverageDutyFloor`). That row answered "was a live link up", which
// was the right question while its job was to exclude minutes from a 1 Hz step
// ESTIMATE. That estimator is gone. The row's only remaining job is to say what
// the strap measured and WHEN — and for that a hull is a lie by omission:
// measured on the owner's own export for 2026-08-08, the band claimed 9.35 h of
// coverage for 216 steps (0.4 spm) while the phone had 11 h for 7,775 (11.8
// spm). Hand a per-window source ladder that hull and the day loses ~7,000
// steps — a different failure from whole-day precedence, the same size.
//
// So a span here is "the stream was delivering AND the pedometer counted",
// assembled from the same completed 60 s chunks the ingest path already runs
// `pedometer()` over. A chunk that counted nothing does not extend a run; the
// still hours between two walks are simply never claimed.
//
// SPAN LENGTH IS SAMPLED TIME, NEVER WALL TIME. A chunk covers `seconds` of
// signal however long it took to arrive: 60 s of samples dribbled in over three
// hours of a flaky link covers 60 s, not three hours. Over-claiming here would
// be the same bug in a smaller box.
//
// The counter itself is unchanged and stays where it is (analytics
// `pedometer`), and so is its gain — these runs carry the RAW count, and
// `StepParams.gain` is applied exactly once, at the moment a run is banked.

/// `live_coverage.source` for OUR OWN algorithm on the strap's 100 Hz IMU.
///
/// DISTINCT from `LocalDb.kStepSourceBand` ('band', which the NOOP importer
/// also writes) and from the gen5 on-chip counter (which never reaches this
/// table at all — it is read from `decoded_onehz.step_count`). A source ladder
/// cannot rank tiers it cannot tell apart.
const String kStepSourceStrap = 'strap_100hz';

// ── GATE 1: the strap may only count steps during GAIT ──────────────────────
//
// OXWALK_VALIDATION §1/§5: on a free-living wrist the counter's error is
// TWO-SIDED and unbounded above — worst over-count +199.5% (P18: 217 true steps
// read as 650), against +5.3% worst at the hip. Both 3x over-counters were
// low-ambulation hours, i.e. the wrist scored rhythmic ARM work as gait. A
// rowing, boxing, elliptical or lifting session is an hour of exactly that, and
// under a per-window source ladder the strap would win those windows outright
// and bank hundreds of steps nobody took.
//
// So a session that is not locomotion on foot contributes NO steps. It keeps HR,
// strain, zones and everything else; the phone covers those minutes instead. No
// active session at all is unchanged — passive wear still counts, which is the
// case the owner asked for ("when we get from strap is, when we get from strap").
//
// DERIVED-OR-PINNED, per the `kRouteTypeKeys` precedent: the catalogue has no
// gait flag to derive from (and `Track`/`gps` do not separate gait — Track.
// distance holds Rowing and Swimming, gps: true holds Cycling and Kayaking), so
// this set is PINNED against the catalogue by `gait_step_types_test.dart` in
// both directions. A key here that no activity can produce is the exact shape of
// the bug that left {'run','cycle','walk','hike'} matching nothing, ever.
//
// The set is deliberately TIGHT — foot locomotion with a free, gait-cadence arm
// swing, which is the only motion OxWalk measured:
//   * 'stairs' and 'stair_climber' are out — a hand on a rail damps the swing
//     and the corpus is level walking. Under-count risk only, but absent beats
//     wrong.
//   * 'sprinting', 'track_intervals', 'hurdles' are out — mostly standing
//     recovery, and sprint arm mechanics sit at the 5 steps/s ceiling of the
//     0.2-2.0 s interval guard rather than inside it.
// 'rucking' is in on hiking's footing: the same walk under a pack, with the
// arms still free to swing. Hands held on the shoulder straps damp the swing
// the way a rail does, so a ruck can under-count; it cannot over-count.
// 'treadmill_ruck' is the same walk on a belt, as 'treadmill' is to a run.
// Widening it is one line plus a test edit; do that only with evidence.
const Set<String> kGaitStepTypeKeys = {
  'running',
  'trail_running',
  'walking',
  'hiking',
  'rucking',
  'dog_walking',
  'treadmill',
  'treadmill_ruck',
  'cross_country',
};

/// True when a session of [type] is locomotion on foot, so the strap's
/// pedometer may count it. False for null — "no type" is not a gait type; the
/// caller decides separately what "no session at all" means.
bool isGaitStepType(String? type) =>
    type != null && kGaitStepTypeKeys.contains(type.toLowerCase());

// ── GATE 2: the stream must actually be fast enough to count ────────────────
//
// The counter works in seconds, so it has to be told the rate the samples really
// came at. Its error on the OxWalk wrist set then hardly moves with the rate:
//     100 Hz  MAPE 16.7%   50 Hz  16.9%   25 Hz  17.3%
// (An earlier counter worked in samples and lost most of the count below 50 Hz,
// which is why the floor used to sit there.)
//
// 25 Hz is the floor because it is the slowest rate that was MEASURED. Under it
// nothing is known, so nothing is counted.
//
// The rate must be MEASURED, never assumed: how fast a band sends its motion is
// documented nowhere in this tree, and live frames are never stored.
const double kMinLiveSampleRateHz = 25.0;

/// A silence this long between two live frames is a stopped stream, not a
/// stall inside a stream. The partial minute is closed at the gap (counted on
/// its own if it arrived fast enough) and the samples after it start a fresh
/// chunk. Joining the two sides instead would count a seam that was never
/// walked, and a few such holes push a whole minute of real steps under
/// [kMinLiveSampleRateHz].
const int kLiveImuGapMs = 10000;

/// True while gen4's `0x33` stream is arriving, so the slower `0x2B` copy of the
/// same motion must be ignored. As long as [kLiveImuGapMs]: by the time the
/// fallback takes over, the last `0x33` chunk is closed.
bool imu33IsLive(int? lastMs, int nowMs) =>
    lastMs != null && (nowMs - lastMs).abs() <= kLiveImuGapMs;

/// Samples per wall-clock second actually achieved over a span — the measured
/// rate, not the assumed one.
///
/// Null when it cannot be measured (no span, no samples), which callers must
/// treat as "do not count": an unmeasurable window is exactly the one this gate
/// exists for. Holes in the stream pull this down; [liveSignalRateHz] tells a
/// slow band from a fast one with holes in it.
double? achievedSampleRateHz(int samples, int? startMs, int? endMs) {
  if (samples <= 0 || startMs == null || endMs == null || endMs <= startMs) {
    return null;
  }
  return samples * 1000 / (endMs - startMs);
}

/// How much of the silence before a frame of [samples] is a hole in the stream,
/// not the wait for the frame itself. 0 for the ordinary unevenness of a link.
int liveStallMs(int gapMs, int samples) {
  final frameMs = samples * 10; // at 100 Hz, the fastest a band sends
  return gapMs > 1500 && gapMs > 3 * frameMs ? gapMs - frameMs : 0;
}

/// The rate the band sampled at, which is what the counter must be told.
///
/// [stalledMs] is the part of the span that was silent ([liveStallMs]). A silent
/// stretch is either lost signal, and then the band's rate is that of the rest,
/// or signal that came late in one go, and then taking the silence out gives a
/// rate no band sends: the plain rate over the span is the right one.
///
/// Near one of the usual rates it IS that rate, so the count on screen does not
/// waver with the arrival times. Null when it cannot be measured.
double? liveSignalRateHz(int samples, int? startMs, int? endMs,
    {int stalledMs = 0}) {
  final plain = achievedSampleRateHz(samples, startMs, endMs);
  if (plain == null) return null;
  var hz = plain;
  if (stalledMs > 0 && plain < 90) {
    final active =
        achievedSampleRateHz(samples, startMs! + stalledMs, endMs) ?? plain;
    if (active <= 110) hz = active;
  }
  if (hz >= 90) return 100;
  for (final usual in const [50.0, 25.0]) {
    if ((hz - usual).abs() <= usual * .08) return usual;
  }
  return hz;
}

/// One counted piece of signal: its pre-gain steps and its sampled seconds.
typedef StepChunk = ({int rawSteps, int seconds});

/// One contiguous stretch of streamed signal in which the pedometer counted.
class LiveStepRun {
  const LiveStepRun(this.startTs, this.endTs, this.rawSteps,
      {this.chunks = const []});

  /// Epoch seconds in the BAND's record-time base — the same base
  /// `live_coverage` rows are compared in.
  final int startTs;
  final int endTs;

  /// PRE-gain count. See the file header.
  final int rawSteps;

  /// The counted pieces this run was built from, oldest first (a minute each,
  /// the last one often shorter). A personal calibration needs the pace of each:
  /// the average over the run is dragged down by its half-still first and last
  /// minutes.
  final List<StepChunk> chunks;

  int get seconds => endTs - startTs;

  @override
  String toString() => 'LiveStepRun($startTs..$endTs, ${seconds}s, $rawSteps)';
}

/// Folds completed pedometer chunks into contiguous gait runs.
class GaitRuns {
  GaitRuns({this.maxRuns = 512});

  /// Ceiling on how many separate runs one connected session may hold — a bound
  /// on both memory and the session checkpoint that mirrors them. 512
  /// non-contiguous counting minutes is ~8.5 h of stop-start walking inside a
  /// single session.
  final int maxRuns;

  final List<LiveStepRun> _runs = [];

  List<LiveStepRun> get runs => List.unmodifiable(_runs);
  bool get isEmpty => _runs.isEmpty;
  void clear() => _runs.clear();

  /// Add one completed chunk: [rawSteps] counted over [seconds] of signal that
  /// ENDED at [endTs] (band base, epoch sec).
  ///
  /// A chunk with no steps is dropped rather than recorded — that is exactly
  /// what SPLITS one walk from the next, and a still minute is not coverage.
  /// [floorTs] is the session's first sampled second; a chunk is never allowed
  /// to claim signal from before it (the first chunk of a session ends slightly
  /// under 60 s after the first frame, because the frames carrying its samples
  /// took wall time to arrive). [chunks] is for a run copied from another list,
  /// so its pieces are not flattened into one.
  void addChunk({
    required int endTs,
    required int seconds,
    required int rawSteps,
    required int floorTs,
    List<StepChunk>? chunks,
  }) {
    if (rawSteps <= 0 || seconds <= 0) return;
    final pieces = chunks ?? [(rawSteps: rawSteps, seconds: seconds)];
    var startTs = endTs - seconds;
    if (startTs < floorTs) startTs = floorTs;
    if (endTs <= startTs) return;
    if (_runs.isNotEmpty) {
      final last = _runs.last;
      // Contiguous with the run in progress (the ordinary case: back-to-back
      // counting minutes), or we are at the cap — either way extend instead of
      // appending.
      //
      // ponytail: at the cap this merges across a gap it should have kept, so a
      // pathological session over-claims one span. Raise `maxRuns` only if real
      // sessions ever get near it.
      if (startTs <= last.endTs || _runs.length >= maxRuns) {
        _runs[_runs.length - 1] = LiveStepRun(
          last.startTs,
          endTs > last.endTs ? endTs : last.endTs,
          last.rawSteps + rawSteps,
          chunks: [...last.chunks, ...pieces],
        );
        return;
      }
    }
    _runs.add(LiveStepRun(startTs, endTs, rawSteps, chunks: pieces));
  }
}
