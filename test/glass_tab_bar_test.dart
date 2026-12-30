// The shell uses the iPhone's own Liquid Glass bar from iOS 26, and its drawn
// bar everywhere else.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/ui2/app_shell.dart';
import 'package:openstrap_edge/ui2/glass_tab_bar.dart';
import 'package:openstrap_edge/ui2/theme.dart';

void main() {
  tearDown(() => debugLiquidGlass = null);

  test('glass from iOS 26 on', () {
    expect(liquidGlassFrom('Version 18.6.2 (Build 22G100)'), isFalse);
    expect(liquidGlassFrom('Version 26.0 (Build 23A341)'), isTrue);
    expect(liquidGlassFrom('Version 27.1 (Build 24B80)'), isTrue);
    expect(liquidGlassFrom(''), isFalse);
  });

  Widget shell() => MaterialApp(
        theme: buildTheme(Brightness.light),
        home: AppShell(
          // The tab's own context: the shell's sits above the Scaffold.
          builder: (_, d) => Builder(
            builder: (c) => Text('body ${d.name} '
                '${MediaQuery.paddingOf(c).bottom.round()}'),
          ),
        ),
      );

  testWidgets('without glass the drawn bar stays', (t) async {
    await t.pumpWidget(shell());
    expect(find.byType(GlassTabBar), findsNothing);
    expect(find.text('body today 0'), findsOneWidget);
  });

  testWidgets('the companion stands above the bar on every tab', (t) async {
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.light),
      home: AppShell(
        companion: const SizedBox.square(key: ValueKey('buddy'), dimension: 56),
        builder: (_, d) => Text('body ${d.name}'),
      ),
    ));
    final buddy = find.byKey(const ValueKey('buddy'));
    final at = t.getRect(buddy);
    expect(at.right, 800 - S.x2);
    for (final tab in ['Sleep', 'Activity', 'Health', 'Today']) {
      expect(at.bottom, lessThan(t.getRect(find.text(tab)).top));
      await t.tap(find.text(tab));
      await t.pump();
      expect(t.getRect(buddy), at, reason: tab);
    }
  });

  testWidgets('with glass the screen runs under the bar and taps switch tabs',
      (t) async {
    debugLiquidGlass = true;
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    int? id;
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform_views, (m) async {
      if (m.method == 'create') id = (m.arguments as Map)['id'] as int;
      return null;
    });
    final sent = <Map<Object?, Object?>>[];
    try {
      await t.pumpWidget(shell());
      await t.pump();
      expect(id, isNotNull);
      final channel = MethodChannel('${GlassTabBar.viewType}_$id');
      messenger.setMockMethodCallHandler(channel, (m) async {
        sent.add(m.arguments as Map<Object?, Object?>);
        return null;
      });
      expect(find.text('body today 70'), findsOneWidget,
          reason: 'lists get the bar height as bottom padding');
      await messenger.handlePlatformMessage(
          channel.name,
          const StandardMethodCodec()
              .encodeMethodCall(const MethodCall('select', 1)),
          (_) {});
      await t.pump();
      expect(find.text('body sleep 70'), findsOneWidget);
      expect(sent.last['selected'], 1);
    } finally {
      debugDefaultTargetPlatformOverride = null;
      messenger.setMockMethodCallHandler(SystemChannels.platform_views, null);
    }
  });
}
