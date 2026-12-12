// ignore_for_file: avoid_dynamic_calls, invalid_use_of_protected_member

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scssrs/main.dart';
import 'package:scssrs/ui/game_screen.dart';
import 'package:scssrs/ui/tactile/tactile_cards.dart';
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

  group('modifier colours', () {
    const types = ['-1', '-3', '-0.5', '+3', '+5', '+1.5', '+11', '2x', 'rewind', 'mulligan', 'draw1'];

    test('the map is operation-based: purple for subtraction, mint for plus, and so on', () {
      expect(tactileModifierStyle('-1').color, TactilePalette.lavender);
      expect(tactileModifierStyle('-3').color, TactilePalette.lavender);
      expect(tactileModifierStyle('-0.5').color, TactilePalette.lavender);
      expect(tactileModifierStyle('+3').color, TactilePalette.mint);
      expect(tactileModifierStyle('+5').color, TactilePalette.mint);
      expect(tactileModifierStyle('+1.5').color, TactilePalette.mint);
      expect(tactileModifierStyle('+11').color, TactilePalette.mint);
      expect(tactileModifierStyle('2x').color, TactilePalette.orange);
      expect(tactileModifierStyle('rewind').color, TactilePalette.sky);
      expect(tactileModifierStyle('mulligan').color, TactilePalette.coral);
      expect(tactileModifierStyle('draw1').color, TactilePalette.sun);
    });

    testWidgets('opponent chips use the same fill as the player cards, per operation', (tester) async {
      for (final type in types) {
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: Row(
              children: [
                SizedBox(width: 60, height: 84, child: TactileModifierFace(type: type)),
                TactileModChip(type: type),
                TactileModChip(type: type, used: true),
              ],
            ),
          ),
        ));
        final chip = tester.widget<TactileModChip>(find.byType(TactileModChip).first);
        expect(chip.fill, tactileModifierStyle(type).color, reason: type);
        if (type != 'draw1') {
          expect(chip.fill, isNot(TactilePalette.sun), reason: '$type must not use the old all-yellow fill');
        }
        final used = tester.widget<TactileModChip>(find.byType(TactileModChip).at(1));
        expect(used.fill, TactileModChip.usedFill);
      }
    });

    testWidgets('on the board, opponent chips match the player cards of the same type', (tester) async {
      await pumpApp(tester);
      await tester.tap(find.text('Play'));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(seconds: 3));
      const mods = ['-1', '+3', '2x'];
      final st = tester.state(find.byType(GameScreen)) as dynamic;
      st.setState(() {
        st.playerAvailableModifiers = List<String>.from(mods);
        st.opponentAvailableModifiers = List<String>.from(mods);
        st.playerModifiers = {for (final m in mods) m: false};
        st.opponentModifiers = {for (final m in mods) m: false};
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      final chips = tester.widgetList<TactileModChip>(find.byType(TactileModChip)).toList();
      expect(chips.length, 3);
      for (var i = 0; i < mods.length; i++) {
        expect(chips[i].type, mods[i]);
        expect(chips[i].fill, tactileModifierStyle(mods[i]).color);
      }
      await end(tester);
    });
  });

  group('Versus modal', () {
    testWidgets('Tactile uses the cream panel and palette buttons', (tester) async {
      await pumpApp(tester);
      await tester.tap(find.byKey(const ValueKey('tactile-home-versus')));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Versus Mode'), findsOneWidget);
      expect(find.byType(TactilePanel), findsOneWidget);
      expect(find.text('Quick Play'), findsOneWidget);
      expect(find.text('Create'), findsOneWidget);
      expect(find.text('Join'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('or use a room code'), findsOneWidget);
      final labels = tester
          .widgetList<TactileSlabButton>(find.descendant(of: find.byType(TactilePanel), matching: find.byType(TactileSlabButton)))
          .map((b) => (b.label, b.color))
          .toList();
      expect(labels, containsAll([
        ('Quick Play', TactilePalette.playSeafoam),
        ('Create', TactilePalette.playLavender),
        ('Join', TactilePalette.sky),
      ]));
      // The cream panel sits over the ink scrim, not the old dark chrome.
      final panel = tester.widget<TactilePanel>(find.byType(TactilePanel));
      expect(panel.child, isNotNull);
      await tester.tap(find.text('Cancel'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Versus Mode'), findsNothing);
      await end(tester);
    });

    testWidgets('Classic keeps the original dark Versus modal', (tester) async {
      await pumpApp(tester, classic: true);
      await tester.tap(find.text('Vs'));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Versus Mode'), findsOneWidget);
      expect(find.byType(TactilePanel), findsNothing);
      expect(find.byType(TactileSlabButton), findsNothing);
      expect(find.widgetWithText(ElevatedButton, 'Quick Play'), findsOneWidget);
      await end(tester);
    });
  });

  group('leaderboard and toasts', () {
    testWidgets('Tactile leaderboard is a cream panel and highlights the player row', (tester) async {
      GameVisuals.current = VisualTheme.tactile;
      const entries = [
        {'playerName': 'ACE', 'score': 2400},
        {'playerName': 'P1', 'score': 1800},
        {'playerName': 'ZOE', 'score': 900},
      ];
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Center(
            child: TactileLeaderboardPanel(
              entries: entries,
              loading: false,
              playerName: 'P1',
              onClose: () {},
            ),
          ),
        ),
      ));
      expect(find.byType(TactilePanel), findsOneWidget);
      expect(find.text('High Scores'), findsOneWidget);
      expect(find.text('#2  P1'), findsOneWidget);
      final you = tester.widget<Container>(find.byKey(const ValueKey('leaderboard-you')));
      final dec = you.decoration as BoxDecoration;
      expect(dec.color, TactilePalette.sun);
      final other = tester.widget<Container>(find.byKey(const ValueKey('leaderboard-row-0')));
      expect((other.decoration as BoxDecoration).color, Colors.transparent);
      expect(find.text('Close'), findsOneWidget);
    });

    testWidgets('Classic leaderboard stays on the dark cyan sheet', (tester) async {
      await pumpApp(tester, classic: true);
      final st = tester.state(find.byType(GameScreen)) as dynamic;
      st.setState(() {
        st.showLeaderboard = true;
        st.showSettings = false;
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('High Scores'), findsOneWidget);
      expect(find.byType(TactilePanel), findsNothing);
      expect(find.byType(TactileLeaderboardPanel), findsNothing);
      await end(tester);
    });

    testWidgets('unlock toast is a cream pill in Tactile', (tester) async {
      GameVisuals.current = VisualTheme.tactile;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(builder: (context) {
            return TextButton(
              onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
                gameSnackBar(
                  'Unlocked Opal cardback!',
                  leading: const SizedBox(
                    height: 26,
                    child: AspectRatio(aspectRatio: kTactileGemWidgetAspect, child: TactilePixelGem()),
                  ),
                ),
              ),
              child: const Text('go'),
            );
          }),
        ),
      ));
      await tester.tap(find.text('go'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byType(TactileToast), findsOneWidget);
      expect(find.text('Unlocked Opal cardback!'), findsOneWidget);
      expect(find.descendant(of: find.byType(TactileToast), matching: find.byType(TactilePixelGem)), findsOneWidget);
    });

    testWidgets('unlock toast is a black bar in Classic', (tester) async {
      GameVisuals.current = VisualTheme.classic;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(builder: (context) {
            return TextButton(
              onPressed: () => ScaffoldMessenger.of(context).showSnackBar(gameSnackBar('Unlocked Onyx cardback!')),
              child: const Text('go2'),
            );
          }),
        ),
      ));
      await tester.tap(find.text('go2'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byType(TactileToast), findsNothing);
      expect(find.text('Unlocked Onyx cardback!'), findsOneWidget);
      final bar = tester.widget<SnackBar>(find.byType(SnackBar));
      expect(bar.backgroundColor, Colors.black87);
    });
  });

  group('Settings modal', () {
    testWidgets('Tactile Settings is a cream panel with every original control', (tester) async {
      await pumpApp(tester);
      expect(find.text('Sharp Wins'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('tactile-home-settings')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(TactilePanel), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Sharp Wins'), findsNothing);
      expect(find.text('Volume'), findsOneWidget);
      expect(find.text('Difficulty:'), findsOneWidget);
      expect(find.text('Cardback:'), findsOneWidget);
      expect(find.text('Player Guide'), findsOneWidget);
      expect(find.text('Set Name'), findsOneWidget);
      expect(find.text('Stats'), findsOneWidget);
      expect(find.text('Trial Gallery'), findsOneWidget);
      expect(find.text('Leaderboard'), findsOneWidget);
      expect(find.text('> Leaderboard <'), findsNothing);
      expect(find.text('Save'), findsOneWidget);
      expect(find.byTooltip('Save'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('tactile-settings-stats')));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Stats'), findsWidgets);
      expect(find.text('Sharp Wins'), findsOneWidget);
      expect(find.text('Sharp Streak'), findsOneWidget);
      expect(find.text('Trial Wins'), findsOneWidget);
      expect(find.text('Trial Streak'), findsOneWidget);
      expect(find.text('Versus Wins'), findsOneWidget);
      expect(find.text('Versus Losses'), findsOneWidget);
      expect(find.text('Arcade High Score'), findsOneWidget);
      expect(find.text('Back'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('tactile-settings-back')));
      await tester.pump(const Duration(milliseconds: 200));

      await tester.tap(find.byKey(const ValueKey('tactile-settings-gallery')));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.textContaining('Trial Gallery (0/'), findsOneWidget);
      expect(find.byKey(const ValueKey('tactile-trial-gallery-grid')), findsOneWidget);
      final st = tester.state(find.byType(GameScreen)) as dynamic;
      st.completedTrials.add('evens');
      st.trialWinCounts['evens'] = 8;
      st.setState(() {});
      await tester.pump();
      expect(find.textContaining('Trial Gallery (1/'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('trial-gallery-evens')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('8 wins'), findsOneWidget);
      expect(find.text('Evens only'), findsNothing);
      final grid = find.byKey(const ValueKey('tactile-trial-gallery-grid'));
      final scrollable = find.descendant(of: grid, matching: find.byType(Scrollable));
      expect(tester.state<ScrollableState>(scrollable).position.pixels, 0);
      await tester.drag(grid, const Offset(0, -280));
      await tester.pump();
      expect(tester.state<ScrollableState>(scrollable).position.pixels, greaterThan(0));
      await tester.tap(find.byKey(const ValueKey('tactile-settings-back')));
      await tester.pump(const Duration(milliseconds: 200));

      await tester.tap(find.text('Save'));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Settings'), findsNothing);
      await end(tester);
    });

    testWidgets('Classic Settings stays on the dark sheet', (tester) async {
      await pumpApp(tester, classic: true);
      await tester.tap(find.byTooltip('Settings'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Stats'), findsOneWidget);
      expect(find.text('Trial Gallery'), findsOneWidget);
      expect(find.text('Leaderboard'), findsOneWidget);
      expect(find.text('Sharp Wins'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('classic-settings-stats')));
      await tester.pump();
      expect(find.text('Sharp Wins'), findsOneWidget);
      expect(find.text('Trial Wins'), findsOneWidget);
      expect(find.text('Versus Wins'), findsOneWidget);
      expect(find.text('Versus Losses'), findsOneWidget);
      expect(find.byType(TactilePanel), findsNothing);
      expect(find.byTooltip('Save'), findsOneWidget);
      await end(tester);
    });
  });
}
