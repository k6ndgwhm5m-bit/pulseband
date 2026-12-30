// Whether Home shows everything, or only the rings, the steps and the live
// heart rate.
import 'package:flutter/foundation.dart';

import 'prefs.dart';

abstract final class HomeLayout {
  /// Tests of what is on Home set this (test/flutter_test_config.dart); null
  /// reads what the person chose, which starts as the short Home.
  @visibleForTesting
  static bool? debugShowAll;

  static bool get showAll =>
      debugShowAll ?? Prefs.getBool(Prefs.homeShowAll, false);

  static void setShowAll(bool on) {
    if (debugShowAll != null) debugShowAll = on;
    Prefs.setBool(Prefs.homeShowAll, on);
  }
}
