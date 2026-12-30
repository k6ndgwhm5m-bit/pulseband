// The results of the body tests, on this phone only: which test, when, and the
// number. No joints and no picture.

import 'dart:convert';

import '../state/prefs.dart';
import 'body_test.dart';

class BodyTestResult {
  final DateTime at;
  final int value;
  const BodyTestResult(this.at, this.value);
}

abstract final class BodyTestLog {
  /// Kept per test, newest last.
  static const int keep = 100;

  static Map<String, dynamic> _all() {
    try {
      final raw = jsonDecode(Prefs.getString(Prefs.bodyTests, '{}'));
      return raw is Map<String, dynamic> ? raw : {};
    } on FormatException {
      return {};
    }
  }

  /// Oldest first. A row that cannot be read is left out.
  static List<BodyTestResult> of(BodyTest test) {
    final rows = _all()[test.name];
    if (rows is! List) return const [];
    return [
      for (final r in rows)
        if (r is List && r.length == 2 && r[0] is int && r[1] is int)
          BodyTestResult(
              DateTime.fromMillisecondsSinceEpoch((r[0] as int) * 1000),
              r[1] as int),
    ];
  }

  static void add(BodyTest test, int value, DateTime at) {
    final all = _all();
    final rows = [
      for (final r in of(test)) [r.at.millisecondsSinceEpoch ~/ 1000, r.value],
      [at.millisecondsSinceEpoch ~/ 1000, value],
    ];
    all[test.name] =
        rows.length > keep ? rows.sublist(rows.length - keep) : rows;
    Prefs.setString(Prefs.bodyTests, jsonEncode(all));
  }

  static int? best(BodyTest test) {
    int? top;
    for (final r in of(test)) {
      if (top == null || r.value > top) top = r.value;
    }
    return top;
  }
}
