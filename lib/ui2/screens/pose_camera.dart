// The phone's camera with the joints it finds drawn over the picture. Shared by
// the position check (buddy_poses.dart) and the body tests (body_tests.dart).
//
// The camera itself is ios/Runner/PoseCamera.swift, and on Android
// android/app/src/buddy/…/PoseCamera.kt. It keeps the picture and sends only
// where the joints are; nothing here stores them.

import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart' show Geolocator;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../gps/screen_wake.dart';
import '../../l10n/app_localizations.dart';
import '../../pose/pose_check.dart';
import '../../pose/steady_body.dart';
import '../../state/prefs.dart';
import '../skeleton/guide_plot.dart' show GuideDecoration;
import '../ui2.dart';

/// Where the camera part exists.
bool get poseCameraSupported =>
    defaultTargetPlatform == TargetPlatform.iOS ||
    defaultTargetPlatform == TargetPlatform.android;

const String kPoseCameraView = 'pulseband/pose_camera';

/// One picture's joints, and what is needed to lay them over it.
class SeenBody {
  final Body? body;

  /// The picture's width over its height; null when the phone did not say.
  final double? shape;

  /// The front camera is shown like a mirror; the joints are not mirrored.
  final bool mirrored;
  const SeenBody(this.body, this.shape, {required this.mirrored});
}

class PoseCameraFrame extends StatefulWidget {
  /// Each picture's joints, null when nobody is in it.
  final void Function(Body? body, int atMs) onBody;

  /// Whether it is read aloud, now and whenever the button changes it.
  final ValueChanged<bool> onAloud;

  /// Laid over the lower part of the picture.
  final Widget bottom;

  /// Whether the outline is in the position asked for.
  final bool right;
  const PoseCameraFrame({
    super.key,
    required this.onBody,
    required this.onAloud,
    required this.bottom,
    this.right = false,
  });

  @override
  State<PoseCameraFrame> createState() => _PoseCameraFrameState();
}

class _PoseCameraFrameState extends State<PoseCameraFrame> {
  final _clock = Stopwatch()..start();
  final _seen = ValueNotifier<SeenBody?>(null);
  final _steady = SteadyBody();
  MethodChannel? _channel;
  bool _front = true;
  bool _aloud = Prefs.getBool(Prefs.poseVoice, true);

  /// Why there is no picture: 'denied' or 'failed'.
  String? _problem;

  @override
  void initState() {
    super.initState();
    ScreenWake.hold('pose-camera');
  }

  @override
  void dispose() {
    _channel?.setMethodCallHandler(null);
    ScreenWake.releaseOwner('pose-camera');
    _seen.dispose();
    super.dispose();
  }

  void _created(int id) {
    if (!mounted) return;
    _channel = MethodChannel('${kPoseCameraView}_$id')
      ..setMethodCallHandler(_onCall);
    // Asked for from here, so an answer cannot arrive before the handler.
    _call('start', _front);
  }

  Future<void> _call(String method, bool front) async {
    try {
      await _channel?.invokeMethod<void>(method, {'front': front});
    } catch (e) {
      debugPrint('[pose] $method failed: $e');
      if (mounted) setState(() => _problem = 'failed');
    }
  }

  Future<Object?> _onCall(MethodCall call) async {
    if (!mounted) return null;
    switch (call.method) {
      case 'body':
        final raw = call.arguments;
        final at = _clock.elapsedMilliseconds;
        final body = _steady.add(bodyFrom(raw), at);
        final shape = raw is Map ? raw['shape'] : null;
        _seen.value = SeenBody(
            body, shape is num && shape > 0 ? shape.toDouble() : null,
            mirrored: _front);
        widget.onBody(body, at);
      case 'problem':
        _seen.value = null;
        setState(() => _problem = '${call.arguments}');
    }
    return null;
  }

  Widget _round(BuildContext c, IconData icon, String label, VoidCallback tap) {
    final p = P.of(c);
    return Pressable(
      semanticLabel: label,
      onTap: tap,
      child: Container(
        width: S.tap,
        height: S.tap,
        decoration: BoxDecoration(color: p.card, shape: BoxShape.circle),
        child: Icon(icon, size: 20, color: p.ink),
      ),
    );
  }

  Widget _failed(BuildContext c, AppLocalizations? l) {
    final denied = _problem == 'denied';
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(S.x5),
        child: StatusCard(
          denied
              ? (l?.scanBarcodeNoAccessTitle ?? 'No camera access')
              : (l?.scanBarcodeCameraFailedTitle ?? 'The camera did not start'),
          denied
              ? (l?.poseNoAccessBody ??
                  'To check your position, allow the camera in Settings.')
              : (l?.poseCameraFailedBody ??
                  'Close other apps that use the camera, then try again.'),
          fix: denied
              ? (l?.activityLiveOpenSettings ?? 'Open Settings')
              : (l?.homeTryAgain ?? 'Try again'),
          icon: LucideIcons.cameraOff,
          onFix: () async {
            if (denied) {
              Navigator.of(c).pop();
              await Geolocator.openAppSettings();
            } else {
              // A new view asks for the camera again.
              setState(() => _problem = null);
            }
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext c) {
    final p = P.of(c);
    final l = AppLocalizations.of(c);
    return Scaffold(
      backgroundColor: p.bg,
      body: Stack(fit: StackFit.expand, children: [
        if (_problem != null)
          _failed(c, l)
        else if (poseCameraSupported) ...[
          if (defaultTargetPlatform == TargetPlatform.android)
            AndroidView(
              viewType: kPoseCameraView,
              onPlatformViewCreated: _created,
            )
          else
            UiKitView(
              viewType: kPoseCameraView,
              onPlatformViewCreated: _created,
            ),
          IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: BodyOutlinePainter(
                  _seen,
                  line: p.card,
                  joint: widget.right ? C.green : C.orange,
                ),
              ),
            ),
          ),
        ],
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(S.x4),
            child: Column(children: [
              Row(children: [
                _round(c, LucideIcons.x, l?.scanBarcodeClose ?? 'Close',
                    () => Navigator.of(c).pop()),
                const Spacer(),
                if (_problem == null) ...[
                  _round(
                      c,
                      _aloud ? LucideIcons.volume2 : LucideIcons.volumeX,
                      _aloud
                          ? (l?.poseVoiceOff ?? 'Stop saying it aloud')
                          : (l?.poseVoiceOn ?? 'Say it aloud'), () {
                    setState(() => _aloud = !_aloud);
                    Prefs.setBool(Prefs.poseVoice, _aloud);
                    widget.onAloud(_aloud);
                  }),
                  const SizedBox(width: S.x2),
                  _round(c, LucideIcons.switchCamera,
                      l?.poseFlip ?? 'Switch camera', () {
                    _front = !_front;
                    _seen.value = null;
                    _steady.reset();
                    _call('flip', _front);
                  }),
                ],
              ]),
              // Scrolls rather than overflows with very large text.
              Expanded(
                child: _problem != null
                    ? const SizedBox()
                    : Align(
                        alignment: Alignment.bottomCenter,
                        child: SingleChildScrollView(child: widget.bottom),
                      ),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// Lines between the joints, laid over the picture the way the picture fills
/// the screen. A joint that was not seen is left out, never guessed.
class BodyOutlinePainter extends CustomPainter implements GuideDecoration {
  final ValueListenable<SeenBody?> seen;
  final Color line, joint;
  BodyOutlinePainter(this.seen, {required this.line, required this.joint})
      : super(repaint: seen);

  static const _bones = [
    (Joint.shoulderL, Joint.shoulderR),
    (Joint.shoulderL, Joint.elbowL),
    (Joint.elbowL, Joint.wristL),
    (Joint.shoulderR, Joint.elbowR),
    (Joint.elbowR, Joint.wristR),
    (Joint.shoulderL, Joint.hipL),
    (Joint.shoulderR, Joint.hipR),
    (Joint.hipL, Joint.hipR),
    (Joint.hipL, Joint.kneeL),
    (Joint.kneeL, Joint.ankleL),
    (Joint.hipR, Joint.kneeR),
    (Joint.kneeR, Joint.ankleR),
  ];

  /// Where [j] is on a screen of [size]: the picture covers it and is cut off
  /// evenly on both sides, as `resizeAspectFill` does.
  static Offset place(JointAt j, double shape, Size size,
      {required bool mirrored}) {
    final tall = math.max(size.height, size.width / shape);
    final wide = tall * shape;
    final x = mirrored ? shape - j.x : j.x;
    return Offset(x * tall - (wide - size.width) / 2,
        j.y * tall - (tall - size.height) / 2);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = seen.value;
    final body = s?.body;
    final shape = s?.shape;
    if (s == null || body == null || shape == null || size.isEmpty) return;
    final at = {
      for (final e in body.entries)
        e.key: place(e.value, shape, size, mirrored: s.mirrored),
    };
    final bone = Paint()
      ..color = line.withValues(alpha: .85)
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    for (final (a, b) in _bones) {
      final (from, to) = (at[a], at[b]);
      if (from != null && to != null) canvas.drawLine(from, to, bone);
    }
    final dot = Paint()..color = joint;
    for (final o in at.values) {
      canvas.drawCircle(o, 6, dot);
    }
  }

  @override
  bool shouldRepaint(BodyOutlinePainter old) =>
      old.seen != seen || old.line != line || old.joint != joint;
}
