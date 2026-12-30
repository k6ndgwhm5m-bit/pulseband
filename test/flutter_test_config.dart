// Home starts short, with the rest behind "Show more". The tests here are about
// what is on Home, so they get all of it; home_short_test.dart covers the short
// one.
import 'dart:async';

import 'package:openstrap_edge/state/home_layout.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  HomeLayout.debugShowAll = true;
  await testMain();
}
