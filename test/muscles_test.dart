// The body to tap: a man or a woman, every muscle can be reached, and what is
// recommended exists in the catalogue.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:openstrap_edge/state/prefs.dart';
import 'package:openstrap_edge/ui2/activity/catalogue.dart';
import 'package:openstrap_edge/ui2/activity/muscles.dart';
import 'package:openstrap_edge/ui2/screens/muscles.dart';
import 'package:openstrap_edge/ui2/ui2.dart';

Future<void> _pump(WidgetTester t, {double text = 1}) async {
  t.view.physicalSize = const Size(390 * 3, 844 * 3);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.light),
      builder: (c, child) => MediaQuery(
          data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(text)),
          child: child!),
      home: const MusclesScreen()));
  await t.pump();
}

/// A point inside [m], in the drawing's own units.
Offset _in(BodyChart chart, Muscle m) {
  final r = chart.muscles[m]!.getBounds();
  for (var y = r.top + 1; y < r.bottom; y += 2) {
    for (var x = r.right - 1; x > r.left; x -= 2) {
      final at = Offset(x, y);
      if (chart.at(at, slack: 0) == m) return at;
    }
  }
  fail('$m cannot be tapped');
}

BodyFigure _shown(WidgetTester t) =>
    t.widget<BodyFigure>(find.byType(BodyFigure).last);

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs.reload();
  });

  test('every exercise is in the catalogue, once per muscle', () {
    for (final m in Muscle.values) {
      expect(m.exercises.length, greaterThanOrEqualTo(3), reason: '$m');
      expect(m.exercises.toSet().length, m.exercises.length, reason: '$m');
      for (final e in m.exercises) {
        expect(exerciseByKey(e), isNotNull, reason: '$m: $e');
      }
    }
  });

  test('every muscle is on both bodies, inside the drawing', () {
    for (final woman in [true, false]) {
      final seen = <Muscle>{};
      for (final back in [true, false]) {
        final chart = BodyChart(woman: woman, back: back);
        for (final m in chart.muscles.keys) {
          final at = _in(chart, m);
          expect(chart.at(Offset(-at.dx, at.dy)), m); // the other side too
          seen.add(m);
        }
        expect(chart.at(const Offset(75, 380)), isNull);
      }
      expect(seen, Muscle.values.toSet());
    }
  });

  testWidgets('the body is chosen first, kept, and can be changed',
      (t) async {
    await _pump(t);
    expect(find.byType(BodyFigure), findsNWidgets(2));
    await t.tap(find.text('Female'));
    await t.pumpAndSettle();
    expect(_shown(t).woman, isTrue);
    expect(Prefs.getString(Prefs.muscleBody, ''), 'female');

    await t.pumpWidget(const SizedBox());
    await _pump(t);
    expect(_shown(t).woman, isTrue);
    await t.tap(find.text('Male'));
    await t.pumpAndSettle();
    expect(_shown(t).woman, isFalse);
    expect(Prefs.getString(Prefs.muscleBody, ''), 'male');
    await t.tap(find.text('Back'));
    await t.pumpAndSettle();
    expect(_shown(t).back, isTrue);
    expect(t.takeException(), isNull);
  });

  for (final woman in [true, false]) {
    testWidgets('a tap names the muscle and its exercises (woman: $woman)',
        (t) async {
      await Prefs.setString(Prefs.muscleBody, woman ? 'female' : 'male');
      await _pump(t);
      for (final back in [false, true]) {
        await t.tap(find.text(back ? 'Back' : 'Front'));
        await t.pumpAndSettle();
        final chart = BodyChart(woman: woman, back: back);
        final box = t.getRect(find.byType(BodyFigure));
        final (scale, zero) = BodyFigure.fit(box.size);
        for (final m in chart.muscles.keys) {
          await t.tapAt(box.topLeft + zero + _in(chart, m) * scale);
          for (var i = 0; i < 8; i++) {
            await t.pump(const Duration(milliseconds: 100));
          }
          expect(find.text(m.latin), findsOneWidget, reason: '$m');
          expect(find.text(m.does(null)), findsOneWidget);
          expect(find.text(exerciseByKey(m.exercises.first)!.labelFor('en')),
              findsOneWidget);
          await t.tapAt(const Offset(20, 20));
          for (var i = 0; i < 8; i++) {
            await t.pump(const Duration(milliseconds: 100));
          }
          expect(find.text(m.latin), findsNothing);
        }
      }
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('an exercise opens its picture; large text fits; the muscles '
      'are buttons to a screen reader', (t) async {
    final handle = t.ensureSemantics();
    await Prefs.setString(Prefs.muscleBody, 'male');
    await _pump(t, text: 2);
    expect(find.semantics.byLabel('Chest'), findsOne);
    final chart = BodyChart(woman: false, back: false);
    final box = t.getRect(find.byType(BodyFigure));
    final (scale, zero) = BodyFigure.fit(box.size);
    await t.tapAt(
        box.topLeft + zero + _in(chart, Muscle.chest) * scale);
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    final first = find
        .text(exerciseByKey(Muscle.chest.exercises.first)!.labelFor('en'));
    await t.ensureVisible(first);
    await t.pump();
    await t.tap(first);
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(t.takeException(), isNull);
    handle.dispose();
  });
}
