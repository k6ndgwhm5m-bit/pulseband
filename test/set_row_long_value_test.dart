import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:openstrap_edge/ui2/profile/profile.dart';
import 'package:openstrap_edge/ui2/ui2.dart';

void main() {
  // A date from last year carries its year. In German at 1.3x that value ran
  // off the row, but only in the first days of January.
  for (final scale in [1.0, 1.3]) {
    testWidgets('a long value stays inside its row at ${scale}x', (t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      const value = 'Donnerstag, 31. Dezember 2026';
      await t.pumpWidget(MaterialApp(
        theme: buildTheme(Brightness.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: SetRow(LucideIcons.calendar, C.blue, 'Datum',
                value: value, onTap: () {}),
          ),
        ),
      ));
      expect(t.takeException(), isNull);
      final row = t.getRect(find.byType(SetRow));
      final text = t.getRect(find.text(value));
      expect(text.right, lessThanOrEqualTo(row.right));
      expect(text.left,
          greaterThanOrEqualTo(t.getRect(find.text('Datum')).right));
    });
  }
}
