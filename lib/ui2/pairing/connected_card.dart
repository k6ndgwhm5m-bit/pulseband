// The card that slides up once a band has paired: its picture, its name and
// its charge.
//
// It sits on the root overlay, not on the pairing screen: a finished pairing
// closes that screen (RePair, the pushed copy) or swaps it out (the onboarding
// gate), and would take the card along.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../l10n/app_localizations.dart';
import '../../state/app_state.dart';
import '../ui2.dart';
import 'band_hero.dart';

/// Shows the card over whatever is on screen. It removes itself.
void showConnectedCard(OverlayState overlay, AppState app) {
  late final OverlayEntry entry;
  var gone = false;
  entry = OverlayEntry(
    builder: (_) => ConnectedCard(
      app: app,
      onClosed: () {
        if (gone) return;
        gone = true;
        entry.remove();
        entry.dispose();
      },
    ),
  );
  overlay.insert(entry);
  unawaited(HapticFeedback.mediumImpact());
}

class ConnectedCard extends StatefulWidget {
  /// Passed in: the card outlives the screen that opened it.
  final AppState app;
  final VoidCallback onClosed;
  const ConnectedCard({super.key, required this.app, required this.onClosed});

  @override
  State<ConnectedCard> createState() => _ConnectedCardState();
}

class _ConnectedCardState extends State<ConnectedCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _in = AnimationController(vsync: this);
  Timer? _stay;
  bool _started = false, _closing = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _in.duration = motion(context, Motion.connectedCard);
    // A screen reader needs its own time with it.
    if (MediaQuery.maybeAccessibleNavigationOf(context) == true) {
      _stay?.cancel();
      _stay = null;
    } else if (!_closing) {
      _stay ??= Timer(Motion.connectedStay, _close);
    }
    if (!_started) {
      _started = true;
      _in.forward();
    }
  }

  @override
  void dispose() {
    _stay?.cancel();
    _in.dispose();
    super.dispose();
  }

  Future<void> _close() async {
    if (_closing) return;
    _closing = true;
    _stay?.cancel();
    await _in.reverse().orCancel.catchError((Object _) {});
    if (mounted) widget.onClosed();
  }

  @override
  Widget build(BuildContext c) {
    final p = P.of(c);
    final l = AppLocalizations.of(c);
    final done = l?.actionDone ?? 'Done';
    return Material(
      type: MaterialType.transparency,
      child: Stack(children: [
        Positioned.fill(
          child: FadeTransition(
            opacity: _in,
            child: ModalBarrier(
                color: p.shadow.withValues(alpha: .45),
                onDismiss: _close,
                semanticsLabel: done),
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: SafeArea(
            minimum: const EdgeInsets.all(S.x2),
            child: SlideTransition(
              position: Tween(begin: const Offset(0, 1.2), end: Offset.zero)
                  .animate(CurvedAnimation(
                      parent: _in,
                      curve: Curves.easeOutCubic,
                      reverseCurve: Curves.easeInCubic)),
              child: Dismissible(
                key: const ValueKey('connected-card'),
                direction: DismissDirection.down,
                resizeDuration: null,
                onDismissed: (_) {
                  _closing = true;
                  widget.onClosed();
                },
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Container(
                    width: double.infinity,
                    decoration:
                        BoxDecoration(color: p.card, borderRadius: R.rXxl),
                    padding: const EdgeInsets.fromLTRB(S.x5, S.x5, S.x5, S.x4),
                    child: SingleChildScrollView(
                      child: ListenableBuilder(
                        listenable: widget.app,
                        builder: (c, _) => _content(c, p, l, done),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _content(BuildContext c, P p, AppLocalizations? l, String done) {
    final app = widget.app;
    final name = app.strapName?.trim() ?? '';
    // Only what the band has reported: no reading, no line.
    final battery = app.device.batteryPct;
    // Pairing is over either way; "Connected" is said only while it is true.
    final state = app.isConnected
        ? (l?.devicesConnected ?? 'Connected')
        : (l?.pairingPairedTitle ?? 'Paired');
    return Column(mainAxisSize: MainAxisSize.min, children: [
      if (name.isNotEmpty)
        Text(name,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: F.t2.copyWith(color: p.ink)),
      const BandHero(BandHeroState.connected, size: 220),
      Semantics(
          liveRegion: true,
          child: Text(state,
              textAlign: TextAlign.center,
              style: F.t1.copyWith(color: p.ink))),
      const SizedBox(height: S.x1),
      Text(l?.pairingPairedBody ?? 'Setting up the first sync.',
          textAlign: TextAlign.center,
          style: F.body.copyWith(color: p.ink2)),
      if (battery != null) ...[
        const SizedBox(height: S.x3),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(battery < 20 ? LucideIcons.batteryLow : LucideIcons.batteryFull,
              size: 20, color: p.on(battery < 20 ? C.orange : C.green)),
          const SizedBox(width: S.x2),
          Flexible(
            child: Text(
                l?.profileBandBattery(battery.round()) ??
                    'Band ${battery.round()}%',
                style: F.body
                    .copyWith(color: p.ink, fontWeight: FontWeight.w600)),
          ),
        ]),
      ],
      const SizedBox(height: S.x5),
      BigButton(done, color: C.blue, onTap: _close),
    ]);
  }
}
