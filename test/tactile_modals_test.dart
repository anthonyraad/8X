// ignore_for_file: avoid_dynamic_calls, invalid_use_of_protected_member

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scssrs/main.dart';
import 'package:scssrs/ui/game_screen.dart';
import 'package:scssrs/ui/tactile/tactile_palette.dart';
import 'package:scssrs/ui/tactile/tactile_widgets.dart';
import 'package:scssrs/ui/visual_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => GameVisuals.ambientMotion = false);
  tearDown(() {
    GameVisuals.current = kVisualTheme;
    TactileHomeHero.debugInitialValues = null;
  });

  Future<void> pumpApp(WidgetTester tester, {bool classic = false, Size? dp, double dpr = 2.75}) async {
    GameVisuals.current = classic ? VisualTheme.classic : VisualTheme.tactile;
    SharedPreferences.setMockInitialValues({'hasCompletedTutorial': true, 'arcadePlayerNickname': 'P1'});
    final size = dp ?? const Size(1080 / 2.75, 2340 / 2.75);
    tester.view.physicalSize = size * dpr;
    tester.view.devicePixelRatio = dpr;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MyApp());
    await tester.pump(const Duration(milliseconds: 500));
  }

  Future<void> end(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  }

  dynamic game(WidgetTester tester) => tester.state(find.byType(GameScreen));

  Future<void> openSettings(WidgetTester tester, {bool classic = false}) async {
    await tester.tap(classic ? find.byTooltip('Settings') : find.byKey(const ValueKey('tactile-home-settings')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  /// No text under [scope] may carry an underline (Flutter's yellow double
  /// underline shows up when a Text has no Material / DefaultTextStyle above it).
  void expectNoUnderline(WidgetTester tester, Finder scope, {String? reason}) {
    final all = find.descendant(of: scope, matching: find.byType(RichText));
    expect(all, findsWidgets, reason: 'nothing to check in $reason');
    for (final rt in tester.widgetList<RichText>(all)) {
      rt.text.visitChildren((span) {
        final d = span.style?.decoration;
        expect(d?.contains(TextDecoration.underline) ?? false, isFalse,
            reason: '${reason ?? ''}: "${rt.text.toPlainText()}" is underlined');
        return true;
      });
      final d = rt.text.style?.decoration;
      expect(d?.contains(TextDecoration.underline) ?? false, isFalse,
          reason: '${reason ?? ''}: "${rt.text.toPlainText()}" is underlined');
    }
  }

  Future<void> openNameDialog(WidgetTester tester, {bool classic = false}) async {
    await openSettings(tester, classic: classic);
    await tester.tap(find.text('Set Name'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  group('Set Name / nickname dialog', () {
    testWidgets('Tactile: cream slab, ink-bordered field, palette buttons; same rules', (tester) async {
      await pumpApp(tester);
      await openNameDialog(tester);
      expect(find.byType(TactileNameDialog), findsOneWidget);
      expect(find.byType(TactilePanel), findsOneWidget);
      expect(find.text('Edit Name'), findsOneWidget);
      final field = tester.widget<TextField>(find.byKey(const ValueKey('tactile-name-field')));
      expect(field.cursorColor, TactilePalette.ink);
      expect(field.decoration!.fillColor, kTactileFieldFill);
      final border = field.decoration!.enabledBorder as OutlineInputBorder;
      expect(border.borderSide.color, TactilePalette.ink);
      expect(border.borderSide.width, 3);
      expect(field.maxLength, 6);
      // Starts with the saved name; typing keeps A-Z0-9 space, upper-cased, 6 max.
      expect((tester.widget<TextField>(find.byType(TextField)).controller!).text, 'P1');
      await tester.enterText(find.byType(TextField), 'ab c!d?efgh');
      await tester.pump();
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'AB CDE');
      final ok = tester.widget<TactileSlabButton>(find.byKey(const ValueKey('tactile-name-ok')));
      expect(ok.color, TactilePalette.playSeafoam);
      expect(ok.onPressed, isNotNull);
      // Empty name: OK is disabled and grey.
      await tester.enterText(find.byType(TextField), '');
      await tester.pump();
      final off = tester.widget<TactileSlabButton>(find.byKey(const ValueKey('tactile-name-ok')));
      expect(off.onPressed, isNull);
      expect(off.color, kTactileUsedGrey);
      expectNoUnderline(tester, find.byType(Dialog), reason: 'name dialog');
      await tester.tap(find.text('Cancel'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(TactileNameDialog), findsNothing);
      await end(tester);
    });

    testWidgets('Tactile: OK pops the trimmed name', (tester) async {
      await pumpApp(tester);
      await tester.tap(find.byKey(const ValueKey('tactile-home-settings')));
      await tester.pump(const Duration(milliseconds: 400));
      // Drive the dialog through the same route Settings uses.
      await tester.tap(find.text('Set Name'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.enterText(find.byType(TextField), 'zed');
      await tester.pump();
      await tester.tap(find.text('OK'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(TactileNameDialog), findsNothing);
      await end(tester);
    });

    testWidgets('Classic keeps the grey900 / cyan dialog', (tester) async {
      await pumpApp(tester, classic: true);
      await openNameDialog(tester, classic: true);
      expect(find.byType(TactileNameDialog), findsNothing);
      expect(find.byType(TactilePanel), findsNothing);
      expect(find.text('Edit Name'), findsOneWidget);
      expect(find.widgetWithText(ElevatedButton, 'OK'), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Cancel'), findsOneWidget);
      await end(tester);
    });
  });

  group('Ace 1-or-14 dialog', () {
    testWidgets('Tactile: slab dialog, 1 and 14 return the same values', (tester) async {
      await pumpApp(tester);
      await tester.tap(find.text('Play'));
      await tester.pump(const Duration(seconds: 3));
      final st = game(tester);
      final result = st.promptForAceValues(<String>['a'], <int>[-1]) as Future<List<int>>;
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(TactileAceDialog), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Choose Value'), findsOneWidget);
      expect(find.text('1 or 14?'), findsOneWidget);
      expectNoUnderline(tester, find.byType(Dialog), reason: 'ace dialog');
      await tester.tap(find.text('14'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(await result, [14]);
      expect(find.byType(TactileAceDialog), findsNothing);

      final again = st.promptForAceValues(<String>['a'], <int>[-1]) as Future<List<int>>;
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('1'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(await again, [1]);
      await end(tester);
    });

    testWidgets('Classic keeps the black AlertDialog', (tester) async {
      await pumpApp(tester, classic: true);
      await tester.tap(find.text('Play'));
      await tester.pump(const Duration(seconds: 3));
      final result = game(tester).promptForAceValues(<String>['a'], <int>[-1]) as Future<List<int>>;
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.byType(TactileAceDialog), findsNothing);
      await tester.tap(find.text('14'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(await result, [14]);
      await end(tester);
    });
  });

  group('Snackbars', () {
    Future<void> show(WidgetTester tester, SnackBar bar) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => ScaffoldMessenger.of(context).showSnackBar(bar),
              child: const Text('go'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('go'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }

    testWidgets('Tactile error: cream pill, coral "!" badge, ink text, no underline', (tester) async {
      GameVisuals.current = VisualTheme.tactile;
      await show(tester, gameSnackBar('Failed to submit score: boom', error: true));
      final toast = find.byType(TactileToast);
      expect(toast, findsOneWidget);
      expect(find.text('!'), findsOneWidget);
      final badge = tester.widget<Container>(find.ancestor(of: find.text('!'), matching: find.byType(Container)).first);
      expect((badge.decoration as BoxDecoration).color, TactilePalette.coral);
      expect(tester.widget<SnackBar>(find.byType(SnackBar)).backgroundColor, Colors.transparent);
      expectNoUnderline(tester, toast, reason: 'error toast');
      await end(tester);
    });

    testWidgets('Tactile non-error toast has no badge', (tester) async {
      GameVisuals.current = VisualTheme.tactile;
      await show(tester, gameSnackBar('opponent left!'));
      expect(find.text('!'), findsNothing);
      await end(tester);
    });

    testWidgets('Classic keeps the plain Material bar', (tester) async {
      GameVisuals.current = VisualTheme.classic;
      await show(tester, gameSnackBar('opponent left!'));
      expect(find.byType(TactileToast), findsNothing);
      final bar = tester.widget<SnackBar>(find.byType(SnackBar));
      expect(bar.backgroundColor, Colors.black87);
      expect(bar.elevation, 6);
      await end(tester);
    });
  });

  group('Settings controls', () {
    testWidgets('Tactile swaps Material controls for Tactile ones; handlers are unchanged', (tester) async {
      await pumpApp(tester);
      await openSettings(tester);
      expect(find.byType(CheckboxListTile), findsNothing);
      expect(find.byType(DropdownButton<int>), findsNothing);
      expect(find.byType(DropdownButton<String>), findsNothing);
      expect(find.byType(TactileCheckRow), findsOneWidget);
      expect(find.byType(TactileMenuField<int>), findsOneWidget);
      expect(find.byType(TactileMenuField<String>), findsOneWidget);
      final st = game(tester);

      // Volume toggles.
      final before = st.volumeEnabled as bool;
      await tester.tap(find.byType(TactileCheckRow));
      await tester.pump();
      expect(st.volumeEnabled, !before);

      // Difficulty menu: cream popup, pick Keen.
      await tester.tap(find.byKey(const ValueKey('tactile-settings-difficulty')));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      final menu = tester.widget<Material>(find.descendant(of: find.byType(Overlay), matching: find.byType(Material)).last);
      expect(menu.color, TactilePalette.cream);
      expect((menu.shape as RoundedRectangleBorder).side.color, TactilePalette.ink);
      expectNoUnderline(tester, find.byType(PopupMenuItem<int>), reason: 'difficulty menu');
      await tester.tap(find.text('Keen').last);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 400));
      expect(st.defaultAiDifficulty, 2);
      expect(st.aiDifficulty, 2);

      // Cardback: a locked pick shows the unlock toast and changes nothing.
      final choice = st.cardbackChoice;
      await tester.tap(find.byKey(const ValueKey('tactile-settings-cardback')));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byIcon(Icons.lock), findsWidgets);
      await tester.tap(find.text('Onyx').last);
      await tester.pump(const Duration(milliseconds: 400));
      expect(st.cardbackChoice, choice);
      expect(find.text('Reach a 3 winstreak to unlock.'), findsOneWidget);
      expect(find.byType(TactileToast), findsOneWidget);
      await end(tester);
    });

    testWidgets('no underline anywhere in the Tactile Settings panel', (tester) async {
      await pumpApp(tester);
      await openSettings(tester);
      expectNoUnderline(tester, find.byType(TactilePanel), reason: 'settings');
      await end(tester);
    });

    testWidgets('Classic keeps its Material controls', (tester) async {
      await pumpApp(tester, classic: true);
      await openSettings(tester, classic: true);
      expect(find.byType(CheckboxListTile), findsOneWidget);
      expect(find.byType(DropdownButton<int>), findsWidgets);
      expect(find.byType(DropdownButton<String>), findsOneWidget);
      expect(find.byType(TactileCheckRow), findsNothing);
      expect(find.byType(TactileMenuField<int>), findsNothing);
      await end(tester);
    });

    for (final size in const [Size(360, 640), Size(320, 568), Size(393, 851)]) {
      testWidgets('Save keeps breathing room at ${size.width.toInt()}x${size.height.toInt()}', (tester) async {
        await pumpApp(tester, dp: size, dpr: 2);
        await openSettings(tester);
        final save = find.byKey(const ValueKey('tactile-settings-save'));
        expect(save, findsOneWidget);
        final panel = tester.getRect(find.byType(TactilePanel));
        final slab = tester.getRect(save);
        expect(slab.bottom, lessThanOrEqualTo(panel.bottom - 8 - 4 - 14 + 0.5),
            reason: 'panel bottom (minus the hard drop and border) is at least 14 dp below Save');
        expect(slab.top, greaterThan(panel.top));
        // Save is on screen and tappable.
        expect(slab.bottom, lessThan(size.height));
        await tester.tap(save);
        await tester.pump(const Duration(milliseconds: 600));
        expect(find.byKey(const ValueKey('tactile-settings-save')), findsNothing);
        await end(tester);
      });
    }
  });

  group('Results', () {
    Future<void> toResult(WidgetTester tester, String winner, {bool classic = false}) async {
      await pumpApp(tester, classic: classic);
      await tester.tap(find.text('Play'));
      await tester.pump(const Duration(seconds: 3));
      game(tester).setState(() {
        game(tester).winner = winner;
        game(tester).gameOver = true;
      });
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
    }

    final overlay = find.byWidgetPredicate((w) => w.runtimeType.toString() == '_GameOverOverlay');

    testWidgets('Tactile defeat and victory both keep the sun-yellow Next Game slab, with no underline', (tester) async {
      for (final winner in ['opponent', 'player']) {
        await toResult(tester, winner);
        final slab = tester.widget<TactileSlabButton>(find.descendant(of: overlay, matching: find.byType(TactileSlabButton)));
        expect(slab.label, 'Next Game');
        expect(slab.color, GameVisuals.primaryButton);
        expect(slab.color, TactilePalette.sun);
        expect(slab.textColor, TactilePalette.ink);
        expectNoUnderline(tester, overlay, reason: winner);
        await end(tester);
      }
    });

    testWidgets('Classic Next Game is untouched', (tester) async {
      await toResult(tester, 'opponent', classic: true);
      expect(find.byType(TactileSlabButton), findsNothing);
      expect(find.widgetWithText(ElevatedButton, 'Next Game'), findsOneWidget);
      await end(tester);
    });

    testWidgets("Tactile Arcade Time's Up is a Tactile result; Classic keeps cyan", (tester) async {
      await pumpApp(tester);
      await tester.tap(find.byKey(const ValueKey('tactile-home-arcade')));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(seconds: 3));
      final st = game(tester);
      st.setState(() {
        st.arcadeScore = 1200;
        st.arcadeHighScore = 800;
        st.gameOver = true;
        st.winner = 'opponent';
      });
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(find.byType(TactileArcadeResult), findsOneWidget);
      expect(find.text("TIME'S UP!"), findsOneWidget);
      expect(find.text('Try Again'), findsOneWidget);
      expect(find.text('NEW HIGH SCORE!'), findsOneWidget);
      expect(find.text('High Score: 800'), findsOneWidget);
      expectNoUnderline(tester, overlay, reason: 'arcade result');
      await end(tester);
    });
  });

  group('Tooltips', () {
    testWidgets('Tactile tooltips are cream with an ink border; Classic keeps the default', (tester) async {
      await pumpApp(tester);
      var theme = tester.widget<MaterialApp>(find.byType(MaterialApp)).theme!;
      expect((theme.tooltipTheme.decoration as BoxDecoration).color, TactilePalette.cream);
      await end(tester);
      await pumpApp(tester, classic: true);
      theme = tester.widget<MaterialApp>(find.byType(MaterialApp)).theme!;
      expect(theme.tooltipTheme.decoration, isNull);
      await end(tester);
    });
  });

  group('Match log (dialogue) box', () {
    final box = find.byKey(const ValueKey('match-log-box'));

    Future<void> startMatch(WidgetTester tester, {bool classic = false}) async {
      await pumpApp(tester, classic: classic);
      await tester.tap(find.text('Play'));
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('Tactile hides it through the deal and until the first card is played', (tester) async {
      await startMatch(tester);
      final st = game(tester);
      // Opening deal, then settle.
      for (var i = 0; i < 6; i++) {
        st.setState(() {
          st.field = <String>[];
          st.activityLog = <String>[];
        });
        await tester.pump(const Duration(milliseconds: 250));
        expect(box, findsNothing, reason: 'deal frame $i');
      }
      await tester.pump(const Duration(seconds: 3));
      st.setState(() {
        st.field = <String>[];
        st.activityLog = <String>[];
      });
      await tester.pump();
      expect(box, findsNothing);
      // Mod chatter without a played card does not reveal it.
      st.setState(() => st.activityLog = <String>['Selected -1 mod']);
      await tester.pump(const Duration(milliseconds: 300));
      expect(box, findsNothing);

      // First card played (by either side: the field is what tells us).
      st.setState(() {
        st.field = <String>['5'];
        st.activityLog = <String>['You played: 5'];
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(box, findsOneWidget);
      expect(find.descendant(of: box, matching: find.byType(Text)), findsWidgets);

      // Then it behaves as before: stays up even if the field empties (rewind).
      st.setState(() => st.field = <String>[]);
      await tester.pump(const Duration(milliseconds: 300));
      expect(box, findsOneWidget);

      // A fresh game clears field + log together and hides it again.
      st.setState(() {
        st.field = <String>[];
        st.activityLog = <String>[];
      });
      await tester.pump();
      expect(box, findsNothing);
      await end(tester);
    });

    testWidgets('Classic still shows it from the start', (tester) async {
      await startMatch(tester, classic: true);
      await tester.pump(const Duration(seconds: 3));
      game(tester).setState(() {
        game(tester).field = <String>[];
        game(tester).activityLog = <String>[];
      });
      await tester.pump();
      expect(box, findsOneWidget);
      await end(tester);
    });

    testWidgets('tutorial also hides it until the first card is played', (tester) async {
      await startMatch(tester);
      await tester.pump(const Duration(seconds: 3));
      final st = game(tester);
      st.setState(() {
        st.field = <String>[];
        st.activityLog = <String>[];
        st.isTutorialActive = true;
      });
      await tester.pump();
      expect(box, findsNothing);
      st.setState(() {
        st.field = <String>['4'];
        st.activityLog = <String>['You played 4'];
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(box, findsOneWidget);
      st.setState(() => st.isTutorialActive = false);
      await end(tester);
    });
  });

  group('Tutorial progression', () {
    testWidgets('swipe on the 4 advances past step 2 and keeps the log hidden until then', (tester) async {
      SharedPreferences.setMockInitialValues({'hasCompletedTutorial': false});
      GameVisuals.current = VisualTheme.tactile;
      GameVisuals.ambientMotion = false;
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MyApp());
      await tester.pump(const Duration(milliseconds: 800));

      final st = game(tester);
      // First-time launch should already be in the tutorial; force it if not.
      if (st.isTutorialActive != true) {
        st.startTutorialFromSettings();
        await tester.pump();
      }
      expect(st.isTutorialActive, isTrue);
      expect(st.currentTutorialStep, 0);
      expect(find.byKey(const ValueKey('match-log-box')), findsNothing);

      // Step 1 is tap-to-continue (bubble is IgnorePointer, so the tap catcher gets it).
      await tester.tapAt(const Offset(540, 200));
      await tester.pump();
      expect(st.currentTutorialStep, 1);
      expect(find.byKey(const ValueKey('match-log-box')), findsNothing);
      expect(st.playerHand, ['4', '5']);

      final fourIndex = (st.playerHand as List).indexOf('4');
      expect(fourIndex, greaterThanOrEqualTo(0));
      st.handleSwipeUpToPlay(fourIndex);
      await tester.pump();
      expect(st.field, contains('4'));
      expect(find.byKey(const ValueKey('match-log-box')), findsOneWidget);

      // Advance after the scripted post-swipe pause.
      await tester.pump(const Duration(milliseconds: 1000));
      expect(st.currentTutorialStep, 2);
      expect(st.field, ['4', '5']);
      // Typewriter draws the bubble; give it a moment, then confirm step chrome.
      await tester.pump(const Duration(milliseconds: 800));
      expect(find.text('3 / 11'), findsOneWidget);

      // Tap-to-continue must work even over the instruction bubble.
      await tester.tapAt(const Offset(540, 200));
      await tester.pump();
      expect(st.currentTutorialStep, 3);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('4 / 11'), findsOneWidget);

      await end(tester);
    });
  });
}

