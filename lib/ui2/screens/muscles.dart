// THE BODY YOU CAN TAP: which muscle is where, and exercises that train it.
//
// A man's or a woman's body, chosen the first time and changed with one tap.
// The drawing and the exercise lists are in lib/ui2/activity/muscles.dart. It
// is general guidance and reads nothing about the wearer.

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show SemanticsProperties;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../l10n/app_localizations.dart';
import '../../state/prefs.dart';
import '../activity/catalogue.dart' show exerciseByKey;
import '../activity/exercise_drawing.dart';
import '../activity/exercise_figure.dart';
import '../activity/muscles.dart';
import '../skeleton/guide_plot.dart' show GuideDecoration;
import '../ui2.dart';
import 'coach.dart' show kCoachAccent;

class MusclesScreen extends StatefulWidget {
  const MusclesScreen({super.key});

  @override
  State<MusclesScreen> createState() => _MusclesScreenState();
}

class _MusclesScreenState extends State<MusclesScreen> {
  /// Null until one is chosen.
  bool? _woman = switch (Prefs.getString(Prefs.muscleBody, '')) {
    'female' => true,
    'male' => false,
    _ => null,
  };
  bool _back = false;
  Muscle? _on;

  void _choose(bool woman) {
    Prefs.setString(Prefs.muscleBody, woman ? 'female' : 'male');
    setState(() => _woman = woman);
  }

  Future<void> _open(Muscle m) async {
    setState(() => _on = m);
    await showModalBottomSheet<void>(
      context: context,
      sheetAnimationStyle: sheetMotion(context),
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: P.of(context).card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(R.xxl)),
      ),
      builder: (_) => _MuscleSheet(m),
    );
    if (mounted) setState(() => _on = null);
  }

  Widget _chip(BuildContext c, String label, bool on, VoidCallback tap) {
    final p = P.of(c);
    return Semantics(
      selected: on,
      child: Pressable(
        onTap: tap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: S.x4, vertical: S.x2),
          decoration: BoxDecoration(
            color: on ? p.fill(kCoachAccent) : p.card,
            borderRadius: R.rPill,
          ),
          child: Text(label,
              style: F.cap.copyWith(color: on ? p.inkOnFill : p.ink2)),
        ),
      ),
    );
  }

  Widget _choice(BuildContext c, AppLocalizations? l) {
    final p = P.of(c);
    Widget one(bool woman, String label) => Expanded(
          child: Pressable(
            semanticLabel: label,
            onTap: () => _choose(woman),
            child: Container(
              padding: const EdgeInsets.all(S.x4),
              decoration:
                  BoxDecoration(color: p.card, borderRadius: R.rXl),
              child: Column(children: [
                Expanded(
                    child: BodyFigure(woman: woman, back: false)),
                const SizedBox(height: S.x3),
                Text(label, style: F.head.copyWith(color: p.ink)),
              ]),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.all(S.x4),
      child: Column(children: [
        Text(l?.muscleChoose ?? 'Choose a body',
            textAlign: TextAlign.center,
            style: F.t2.copyWith(color: p.ink)),
        const SizedBox(height: S.x5),
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 440),
              child: Row(children: [
                one(false, l?.muscleMan ?? 'Male'),
                const SizedBox(width: S.x3),
                one(true, l?.muscleWoman ?? 'Female'),
              ]),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _body(BuildContext c, AppLocalizations? l, bool woman) {
    final p = P.of(c);
    return Column(children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: S.x4),
        child: Text(l?.muscleTap ?? 'Tap a muscle',
            textAlign: TextAlign.center,
            style: F.body.copyWith(color: p.ink3)),
      ),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: S.x3),
          child: AnimatedSwitcher(
            duration: motion(c, Motion.slow),
            child: SizedBox.expand(
              key: ValueKey((woman, _back)),
              child: BodyFigure(
                  woman: woman, back: _back, on: _on, onMuscle: _open),
            ),
          ),
        ),
      ),
      SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(S.x4),
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: S.x2,
            children: [
              _chip(c, l?.muscleFront ?? 'Front', !_back,
                  () => setState(() => _back = false)),
              _chip(c, l?.muscleBack ?? 'Back', _back,
                  () => setState(() => _back = true)),
              const SizedBox(width: S.x3),
              _chip(c, l?.muscleMan ?? 'Male', !woman, () => _choose(false)),
              _chip(c, l?.muscleWoman ?? 'Female', woman,
                  () => _choose(true)),
            ],
          ),
        ),
      ),
    ]);
  }

  @override
  Widget build(BuildContext c) {
    final l = AppLocalizations.of(c);
    final woman = _woman;
    return Scaffold(
      backgroundColor: P.of(c).bg,
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: S.x4),
            child: NavBar(l?.muscleTitle ?? 'Muscles'),
          ),
          Expanded(
              child: woman == null ? _choice(c, l) : _body(c, l, woman)),
        ]),
      ),
    );
  }
}

/// The drawn body, as large as fits. With [onMuscle] every muscle is a button.
class BodyFigure extends StatelessWidget {
  final bool woman, back;
  final Muscle? on;
  final ValueChanged<Muscle>? onMuscle;
  const BodyFigure({
    super.key,
    required this.woman,
    required this.back,
    this.on,
    this.onMuscle,
  });

  /// Room above the head for the hair, and below the feet.
  static const double _above = 12, _below = 4;

  /// How much the drawing is enlarged on [size], and where its (0, 0) is.
  static (double, Offset) fit(Size size) {
    const tall = bodyTall + _above + _below;
    final scale = (size.height / tall).clamp(0.0, size.width / (bodyHalf * 2));
    return (
      scale,
      Offset(size.width / 2,
          (size.height - tall * scale) / 2 + _above * scale),
    );
  }

  @override
  Widget build(BuildContext c) {
    final p = P.of(c);
    final chart = BodyChart(woman: woman, back: back);
    final figure = RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: BodyFigurePainter(
          chart,
          on: on,
          skin: Color.alphaBlend(p.ink3.withValues(alpha: .28), p.bg),
          muscle: Color.alphaBlend(p.ink3.withValues(alpha: .62), p.bg),
          hair: p.ink3,
          lit: p.fill(C.orange),
          l: AppLocalizations.of(c),
          direction: Directionality.of(c),
          onMuscle: onMuscle,
        ),
      ),
    );
    final tap = onMuscle;
    if (tap == null) return ExcludeSemantics(child: figure);
    return LayoutBuilder(
      builder: (c, box) => GestureDetector(
        excludeFromSemantics: true,
        behavior: HitTestBehavior.opaque,
        onTapUp: (d) {
          final (scale, zero) = fit(box.biggest);
          if (scale <= 0) return;
          final m = chart.at((d.localPosition - zero) / scale);
          if (m != null) tap(m);
        },
        child: figure,
      ),
    );
  }
}

class BodyFigurePainter extends CustomPainter implements GuideDecoration {
  final BodyChart chart;
  final Muscle? on;
  final Color skin, muscle, hair, lit;
  final AppLocalizations? l;
  final TextDirection direction;
  final ValueChanged<Muscle>? onMuscle;
  BodyFigurePainter(
    this.chart, {
    required this.on,
    required this.skin,
    required this.muscle,
    required this.hair,
    required this.lit,
    required this.l,
    required this.direction,
    this.onMuscle,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final (scale, zero) = BodyFigure.fit(size);
    canvas
      ..save()
      ..translate(zero.dx, zero.dy)
      ..scale(scale)
      ..drawPath(chart.skin, Paint()..color = skin);
    chart.muscles.forEach((m, path) =>
        canvas.drawPath(path, Paint()..color = m == on ? lit : muscle));
    canvas
      ..drawPath(chart.hair, Paint()..color = hair)
      ..restore();
  }

  @override
  SemanticsBuilderCallback get semanticsBuilder => (size) {
        final (scale, zero) = BodyFigure.fit(size);
        return [
          for (final MapEntry(key: m, value: path) in chart.muscles.entries)
            CustomPainterSemantics(
              rect: () {
                final r = path.getBounds();
                return Rect.fromLTRB(r.left * scale, r.top * scale,
                        r.right * scale, r.bottom * scale)
                    .shift(zero);
              }(),
              properties: SemanticsProperties(
                label: m.label(l),
                button: true,
                textDirection: direction,
                onTap: onMuscle == null ? null : () => onMuscle!(m),
              ),
            ),
        ];
      };

  @override
  bool shouldRepaint(BodyFigurePainter old) =>
      old.chart != chart ||
      old.on != on ||
      old.skin != skin ||
      old.muscle != muscle ||
      old.lit != lit;

  @override
  bool shouldRebuildSemantics(BodyFigurePainter oldDelegate) =>
      oldDelegate.chart != chart ||
      oldDelegate.l != l ||
      oldDelegate.onMuscle != onMuscle;
}

class _MuscleSheet extends StatefulWidget {
  final Muscle muscle;
  const _MuscleSheet(this.muscle);

  @override
  State<_MuscleSheet> createState() => _MuscleSheetState();
}

class _MuscleSheetState extends State<_MuscleSheet> {
  String? _open;

  Widget _exercise(BuildContext c, String key) {
    final p = P.of(c);
    final e = exerciseByKey(key);
    if (e == null) return const SizedBox();
    final open = key == _open;
    return Column(children: [
      Semantics(
        expanded: open,
        child: Pressable(
          onTap: () => setState(() => _open = open ? null : key),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: S.x2),
            child: Row(children: [
              ExerciseDrawing(key, color: p.on(kCoachAccent), size: 44),
              const SizedBox(width: S.x3),
              Expanded(
                child: Text(
                    e.labelFor(Localizations.localeOf(c).languageCode),
                    style: F.body.copyWith(color: p.ink)),
              ),
              Icon(open ? LucideIcons.chevronUp : LucideIcons.chevronDown,
                  size: 18, color: p.ink3),
            ]),
          ),
        ),
      ),
      AnimatedSize(
        duration: motion(c, Motion.slow),
        curve: Curves.easeOutCubic,
        child: open
            ? Center(
                child: ExerciseFigure(key,
                    color: p.on(kCoachAccent), height: 220))
            : const SizedBox(width: double.infinity),
      ),
    ]);
  }

  @override
  Widget build(BuildContext c) {
    final p = P.of(c);
    final l = AppLocalizations.of(c);
    final m = widget.muscle;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(S.x5),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(m.label(l), style: F.t2.copyWith(color: p.ink)),
            Text(m.latin, style: F.cap.copyWith(color: p.ink3)),
            const SizedBox(height: S.x3),
            Text(m.does(l),
                style: F.body.copyWith(color: p.ink2, height: 1.45)),
            const SizedBox(height: S.x5),
            Text(l?.muscleGrow ?? 'Exercises that grow it',
                style: F.head.copyWith(color: p.ink)),
            const SizedBox(height: S.x1),
            for (final key in m.exercises) _exercise(c, key),
            const SizedBox(height: S.x4),
            Text(
              l?.muscleTip ??
                  'Train it about twice a week, with a few sets that end close to your limit. Add a little when it gets easy. General guidance: stop if anything hurts.',
              style: F.cap.copyWith(color: p.ink3, height: 1.45),
            ),
          ],
        ),
      ),
    );
  }
}
