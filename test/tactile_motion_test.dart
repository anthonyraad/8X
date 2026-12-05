// ignore_for_file: avoid_dynamic_calls
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scssrs/main.dart';
import 'package:scssrs/ui/card_widget.dart';
import 'package:scssrs/ui/game_screen.dart';
import 'package:scssrs/ui/tactile/tactile_motion.dart';
import 'package:scssrs/ui/tactile/tactile_widgets.dart';
import 'package:scssrs/ui/visual_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => GameVisuals.ambientMotion = false);
  tearDown(() {
    GameVisuals.current = kVisualTheme;
    TactileHomeHero.debugInitialValues = null;
  });

  Future<void> startGame(WidgetTester tester, {bool classic = false}) async {
    GameVisuals.current = classic ? VisualTheme.classic : VisualTheme.tactile;
    SharedPreferences.setMockInitialValues({'hasCompletedTutorial': true});
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MyApp());
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Play'));
  }

  Future<void> end(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  }

  double angleOf(WidgetTester tester, Finder f) {
    final a = tester.getTopLeft(f), b = tester.getTopRight(f);
    return atan2(b.dy - a.dy, b.dx - a.dx) * 180 / pi;
  }

  group('pile pose', () {
    test('is deterministic, tilted 3.5–7.5 degrees and offset by a few dp', () {
      final signs = <bool>{};
      final angles = <int>{};
      for (var i = 0; i < 12; i++) {
        for (final v in ['2', '3', '4', '5', '6', '7', '8', '9', '10', 'j', 'q', 'k', 'a', 'jkr']) {
          final p = TactilePilePose.of(i, v, 100);
          final again = TactilePilePose.of(i, v, 100);
          expect(p.angle, again.angle);
          expect(p.offset, again.offset);
          expect(p.degrees.abs(), inInclusiveRange(TactilePilePose.minDegrees - 1e-9, TactilePilePose.maxDegrees + 1e-9));
          expect(p.degrees.abs(), lessThanOrEqualTo(8));
          expect(p.offset.dx.abs(), lessThanOrEqualTo(9.0 + 1e-9));
          expect(p.offset.dy.abs(), lessThanOrEqualTo(4.5 + 1e-9));
          signs.add(p.angle < 0);
          angles.add((p.degrees * 10).round());
        }
      }
      expect(signs, {true, false}, reason: 'leans both ways');
      expect(angles.length, greaterThan(30), reason: 'poses vary');
    });
  });

  group('landing card', () {
    testWidgets('lowers onto the pile, then rests exactly at its pose', (tester) async {
      final pose = TactilePilePose.of(2, '7', 100);
      const key = ValueKey('landing-box');
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Center(
            child: TactileLandingCard(
              pose: pose,
              child: const SizedBox(key: key, width: 100, height: 150),
            ),
          ),
        ),
      ));
      final centre = tester.getCenter(find.byType(Scaffold)); // the card is centred in the scaffold
      // First frame: transparent and lifted.
      final first = tester.widget<Opacity>(find.byType(Opacity));
      expect(first.opacity, lessThan(0.2));
      await tester.pump(const Duration(milliseconds: 120));
      final mid = tester.getCenter(find.byKey(key));
      expect(mid.dy, lessThan(centre.dy + pose.offset.dy - 0.5), reason: 'still above the pile');
      final bigTilt = angleOf(tester, find.byKey(key)).abs();
      expect(bigTilt, greaterThan(pose.degrees.abs()));
      expect(bigTilt, lessThan(pose.degrees.abs() * 2.3 + 0.5));
      await tester.pump(const Duration(milliseconds: 300)); // 420 ms: the placement has landed
      expect(tester.getCenter(find.byKey(key)).dx, closeTo(centre.dx + pose.offset.dx, 0.01));
      expect(tester.getCenter(find.byKey(key)).dy, closeTo(centre.dy + pose.offset.dy, 0.01));
      expect(angleOf(tester, find.byKey(key)), closeTo(pose.degrees, 0.01));
      expect(tester.getSize(find.byKey(key)).width, closeTo(100, 0.01)); // scale back to 1
      final landed = tester.getSize(find.byKey(key)).width;
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.getSize(find.byKey(key)).width, closeTo(landed, 0.01), reason: 'no second settle pulse after landing');
    });
  });

  group('Tactile game', () {
    testWidgets('opening deal flies from a centre deck and ends on the layout slots', (tester) async {
      await startGame(tester);
      // The Play action fires ~140 ms in; wait for the deal to start.
      var frames = 0;
      while (find.byType(TactileDealDeck).evaluate().isEmpty && frames++ < 60) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(find.byType(TactileDealDeck), findsOneWidget);
      final deals = find.byType(TactileDealIn);
      final n = deals.evaluate().length;
      // 3 + 3 prizes, plus both hands.
      expect(n, greaterThanOrEqualTo(6 + 2 * 2));
      final screenW = tester.view.physicalSize.width / tester.view.devicePixelRatio;
      final deck = tester.getCenter(find.byType(TactileDealDeck));
      expect(deck.dx, closeTo(screenW / 2, 3), reason: 'deck sits at the centre of the board');

      Finder face(int i) => find.descendant(of: deals.at(i), matching: find.byType(CardWidget));
      // Before any card has left, the dealt cards are hidden.
      expect(tester.widget<Opacity>(find.descendant(of: deals.at(n - 1), matching: find.byType(Opacity)).first).opacity, 0);

      // Mid-deal: the first prize card is in flight, away from its slot.
      await tester.pump(const Duration(milliseconds: 420));
      final slot0 = tester.getCenter(deals.at(0));
      final flying0 = tester.getCenter(face(0).first);
      expect((flying0 - slot0).distance, greaterThan(4), reason: 'first card is in flight');
      expect(tester.state<TactileDealInState>(deals.at(0)).flightProgress, inExclusiveRange(0, 1));
      // The deck is shrinking as cards leave it.
      final left = tester.state<TactileDealDeckState>(find.byType(TactileDealDeck)).remaining;
      expect(left, lessThan(n));

      // Finish: nothing moves, the deck is gone, and every card sits on its slot.
      await tester.pump(Duration(milliseconds: TactileDealTiming.totalMs(n) + 100));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(TactileDealDeck), findsNothing);
      for (var i = 0; i < n; i++) {
        final slot = tester.getCenter(deals.at(i));
        final card = tester.getCenter(face(i).first);
        expect((card - slot).distance, lessThan(1.0), reason: 'card $i lands on its slot');
        expect(tester.state<TactileDealInState>(deals.at(i)).flightProgress, 1.0);
      }
      // The whole deal is no longer than the demo's (~1.74 s from the first frame).
      expect(TactileDealTiming.totalMs(n), lessThanOrEqualTo(380 + 792 + 560 + 1));
      await end(tester);
    });

    testWidgets('a played card lands on an uneven pile; the cards under it keep their tilt', (tester) async {
      await startGame(tester);
      await tester.pump(const Duration(seconds: 3));
      final st = tester.state(find.byType(GameScreen)) as dynamic;
      // ignore: invalid_use_of_protected_member
      st.setState(() {
        st.field = <String>['5', '9', 'jkr'];
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 900));
      expect(find.byType(TactileLandingCard), findsOneWidget);
      final under = find.byType(TactilePileCard);
      expect(under, findsNWidgets(2));
      final poses = <double>[];
      final landing = tester.widget<TactileLandingCard>(find.byType(TactileLandingCard));
      expect(landing.pose.degrees.abs(), inInclusiveRange(3.5, 7.5));
      poses.add(landing.pose.degrees);
      for (final w in tester.widgetList<TactilePileCard>(under)) {
        expect(w.pose.degrees.abs(), inInclusiveRange(3.5, 7.5));
        poses.add(w.pose.degrees);
      }
      // Rendered tilt matches the pose and stays bounded.
      final rendered = angleOf(tester, find.descendant(of: find.byType(TactileLandingCard), matching: find.byType(CardWidget)));
      expect(rendered, closeTo(landing.pose.degrees, 0.05));
      expect(rendered.abs(), lessThanOrEqualTo(8));
      expect(poses.toSet().length, 3, reason: 'each card sits differently');

      // Rebuilds don't re-roll the pose.
      // ignore: invalid_use_of_protected_member
      st.setState(() {});
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.widget<TactileLandingCard>(find.byType(TactileLandingCard)).pose.angle, landing.pose.angle);
      await end(tester);
    });

    testWidgets('victory shows the new drawn gem, not the old PNG', (tester) async {
      await startGame(tester);
      await tester.pump(const Duration(seconds: 3));
      final st = tester.state(find.byType(GameScreen)) as dynamic;
      // ignore: invalid_use_of_protected_member
      st.setState(() {
        st.winner = 'player';
        st.gameOver = true;
      });
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      final overlay = find.byWidgetPredicate((w) => w.runtimeType.toString() == '_GameOverOverlay');
      expect(overlay, findsOneWidget);
      expect(find.descendant(of: overlay, matching: find.byType(TactilePixelGem)), findsOneWidget);
      final oldGem = find.descendant(
        of: overlay,
        matching: find.byWidgetPredicate((w) =>
            w is Image && w.image is AssetImage && (w.image as AssetImage).assetName.contains('gem_')),
      );
      expect(oldGem, findsNothing);
      final gem = tester.getSize(find.descendant(of: overlay, matching: find.byType(TactilePixelGem)));
      expect(gem.height, closeTo(120, 1));
      expect(gem.width / gem.height, closeTo(kTactileGemWidgetAspect, 0.01));
      await end(tester);
    });

    testWidgets('defeat keeps its broken heart (no gem)', (tester) async {
      await startGame(tester);
      await tester.pump(const Duration(seconds: 3));
      final st = tester.state(find.byType(GameScreen)) as dynamic;
      // ignore: invalid_use_of_protected_member
      st.setState(() {
        st.winner = 'opponent';
        st.gameOver = true;
      });
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      final overlay = find.byWidgetPredicate((w) => w.runtimeType.toString() == '_GameOverOverlay');
      expect(find.descendant(of: overlay, matching: find.byType(TactilePixelGem)), findsNothing);
      expect(find.descendant(of: overlay, matching: find.byIcon(Icons.heart_broken)), findsOneWidget);
      await end(tester);
    });

    testWidgets('turn timer stays put until the opening deal lands', (tester) async {
      await startGame(tester);
      await tester.pump(const Duration(milliseconds: 200));
      TactileTimer clock() => tester.widget<TactileTimer>(find.byType(TactileTimer));
      final full = clock().secondsLeft;
      expect(full, greaterThan(0));
      var frames = 0;
      while (find.byType(TactileDealDeck).evaluate().isNotEmpty && frames++ < 40) {
        await tester.pump(const Duration(milliseconds: 100));
        expect(clock().secondsLeft, full, reason: 'the clock does not tick while cards are still flying');
      }
      expect(find.byType(TactileDealDeck), findsNothing);
      expect(clock().secondsLeft, full, reason: 'the clock starts when the last card lands');
      // The countdown's first tick is one second after the deal.
      await tester.pump(const Duration(milliseconds: 1200));
      expect(clock().secondsLeft, lessThan(full));
      await end(tester);
    });

    testWidgets('AI does not lead until the opening deal lands', (tester) async {
      await startGame(tester);
      // Let Play finish _setupGame so the deal stamp/epoch are stable.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final st = tester.state(find.byType(GameScreen)) as dynamic;
      final dealCount = (st.opponentPrizeCards as List).length +
          (st.playerPrizeCards as List).length +
          (st.opponentHand as List).length +
          (st.playerHand as List).length;
      final dealLeft = TactileDealTiming.totalMs(dealCount) - 100;
      expect(dealLeft, greaterThan(500));
      // ignore: invalid_use_of_protected_member
      st.setState(() {
        st.isPlayerTurn = false;
        st.message = "Opponent's turn!";
      });
      final turn = st.opponentTurn() as Future<void>;
      // Stay under the deal window — the lead must not appear yet.
      await tester.pump(Duration(milliseconds: dealLeft - 80));
      expect(List<String>.from(st.field), isEmpty,
          reason: 'AI must not drop a lead while the deal is still shuffling out');
      await tester.pump(Duration(milliseconds: dealLeft + 500));
      await turn.timeout(const Duration(seconds: 2));
      await end(tester);
    });

    testWidgets('Arcade deals hands only and settles', (tester) async {
      GameVisuals.current = VisualTheme.tactile;
      SharedPreferences.setMockInitialValues({'hasCompletedTutorial': true});
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MyApp());
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.byKey(const ValueKey('tactile-home-arcade')));
      await tester.pump(const Duration(milliseconds: 200));
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(TactileDealDeck), findsNothing);
      final deals = find.byType(TactileDealIn);
      for (var i = 0; i < deals.evaluate().length; i++) {
        expect(tester.state<TactileDealInState>(deals.at(i)).flightProgress, 1.0);
      }
      await end(tester);
    });
  });

  group('Classic is untouched', () {
    testWidgets('no deal or pile motion', (tester) async {
      await startGame(tester, classic: true);
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(TactileDealIn), findsNothing);
      expect(find.byType(TactileDealDeck), findsNothing);
      expect(find.byType(TactileLandingCard), findsNothing);
      expect(find.byType(TactilePileCard), findsNothing);
      await end(tester);
    });
  });
}
