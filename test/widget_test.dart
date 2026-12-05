// App smoke test. (The original Flutter counter template test no longer
// matched the app at f20a947; this checks the real home screen instead.)

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:scssrs/main.dart';
import 'package:scssrs/ui/visual_theme.dart';

void main() {
  testWidgets('App boots to the home screen with Play', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({'hasCompletedTutorial': true});
    GameVisuals.ambientMotion = false;
    await tester.pumpWidget(const MyApp());
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Play'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  });
}
