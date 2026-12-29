// The iPhone's own Liquid Glass tab bar (iOS 26 and later), hosted as a native
// view: ios/Runner/GlassTabBar.swift. Everywhere else the shell draws its bar.
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Tests only: stands in for [liquidGlassFrom]'s answer about this device.
@visibleForTesting
bool? debugLiquidGlass;

final bool _deviceHasGlass =
    Platform.isIOS && liquidGlassFrom(Platform.operatingSystemVersion);

/// Whether this iPhone draws system bars as Liquid Glass.
bool get hasLiquidGlass => debugLiquidGlass ?? _deviceHasGlass;

/// [version] as iOS reports it, "Version 26.1 (Build 23B85)".
bool liquidGlassFrom(String version) {
  final major = RegExp(r'(\d+)').firstMatch(version)?.group(1);
  return major != null && int.parse(major) >= 26;
}

@immutable
class GlassTab {
  /// SF Symbols name; the selected tab uses its `.fill` form.
  final String symbol;
  final String label;

  /// What is waiting on this tab, spoken after [label]; null draws no dot.
  final String? waiting;

  const GlassTab({required this.symbol, required this.label, this.waiting});

  Map<String, Object?> toMap() =>
      {'symbol': symbol, 'label': label, 'waiting': waiting};
}

class GlassTabBar extends StatefulWidget {
  static const viewType = 'pulseband/glass_tab_bar';

  final List<GlassTab> tabs;
  final int selected;
  final Color tint;
  final bool dark;
  final ValueChanged<int> onTap;

  const GlassTabBar(
      {super.key,
      required this.tabs,
      required this.selected,
      required this.tint,
      required this.dark,
      required this.onTap});

  @override
  State<GlassTabBar> createState() => _GlassTabBarState();
}

class _GlassTabBarState extends State<GlassTabBar> {
  MethodChannel? _channel;
  Map<String, Object?>? _sent;

  Map<String, Object?> get _args => {
        'tabs': [for (final t in widget.tabs) t.toMap()],
        'selected': widget.selected,
        'tint': widget.tint.toARGB32(),
        'dark': widget.dark,
      };

  void _created(int id) {
    final channel = MethodChannel('${GlassTabBar.viewType}_$id');
    channel.setMethodCallHandler((call) async {
      if (call.method == 'select' && mounted) {
        widget.onTap(call.arguments as int);
      }
    });
    _channel = channel;
    _push(); // whatever changed while the native view was being made
  }

  void _push() {
    final channel = _channel;
    final args = _args;
    if (channel == null || _same(args, _sent)) return;
    _sent = args;
    channel.invokeMethod<void>('update', args).catchError(
        (Object e) => debugPrint('[glass] tab bar update failed: $e'));
  }

  static bool _same(Map<String, Object?> a, Map<String, Object?>? b) =>
      b != null && a.toString() == b.toString();

  @override
  void didUpdateWidget(GlassTabBar old) {
    super.didUpdateWidget(old);
    _push();
  }

  @override
  void dispose() {
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext c) => SizedBox(
        // The system's own height: 83 above a home indicator.
        height: 49 + math.max(MediaQuery.viewPaddingOf(c).bottom, 21),
        child: UiKitView(
          viewType: GlassTabBar.viewType,
          creationParams: _args,
          creationParamsCodec: const StandardMessageCodec(),
          onPlatformViewCreated: _created,
          gestureRecognizers: const {
            Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
          },
        ),
      );
}
