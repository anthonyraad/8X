import 'dart:async';

import 'package:scssrs/ui/trials.dart';

/// Keep TEMP playtest flags from poisoning the suite while they stay on for
/// local app playtesting.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  debugDisablePlaytestFlags = true;
  await testMain();
}
