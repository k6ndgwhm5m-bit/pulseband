// The band's picture, large, in the middle of the pairing screen. Rings leave
// it while the phone is looking; a small badge says how it went.
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../skeleton/guide_plot.dart' show GuideDecoration;
import '../ui2.dart';

enum BandHeroState { ready, searching, connected, problem, bluetoothOff }

/// The band itself. Decoration: the words beside it say what it is.
class BandPicture extends StatelessWidget {
  final double size;
  const BandPicture({super.key, required this.size});

  @override
  Widget build(BuildContext c) => Image.asset(
        'assets/images/band.png',
        width: size,
        height: size,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        excludeFromSemantics: true,
      );
}

class BandHero extends StatefulWidget {
  final BandHeroState state;
  final double size;
  const BandHero(this.state, {super.key, this.size = 260});

  @override
  State<BandHero> createState() => _BandHeroState();
}

class _BandHeroState extends State<BandHero>
    with SingleTickerProviderStateMixin {
  late final AnimationController _rings = AnimationController(vsync: this);

  bool get _searching => widget.state == BandHeroState.searching;

  void _sync() => Motion.configureSearchRings(_rings,
      enabled: _searching && Motion.enabled(context));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(BandHero old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _rings.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) {
    final p = P.of(c);
    final size = widget.size;
    final badge = switch (widget.state) {
      BandHeroState.connected => (LucideIcons.check, C.green),
      BandHeroState.problem => (LucideIcons.triangleAlert, C.orange),
      BandHeroState.bluetoothOff => (LucideIcons.bluetoothOff, C.blue),
      BandHeroState.ready || BandHeroState.searching => null,
    };
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: motion(c, Motion.reveal),
      curve: Curves.easeOutCubic,
      builder: (_, v, child) => Opacity(
          opacity: v, child: Transform.scale(scale: .9 + .1 * v, child: child)),
      child: SizedBox.square(
        dimension: size,
        child: RepaintBoundary(
          child: Stack(alignment: Alignment.center, children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _HeroPainter(
                    _rings,
                    searching: _searching,
                    moving: _searching && Motion.enabled(c),
                    glow: p.stage,
                    ring: p.on(C.blue)),
              ),
            ),
            BandPicture(size: size * .72),
            if (badge case (final icon, final color))
              Positioned(
                right: size * .16,
                bottom: size * .12,
                child: Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                      color: p.card,
                      shape: BoxShape.circle,
                      border: Border.all(color: p.on(color), width: 2)),
                  child: Icon(icon, size: 22, color: p.on(color)),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

/// A soft light behind the band, and the rings.
class _HeroPainter extends CustomPainter implements GuideDecoration {
  final Animation<double> clock;
  final bool searching, moving;
  final Color glow, ring;
  _HeroPainter(this.clock,
      {required this.searching,
      required this.moving,
      required this.glow,
      required this.ring})
      : super(repaint: clock);

  static const _count = 3;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final full = size.shortestSide / 2;
    canvas.drawCircle(
        centre,
        full,
        Paint()
          ..shader = RadialGradient(
                  colors: [glow, glow.withValues(alpha: 0)], stops: const [.35, 1])
              .createShader(Rect.fromCircle(center: centre, radius: full)));
    if (!searching) return;
    for (var i = 0; i < _count; i++) {
      final t = moving ? (clock.value + i / _count) % 1.0 : (i + 1) / (_count + 1);
      canvas.drawCircle(
          centre,
          full * (.5 + .5 * Curves.easeOut.transform(t)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = ring.withValues(alpha: (1 - t) * .7));
    }
  }

  @override
  bool shouldRepaint(_HeroPainter old) =>
      old.searching != searching ||
      old.moving != moving ||
      old.glow != glow ||
      old.ring != ring;
}
