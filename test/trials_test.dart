import 'dart:math';

// ignore_for_file: avoid_dynamic_calls
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scssrs/main.dart';
import 'package:scssrs/ui/game_screen.dart';
import 'package:scssrs/ui/tactile/tactile_cards.dart';
import 'package:scssrs/ui/tactile/tactile_palette.dart';
import 'package:scssrs/ui/tactile/tactile_widgets.dart';
import 'package:scssrs/ui/trials.dart';
import 'package:scssrs/ui/visual_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('trial rules', () {
    test('playmat recolors join that composition slot without breaking the sequence', () {
      final base = List<String>.of(GameVisuals.playmats);
      var backgrounds = List<String>.of(base);
      var index = 0;
      for (var step = 0; step < base.length; step++) {
        final next = advancePlaymat(
          backgrounds: backgrounds,
          currentIndex: index,
          enabledRecolors: const {},
          random: Random(1),
        );
        expect(next.backgrounds, base);
        expect(next.index, (index + 1) % base.length);
        backgrounds = next.backgrounds;
        index = next.index;
      }

      // Recolor index 2 is a variant of composition 2 (playmat3).
      final extra = GameVisuals.playmatRecolors[2];
      expect(playmatCompositionIndex(extra), 2);
      final seenAtSlot2 = <String>{};
      backgrounds = List<String>.of(base);
      index = 1; // next advance lands on composition 2
      for (var step = 0; step < 40; step++) {
        final next = advancePlaymat(
          backgrounds: backgrounds,
          currentIndex: index,
          enabledRecolors: {extra},
          random: Random(step),
        );
        expect(next.backgrounds, [...base, extra]);
        expect(playmatCompositionIndex(next.backgrounds[next.index]), 2);
        seenAtSlot2.add(next.backgrounds[next.index]);
        // Keep parking on composition 1 so every step re-rolls slot 2.
        backgrounds = next.backgrounds;
        index = backgrounds.indexOf(base[1]);
      }
      expect(seenAtSlot2, {base[2], extra});

      // Other slots still advance in order and stay on their base art.
      backgrounds = List<String>.of(base);
      index = 2;
      final next3 = advancePlaymat(
        backgrounds: backgrounds,
        currentIndex: index,
        enabledRecolors: {extra},
        random: Random(0),
      );
      expect(next3.backgrounds[next3.index], base[3]);
    });

    test('a match can show a recolor only the other player has unlocked', () {
      final theirsOnly = GameVisuals.playmatRecolors[4];
      expect(playmatCompositionIndex(theirsOnly), 4);
      final shared = {theirsOnly};
      final seenAtSlot4 = <String>{};
      var backgrounds = List<String>.of(GameVisuals.playmats);
      var index = 3; // next advance lands on composition 4
      for (var step = 0; step < 40; step++) {
        final next = advancePlaymat(
          backgrounds: backgrounds,
          currentIndex: index,
          enabledRecolors: shared,
          random: Random(step),
        );
        expect(playmatCompositionIndex(next.backgrounds[next.index]), 4);
        seenAtSlot4.add(next.backgrounds[next.index]);
        backgrounds = next.backgrounds;
        index = backgrounds.indexOf(GameVisuals.playmats[3]);
      }
      expect(seenAtSlot4, contains(theirsOnly));
      expect(seenAtSlot4, contains(GameVisuals.playmats[4]));

      final shown = playmatShowing(theirsOnly);
      expect(shown.backgrounds[shown.index], theirsOnly);
      expect(GameVisuals.playmats, isNot(contains(theirsOnly)));
      final unknown = playmatShowing('assets/images/not-a-playmat.png');
      expect(unknown.backgrounds[unknown.index], GameVisuals.playmats.first);
    });

    test('labels stay short and every kind can be rolled', () {
      final seen = <TrialKind>{};
      final random = Random(4);
      for (var i = 0; i < 1500; i++) {
        final spec = TrialSpec.roll(random);
        seen.add(spec.kind);
        expect(spec.label.trim(), isNotEmpty);
        expect(spec.label.length, lessThan(28));
      }
      if (forceRushedOddsWingedEvensOnly) {
        expect(seen, {TrialKind.rushedOdds, TrialKind.wingedEvens});
        expect(
          seen.map((k) => TrialSpec(k).label).toSet(),
          {'Rushed Odds', 'Winged Evens'},
        );
      } else if (forceWingedTrialsOnly) {
        expect(seen, {TrialKind.winged});
      } else if (kForceOneStockTrialsOnly) {
        expect(seen, {TrialKind.oneStock, TrialKind.xsMods});
      } else if (kForceChaoticTrialsOnly) {
        expect(seen, {TrialKind.chaotic});
      } else if (kForceExclusiveModTrialsOnly) {
        expect(seen, {TrialKind.modifierPoint});
      } else if (kForceClimbTrialsOnly) {
        expect(
          seen,
          {
            TrialKind.ascendingOdds,
            TrialKind.ascendingEvens,
            TrialKind.descendingOdds,
            TrialKind.descendingEvens,
          },
        );
      } else if (forceBinaryTrialsOnly) {
        expect(seen, {TrialKind.binary});
      } else if (kForceXlTrialsOnly) {
        expect(seen, {TrialKind.xlMods, TrialKind.xlCards});
      } else {
        expect(seen, TrialKind.values.toSet());
      }
    });

    test('opening-run rolls never pick 20s countdown, 2s, or 1 stock', () {
      if (forceRushedOddsWingedEvensOnly ||
          forceWingedTrialsOnly ||
          kForceOneStockTrialsOnly ||
          kForceChaoticTrialsOnly ||
          kForceExclusiveModTrialsOnly ||
          kForceClimbTrialsOnly ||
          forceBinaryTrialsOnly ||
          kForceXlTrialsOnly) {
        return;
      }
      final random = Random(11);
      final seen = <TrialKind>{};
      for (var i = 0; i < 800; i++) {
        final kind = TrialSpec.roll(random, openingRun: true).kind;
        seen.add(kind);
        expect(isOpeningRunExcluded(kind), isFalse);
      }
      expect(seen, isNot(contains(TrialKind.countdown20)));
      expect(seen, isNot(contains(TrialKind.twoSeconds)));
      expect(seen, isNot(contains(TrialKind.oneStock)));
      // Still reachable after the opening game.
      final later = <TrialKind>{};
      for (var i = 0; i < 2000; i++) {
        later.add(TrialSpec.roll(random).kind);
      }
      expect(
        later,
        containsAll([TrialKind.countdown20, TrialKind.twoSeconds, TrialKind.oneStock]),
      );
    });

    test('2X pairs only combine compatible trials', () {
      expect(
        trialsCompatible(
          const TrialSpec(TrialKind.fourSeconds),
          const TrialSpec(TrialKind.highs),
        ),
        isTrue,
      );
      expect(
        trialsCompatible(
          const TrialSpec(TrialKind.twoSeconds),
          const TrialSpec(TrialKind.threeSeconds),
        ),
        isFalse,
      );
      expect(
        trialsCompatible(
          const TrialSpec(TrialKind.hexed, card: '7'),
          const TrialSpec(TrialKind.charmed, card: '5'),
        ),
        isFalse,
      );
      expect(
        trialsCompatible(
          const TrialSpec(TrialKind.noModifiers),
          const TrialSpec(TrialKind.finishWithMod),
        ),
        isFalse,
      );
      expect(
        trialsCompatible(
          const TrialSpec(TrialKind.doublesOnly),
          const TrialSpec(TrialKind.finishByMatching),
        ),
        isFalse,
      );
      expect(
        trialsCompatible(
          const TrialSpec(TrialKind.threeCardHand),
          const TrialSpec(TrialKind.oneStock),
        ),
        isTrue,
      );
      final random = Random(42);
      for (var i = 0; i < 40; i++) {
        final pair = TrialSpec.roll2x(random);
        expect(trialsCompatible(pair.$1, pair.$2), isTrue, reason: '${pair.$1.label} + ${pair.$2.label}');
        expect(pair.$1.kind, isNot(pair.$2.kind));
      }
    });

    test('2X triples only combine mutually compatible trials', () {
      expect(
        trialsMutuallyCompatible([
          const TrialSpec(TrialKind.threeCardHand),
          const TrialSpec(TrialKind.highs),
          const TrialSpec(TrialKind.fourSeconds),
        ]),
        isTrue,
      );
      expect(
        trialsMutuallyCompatible([
          const TrialSpec(TrialKind.fourSeconds),
          const TrialSpec(TrialKind.highs),
          const TrialSpec(TrialKind.twoSeconds),
        ]),
        isFalse,
      );
      final random = Random(7);
      for (var i = 0; i < 40; i++) {
        final trio = TrialSpec.roll3x(random);
        expect(
          trialsMutuallyCompatible([trio.$1, trio.$2, trio.$3]),
          isTrue,
          reason: '${trio.$1.label} + ${trio.$2.label} + ${trio.$3.label}',
        );
        expect({trio.$1.kind, trio.$2.kind, trio.$3.kind}, hasLength(3));
      }
    });

    test('gallery order is easier to harder with categories together and 1-stock last', () {
      final specs = TrialSpec.allDistinct;
      expect(specs, hasLength(kTrialCompletionIds.length));
      expect(specs.map(trialCompletionId).toSet(), kTrialCompletionIds);
      expect(specs.first.kind, TrialKind.noModifiers);
      expect(specs.last.kind, TrialKind.oneStock);
      // Turn clocks and stocks stay grouped easy → hard.
      final kinds = specs.map((s) => s.kind).toList();
      expect(kinds.indexOf(TrialKind.fourSeconds), lessThan(kinds.indexOf(TrialKind.threeSeconds)));
      expect(kinds.indexOf(TrialKind.threeSeconds), lessThan(kinds.indexOf(TrialKind.twoSeconds)));
      expect(kinds.indexOf(TrialKind.fourStocks), lessThan(kinds.indexOf(TrialKind.twoStocks)));
      expect(kinds.indexOf(TrialKind.twoStocks), lessThan(kinds.indexOf(TrialKind.oneStock)));
      expect(kinds.indexOf(TrialKind.countdown), lessThan(kinds.indexOf(TrialKind.countdown25)));
      expect(kinds.indexOf(TrialKind.countdown25), lessThan(kinds.indexOf(TrialKind.countdown20)));
      // Card gimmick categories: charmed → hexed → binary → chaotic → rushed → winged → 1-stock.
      expect(kinds.indexOf(TrialKind.charmed), lessThan(kinds.indexOf(TrialKind.hexed)));
      expect(kinds.indexOf(TrialKind.hexed), lessThan(kinds.indexOf(TrialKind.binary)));
      expect(kinds.indexOf(TrialKind.binary), lessThan(kinds.indexOf(TrialKind.chaotic)));
      expect(kinds.indexOf(TrialKind.chaotic), lessThan(kinds.indexOf(TrialKind.rushed)));
      expect(kinds.indexOf(TrialKind.rushed), lessThan(kinds.indexOf(TrialKind.winged)));
      expect(kinds.indexOf(TrialKind.winged), lessThan(kinds.indexOf(TrialKind.rushedOdds)));
      expect(kinds.indexOf(TrialKind.rushedOdds), lessThan(kinds.indexOf(TrialKind.wingedEvens)));
      expect(kinds.indexOf(TrialKind.wingedEvens), lessThan(kinds.indexOf(TrialKind.oneStock)));
    });

    test('roll picks uniformly across every distinct trial id', () {
      expect(TrialSpec.allDistinct, hasLength(kTrialCompletionIds.length));
      expect(
        TrialSpec.allDistinct.map(trialCompletionId).toSet(),
        kTrialCompletionIds,
      );
      if (forceRushedOddsWingedEvensOnly) {
        final seen = <String>{};
        final random = Random(7);
        for (var i = 0; i < 40; i++) {
          seen.add(trialCompletionId(TrialSpec.roll(random))!);
        }
        expect(seen, {'rushedOdds', 'wingedEvens'});
        return;
      }
      if (forceWingedTrialsOnly) {
        final seen = <String>{};
        final random = Random(7);
        for (var i = 0; i < 120; i++) {
          seen.add(trialCompletionId(TrialSpec.roll(random))!);
        }
        expect(seen, {
          for (final rank in TrialSpec.uniqueCardRanks) 'winged:$rank',
        });
        return;
      }
      if (kForceOneStockTrialsOnly) {
        final seen = <TrialKind>{};
        final random = Random(7);
        for (var i = 0; i < 40; i++) {
          seen.add(TrialSpec.roll(random).kind);
        }
        expect(seen, {TrialKind.oneStock, TrialKind.xsMods});
        return;
      }
      if (kForceChaoticTrialsOnly) {
        final seen = <String>{};
        final random = Random(7);
        for (var i = 0; i < 80; i++) {
          seen.add(trialCompletionId(TrialSpec.roll(random))!);
        }
        expect(
          seen,
          {for (final rank in TrialSpec.uniqueCardRanks) 'chaotic:$rank'},
        );
        return;
      }
      if (kForceExclusiveModTrialsOnly) {
        final seen = <String>{};
        final random = Random(7);
        for (var i = 0; i < 40; i++) {
          seen.add(trialCompletionId(TrialSpec.roll(random))!);
        }
        expect(seen, {
          'point:copycat',
          'point:downscale',
          'point:upscale',
          'point:±4',
        });
        return;
      }
      if (kForceClimbTrialsOnly) {
        final seen = <TrialKind>{};
        final random = Random(7);
        for (var i = 0; i < 40; i++) {
          seen.add(TrialSpec.roll(random).kind);
        }
        expect(
          seen,
          {
            TrialKind.ascendingOdds,
            TrialKind.ascendingEvens,
            TrialKind.descendingOdds,
            TrialKind.descendingEvens,
          },
        );
        return;
      }
      if (forceBinaryTrialsOnly) {
        final seen = <TrialKind>{};
        final random = Random(7);
        for (var i = 0; i < 80; i++) {
          seen.add(TrialSpec.roll(random).kind);
        }
        expect(seen, {TrialKind.binary});
        return;
      }
      if (kForceXlTrialsOnly) {
        final seen = <TrialKind>{};
        final random = Random(7);
        for (var i = 0; i < 40; i++) {
          seen.add(TrialSpec.roll(random).kind);
        }
        expect(seen, {TrialKind.xlMods, TrialKind.xlCards});
        return;
      }
      final seen = <String>{};
      final counts = <String, int>{};
      final random = Random(7);
      // ~124 distinct trials → ~32 hits each in 4000 rolls.
      for (var i = 0; i < 4000; i++) {
        final id = trialCompletionId(TrialSpec.roll(random))!;
        seen.add(id);
        counts[id] = (counts[id] ?? 0) + 1;
      }
      expect(seen, kTrialCompletionIds);
      // Specific mods/cards must not be rare relative to base kinds.
      expect(counts['point:+3'], greaterThan(12));
      expect(counts['finish:7'], greaterThan(12));
      expect(counts['noModifiers'], greaterThan(12));
      expect(counts['countdown'], greaterThan(12));
      expect(counts['countdown20'], greaterThan(12));
      expect(counts['countdown25'], greaterThan(12));
      expect(counts['fourSeconds'], greaterThan(12));
      expect(counts['chaotic:7'], greaterThan(12));
      expect(counts['point:+3']! / counts['noModifiers']!, closeTo(1.0, 0.75));
    });

    test('parity decks keep one side of the ranks and drop jokers', () {
      for (final seed in [1, 7, 19]) {
        final evens = parityDeck(evens: true, random: Random(seed));
        final odds = parityDeck(evens: false, random: Random(seed));
        expect(evens, hasLength(34));
        expect(odds, hasLength(34));
        expect(evens.toSet(), TrialSpec.evenRanks.toSet());
        expect(odds.toSet(), TrialSpec.oddRanks.toSet());
        expect(evens.where((card) => card == 'a'), hasLength(5));
        expect(odds.where((card) => card == 'a'), hasLength(5));
        expect(evens, contains('q'));
        expect(evens, isNot(contains('j')));
        expect(odds, containsAll(['j', 'k']));
        expect(odds, isNot(contains('q')));
        expect(evens, isNot(contains('jkr')));
        expect(odds, isNot(contains('jkr')));
      }
    });

    test('single digits deck is 1-9 with the ace locked as 1, and 3-card hand holds three', () {
      for (final seed in [1, 7, 19]) {
        final deck = singleDigitsDeck(Random(seed));
        expect(deck, hasLength(34));
        expect(deck.toSet(), TrialSpec.singleDigitRanks.toSet());
        expect(deck, isNot(contains('jkr')));
        expect(deck, isNot(contains('10')));
        expect(deck, isNot(contains('k')));
      }
      expect(lockedAceValue(TrialKind.singleDigits), 1);
      expect(trialHandSize(TrialKind.threeCardHand), 3);
      expect(trialHandSize(TrialKind.evens), 2);
      expect(trialHandSize(null), 2);
      expect(const TrialSpec(TrialKind.singleDigits).label, 'Single digits only');
      expect(const TrialSpec(TrialKind.threeCardHand).label, '3-card hand');
    });

    test('highs and lows decks keep their ranks and lock the ace', () {
      for (final seed in [1, 7, 19]) {
        final highs = highsDeck(Random(seed));
        final lows = lowsDeck(Random(seed));
        expect(highs, hasLength(34));
        expect(lows, hasLength(34));
        expect(highs.toSet(), TrialSpec.highRanks.toSet());
        expect(lows.toSet(), TrialSpec.lowRanks.toSet());
        expect(highs, isNot(contains('2')));
        expect(highs, isNot(contains('jkr')));
        expect(lows, contains('jkr'));
        expect(lows, isNot(contains('8')));
        expect(lows, isNot(contains('k')));
      }
      expect(lockedAceValue(TrialKind.highs), 14);
      expect(lockedAceValue(TrialKind.lows), 1);
    });

    test('aces lock to 14 for evens and 1 for odds', () {
      expect(lockedAceValue(TrialKind.evens), 14);
      expect(lockedAceValue(TrialKind.odds), 1);
      expect(lockedAceValue(TrialKind.noModifiers), isNull);
    });

    test('clock and stocks', () {
      expect(trialClockSeconds(TrialKind.twoSeconds), 2);
      expect(trialClockSeconds(TrialKind.threeSeconds), 3);
      expect(trialClockSeconds(TrialKind.fourSeconds), 4);
      expect(trialClockSeconds(TrialKind.countdown), 30);
      expect(trialClockSeconds(TrialKind.countdown20), 20);
      expect(trialClockSeconds(TrialKind.countdown25), 25);
      expect(usesSharedTrialClock(TrialKind.countdown), isTrue);
      expect(usesSharedTrialClock(TrialKind.countdown20), isTrue);
      expect(usesSharedTrialClock(TrialKind.countdown25), isTrue);
      expect(usesSharedTrialClock(TrialKind.twoSeconds), isFalse);
      expect(usesSharedTrialClock(TrialKind.fourSeconds), isFalse);
      expect(const TrialSpec(TrialKind.countdown).label, '30-second countdown');
      expect(const TrialSpec(TrialKind.countdown20).label, '20-second countdown');
      expect(const TrialSpec(TrialKind.countdown25).label, '25-second countdown');
      expect(const TrialSpec(TrialKind.fourSeconds).label, '4 seconds');
      expect(trialCompletionId(const TrialSpec(TrialKind.countdown)), 'countdown');
      expect(trialCompletionId(const TrialSpec(TrialKind.countdown20)), 'countdown20');
      expect(trialCompletionId(const TrialSpec(TrialKind.countdown25)), 'countdown25');
      expect(trialCompletionId(const TrialSpec(TrialKind.fourSeconds)), 'fourSeconds');
      expect(
        trialCompletionId(const TrialSpec(TrialKind.countdown)),
        isNot(trialCompletionId(const TrialSpec(TrialKind.countdown20))),
      );
      expect(trialClockSeconds(TrialKind.noModifiers), 6);
      expect(opponentStockCount(TrialKind.twoStocks), 2);
      expect(opponentStockCount(TrialKind.fourStocks), 4);
      expect(opponentStockCount(TrialKind.oneStock), 1);
      expect(playerStockCount(TrialKind.fourStocks), 4);
      expect(playerStockCount(TrialKind.oneStock), isNull);
      expect(playerStockCount(TrialKind.twoStocks), isNull);
      expect(const TrialSpec(TrialKind.oneStock).label, '1 stock');
      expect(modifierLabel('shield'), 'Shield');
      expect(isAttachableModifier('shield'), isTrue);
      expect(isValueModifier('shield'), isFalse);
      expect(trialModifierCount(TrialKind.fourStocks), 4);
      expect(scoreWithModCharges('mulligan'), 4);
      expect(scoreWithModCharges('2x'), 3);
      expect(trialModifierCount(TrialKind.xlMods), 3);
      expect(trialModifierPool(TrialKind.xlMods), TrialSpec.xlModifiers);
      expect(trialModifierPool(TrialKind.fourStocks), isNull);
      expect(trialModifierCount(TrialKind.evens), isNull);
      expect(opponentStockCount(TrialKind.evens), isNull);
    });

    test('a point is withheld unless the trial\'s play rule is met', () {
      const plus = TrialSpec(TrialKind.plusMinusOnly);
      const doubles = TrialSpec(TrialKind.doublesOnly);
      const halves = TrialSpec(TrialKind.halvesOnly);
      const matching = TrialSpec(TrialKind.matchingOnly);
      const plain = TrialSpec(TrialKind.noModifiers);
      expect(playGrantsTrialPrize(plus, modifier: null, ops: const []), isFalse);
      expect(playGrantsTrialPrize(plus, modifier: null, ops: const ['+']), isTrue);
      expect(playGrantsTrialPrize(plus, modifier: null, ops: const ['-']), isTrue);
      expect(playGrantsTrialPrize(doubles, modifier: null, ops: const [], relation: FieldPlayRelation.doubled), isTrue);
      expect(playGrantsTrialPrize(doubles, modifier: null, ops: const [], relation: FieldPlayRelation.halved), isFalse);
      expect(playGrantsTrialPrize(halves, modifier: null, ops: const [], relation: FieldPlayRelation.halved), isTrue);
      expect(playGrantsTrialPrize(halves, modifier: null, ops: const [], relation: FieldPlayRelation.doubled), isFalse);
      expect(playGrantsTrialPrize(matching, modifier: null, ops: const [], relation: FieldPlayRelation.matched), isTrue);
      expect(playGrantsTrialPrize(matching, modifier: null, ops: const [], relation: FieldPlayRelation.doubled), isFalse);
      expect(playGrantsTrialPrize(matching, modifier: null, ops: const [], relation: FieldPlayRelation.halved), isFalse);
      expect(resultIsDouble(8, 4), isTrue);
      expect(resultIsDouble(2, 4), isFalse);
      expect(resultIsDouble(5, 4), isNull);
      expect(fieldPlayRelation(4, 4), FieldPlayRelation.matched);
      expect(reachesFieldTarget(4, 4, allowMatch: true), isTrue);
      expect(reachesFieldTarget(4, 4, allowMatch: false), isFalse);
      expect(playGrantsTrialPrize(plain, modifier: null, ops: const []), isTrue);
      expect(playGrantsTrialPrize(null, modifier: null, ops: const []), isTrue);
    });

    test('finishing with a card or scoring with a mod names its unlock', () {
      expect(inversionIdForCompletedTrial(const TrialSpec(TrialKind.finalCard, card: 'k')), 'card:k');
      expect(inversionIdForCompletedTrial(const TrialSpec(TrialKind.finalCard, card: 'a', aceValue: 1)), 'card:a');
      expect(inversionIdForCompletedTrial(const TrialSpec(TrialKind.finalCard, card: 'a', aceValue: 14)), 'card:a');
      expect(inversionIdForCompletedTrial(const TrialSpec(TrialKind.finalCard, card: 'jkr')), 'card:jkr');
      expect(inversionIdForCompletedTrial(const TrialSpec(TrialKind.modifierPoint, modifier: '2x')), 'mod:2x');
      expect(TrialSpec.exclusiveModifiers, ['copycat', 'downscale', 'upscale', '±4']);
      expect(TrialSpec.modifiers, isNot(contains('copycat')));
      expect(const TrialSpec(TrialKind.modifierPoint, modifier: 'copycat').label, 'Score with Copycat');
      expect(const TrialSpec(TrialKind.modifierPoint, modifier: '±4').label, 'Score with ±4');
      expect(trialCompletionId(const TrialSpec(TrialKind.modifierPoint, modifier: 'downscale')), 'point:downscale');
      expect(inversionIdForCompletedTrial(const TrialSpec(TrialKind.modifierPoint, modifier: 'upscale')), 'mod:upscale');
      expect(inversionIdForCompletedTrial(const TrialSpec(TrialKind.modifierPoint, modifier: 'copycat')), 'mod:copycat');
      expect(inversionIdForCompletedTrial(const TrialSpec(TrialKind.modifierPoint, modifier: '±4')), 'mod:±4');
      expect(inversionIdForCompletedTrial(const TrialSpec(TrialKind.oneStock)), 'mod:shield');
      expect(TrialSpec.unlockModifiers, hasLength(15));
      expect(TrialSpec.unlockModifiers.sublist(10), ['copycat', 'downscale', 'upscale', '±4', 'shield']);
      expect(const TrialSpec(TrialKind.rushed, card: '8').label, 'Rushed 8');
      expect(const TrialSpec(TrialKind.winged, card: 'a').label, 'Winged 1(4)');
      expect(const TrialSpec(TrialKind.rushedOdds).label, 'Rushed Odds');
      expect(const TrialSpec(TrialKind.wingedEvens).label, 'Winged Evens');
      expect(trialCompletionId(const TrialSpec(TrialKind.rushed, card: '8')), 'rushed:8');
      expect(trialCompletionId(const TrialSpec(TrialKind.winged, card: 'q')), 'winged:q');
      expect(trialCompletionId(const TrialSpec(TrialKind.rushedOdds)), 'rushedOdds');
      expect(trialCompletionId(const TrialSpec(TrialKind.wingedEvens)), 'wingedEvens');
      expect(inversionIdForCompletedTrial(const TrialSpec(TrialKind.rushed, card: '8')), isNull);
      expect(inversionIdForCompletedTrial(const TrialSpec(TrialKind.winged, card: '8')), isNull);
      expect(applyModifierStack(4, const ['+3', '2x']), 14);
      expect(applyModifierStack(8, const ['2x']), 16);
      expect(reachesFieldWithModifiers(4, 7, const ['+3', '2x']), isTrue);
      expect(reachesFieldWithModifiers(8, 6, const []), isFalse);
      expect(trialsCompatible(
        const TrialSpec(TrialKind.rushed, card: '5'),
        const TrialSpec(TrialKind.fourSeconds),
      ), isTrue);
      expect(trialsCompatible(
        const TrialSpec(TrialKind.rushed, card: '5'),
        const TrialSpec(TrialKind.winged, card: '8'),
      ), isFalse);
      expect(trialsCompatible(
        const TrialSpec(TrialKind.rushedOdds),
        const TrialSpec(TrialKind.fourSeconds),
      ), isTrue);
      expect(trialsCompatible(
        const TrialSpec(TrialKind.rushedOdds),
        const TrialSpec(TrialKind.odds),
      ), isTrue);
      expect(trialsCompatible(
        const TrialSpec(TrialKind.wingedEvens),
        const TrialSpec(TrialKind.winged, card: '8'),
      ), isFalse);
      expect(rushedRank(const TrialSpec(TrialKind.rushedOdds)), isNull);
      expect(wingedRank(const TrialSpec(TrialKind.wingedEvens)), isNull);
      expect(isRushedOddsTrial(const TrialSpec(TrialKind.rushedOdds)), isTrue);
      expect(isWingedEvensTrial(const TrialSpec(TrialKind.wingedEvens)), isTrue);
      expect(cardMatchesOddParity('7'), isTrue);
      expect(cardMatchesOddParity('8'), isFalse);
      expect(cardMatchesOddParity('a'), isTrue);
      expect(cardMatchesOddParity('14'), isFalse);
      expect(cardMatchesEvenParity('8'), isTrue);
      expect(cardMatchesEvenParity('7'), isFalse);
      expect(cardMatchesEvenParity('a'), isTrue);
      expect(cardMatchesEvenParity('1'), isFalse);
      expect(lockedAceValue(TrialKind.rushedOdds), isNull);
      expect(lockedAceValue(TrialKind.wingedEvens), isNull);
      expect(downscaleHandCard('a'), '7');
      expect(downscaleHandCard('k'), '6.5');
      expect(downscaleHandCard('10'), '5');
      expect(downscaleHandCard('7'), '4.5');
      expect(downscaleHandCard('6'), isNull);
      expect(upscaleHandCard('a'), '2');
      expect(upscaleHandCard('jkr'), '1');
      expect(upscaleHandCard('6'), 'q');
      expect(upscaleHandCard('7'), '14');
      expect(upscaleHandCard('8'), isNull);
      expect(canDownscaleCard('7'), isTrue);
      expect(canUpscaleCard('7'), isTrue);
      expect(shouldBiasSizeTrialDraw(3), isTrue);
      expect(shouldBiasSizeTrialDraw(2), isTrue);
      expect(shouldBiasSizeTrialDraw(1), isFalse);
      expect(isDownscaleDrawBiasCard('k'), isTrue);
      expect(isDownscaleDrawBiasCard('3'), isFalse);
      expect(isUpscaleDrawBiasCard('3'), isTrue);
      expect(isUpscaleDrawBiasCard('k'), isFalse);
      expect(isHalfValueRank('6.5'), isTrue);
      expect(isHalfValueRank('6'), isFalse);
      expect(pm4ReachesField(12, 8), isTrue);
      expect(pm4ReachesField(0, 8), isTrue);
      expect(pm4ReachesField(3, 8), isFalse);
      expect(isValueModifier('±4'), isTrue);
      expect(inversionIdForCompletedTrial(const TrialSpec(TrialKind.noModifiers)), isNull);
      expect(TrialSpec.uniqueCardRanks, hasLength(14));
      expect(TrialSpec.modifiers, hasLength(10));
      InversionEquip.card = 'card:a';
      InversionEquip.mod = 'mod:2x';
      expect(InversionEquip.matchesCard('a'), isTrue);
      expect(InversionEquip.matchesCard('14'), isTrue);
      expect(InversionEquip.matchesCard('1'), isTrue);
      expect(InversionEquip.matchesCard('k'), isFalse);
      expect(InversionEquip.matchesMod('2x'), isTrue);
      expect(InversionEquip.matchesMod('rewind'), isFalse);
      expect(InversionEquip.matchesCard('2'), isFalse);
      expect(InversionEquip.cardMatches('card:q', 'q'), isTrue);
      expect(InversionEquip.cardMatches('card:q', '12'), isFalse);
      expect(InversionEquip.cardMatches('mod:2x', 'q'), isFalse);
      InversionEquip.card = null;
      InversionEquip.mod = null;
    });

    test('a score-with card is named by its number', () {
      expect(cardLabel('j', null), '11');
      expect(cardLabel('q', null), '12');
      expect(cardLabel('k', null), '13');
      expect(cardLabel('jkr', null), '0.5');
      expect(cardLabel('a', 1), '1');
      expect(cardLabel('a', 14), '14');
      expect(const TrialSpec(TrialKind.finalCard, card: 'k').label, 'Score with 13');
      expect(const TrialSpec(TrialKind.finalCard, card: 'a', aceValue: 1).label, 'Score with 1');
    });

    test('a scoring play has to use the required card', () {
      const king = TrialSpec(TrialKind.finalCard, card: 'k');
      const aceLow = TrialSpec(TrialKind.finalCard, card: 'a', aceValue: 1);
      const aceHigh = TrialSpec(TrialKind.finalCard, card: 'a', aceValue: 14);
      expect(scoringPlayUsesCard(king, const ['k'], const []), isTrue);
      expect(scoringPlayUsesCard(king, const ['q', '2'], const []), isFalse);
      expect(scoringPlayUsesCard(king, const ['k', '2'], const []), isTrue);
      expect(scoringPlayUsesCard(aceLow, const ['a'], const [1]), isTrue);
      expect(scoringPlayUsesCard(aceLow, const ['a'], const [14]), isFalse);
      expect(scoringPlayUsesCard(aceHigh, const ['4', 'a'], const [14]), isTrue);
      expect(trialObjectiveMet(king, scoredWithMod: false, finalPlayOk: true), isTrue);
      expect(trialObjectiveMet(king, scoredWithMod: false, finalPlayOk: false), isFalse);
      expect(
        trialObjectiveMet(const TrialSpec(TrialKind.modifierPoint, modifier: '2x'), scoredWithMod: false, finalPlayOk: true),
        isFalse,
      );
      expect(
        trialObjectiveMet(const TrialSpec(TrialKind.modifierPoint, modifier: '2x'), scoredWithMod: true, finalPlayOk: false),
        isTrue,
      );
      expect(trialObjectiveMet(const TrialSpec(TrialKind.twoStocks), scoredWithMod: false, finalPlayOk: false), isTrue);
    });

    test('finish-condition trials only look at the final play', () {
      const mod = TrialSpec(TrialKind.finishWithMod);
      const plus = TrialSpec(TrialKind.finishWithPlusMinus);
      const doubles = TrialSpec(TrialKind.finishByDoubling);
      const halves = TrialSpec(TrialKind.finishByHalving);
      const matching = TrialSpec(TrialKind.finishByMatching);
      expect(mod.label, 'Finish with a mod');
      expect(plus.label, 'Finish with a +/−');
      expect(doubles.label, 'Finish by doubling');
      expect(halves.label, 'Finish by halving');
      expect(matching.label, 'Finish by matching');
      expect(isFinishConditionTrial(TrialKind.finishWithMod), isTrue);
      expect(isFinishConditionTrial(TrialKind.plusMinusOnly), isFalse);
      expect(finishPlaySatisfied(mod, modifier: '2x', ops: const []), isTrue);
      expect(finishPlaySatisfied(mod, modifier: null, ops: const []), isFalse);
      expect(finishPlaySatisfied(plus, modifier: null, ops: const ['+']), isTrue);
      expect(finishPlaySatisfied(plus, modifier: null, ops: const []), isFalse);
      expect(finishPlaySatisfied(doubles, modifier: null, ops: const [], relation: FieldPlayRelation.doubled), isTrue);
      expect(finishPlaySatisfied(doubles, modifier: null, ops: const [], relation: FieldPlayRelation.halved), isFalse);
      expect(finishPlaySatisfied(halves, modifier: null, ops: const [], relation: FieldPlayRelation.halved), isTrue);
      expect(finishPlaySatisfied(matching, modifier: null, ops: const [], relation: FieldPlayRelation.matched), isTrue);
      expect(finishPlaySatisfied(matching, modifier: null, ops: const [], relation: FieldPlayRelation.doubled), isFalse);
      expect(trialObjectiveMet(doubles, scoredWithMod: false, finalPlayOk: true), isTrue);
      expect(trialObjectiveMet(doubles, scoredWithMod: false, finalPlayOk: false), isFalse);
      expect(playGrantsTrialPrize(doubles, modifier: null, ops: const [], relation: FieldPlayRelation.halved), isTrue);
    });

    test('XS mods deals the fixed dual +/- set', () {
      expect(const TrialSpec(TrialKind.xsMods).label, 'XS mods');
      expect(TrialSpec.xsModifiers, ['±0.5', '±1', '±2']);
      expect(trialCompletionId(const TrialSpec(TrialKind.xsMods)), 'xsMods');
      expect(plusMinusAmount('±0.5'), 0.5);
      expect(plusMinusAmount('±1'), 1);
      expect(plusMinusAmount('±2'), 2);
      expect(plusMinusAmount('±4'), 4);
      expect(pmReachesField(3.5, 8, 0.5), isTrue); // 4 halves 8
      expect(pmReachesField(3, 8, 1), isTrue); // 4 halves 8
      expect(pmReachesField(14, 8, 2), isTrue); // 16 doubles 8
      expect(pmReachesField(5, 8, 2), isFalse);
      expect(isValueModifier('±0.5'), isTrue);
      expect(isValueModifier('±1'), isTrue);
      expect(isValueModifier('±2'), isTrue);
    });

    test('XL mods deals three large +/- mods from its own pool', () {
      expect(const TrialSpec(TrialKind.xlMods).label, 'XL mods');
      expect(TrialSpec.xlModifiers, hasLength(14));
      expect(TrialSpec.xlModifiers, containsAll(['+5', '+11', '-5', '-11', '+7', '-9']));
      expect(TrialSpec.xlModifiers, isNot(contains('+3')));
      expect(TrialSpec.xlModifiers, isNot(contains('2x')));
      expect(isValueModifier('+7'), isTrue);
      expect(isValueModifier('-10'), isTrue);
      expect(isValueModifier('mulligan'), isFalse);
      expect(applyModifierValue(4, '+7'), 11);
      expect(applyModifierValue(14, '-6'), 8);
      expect(applyModifierValue(5, '2x'), 10);
      expect(applyModifierValue(5, '-0.5'), 4.5);
    });

    test('3X Arcade rolls up to two gimmicks and may rewrite Binary faces', () {
      expect(ArcadeGimmick.values, hasLength(6));
      final always = rollArcadeDealtCard('7', Random(1), chance: 1.0, max: 2);
      expect(always.gimmicks, hasLength(2));
      expect(always.gimmicks.length, lessThanOrEqualTo(kArcadeGimmickMax));
      if (always.gimmicks.contains(ArcadeGimmick.binary)) {
        expect(isBinaryCard(always.card), isTrue);
      } else {
        expect(always.card, '7');
      }
      final never = rollArcadeDealtCard('9', Random(2), chance: 0.0);
      expect(never.gimmicks, isEmpty);
      expect(never.card, '9');
      var binaryHits = 0;
      for (var seed = 0; seed < 200; seed++) {
        final dealt = rollArcadeDealtCard('5', Random(seed), chance: 1.0, max: 1);
        expect(dealt.gimmicks, hasLength(1));
        if (dealt.gimmicks.contains(ArcadeGimmick.binary)) {
          binaryHits++;
          expect(isBinaryCard(dealt.card), isTrue);
        }
      }
      expect(binaryHits, greaterThan(0));
    });

    test('single-card gimmicks can tack two extra copies onto a deck', () {
      expect(isSingleCardGimmick(TrialKind.charmed), isTrue);
      expect(isSingleCardGimmick(TrialKind.hexed), isTrue);
      expect(isSingleCardGimmick(TrialKind.chaotic), isTrue);
      expect(isSingleCardGimmick(TrialKind.rushed), isTrue);
      expect(isSingleCardGimmick(TrialKind.winged), isTrue);
      expect(isSingleCardGimmick(TrialKind.rushedOdds), isFalse);
      expect(isSingleCardGimmick(TrialKind.wingedEvens), isFalse);
      expect(singleCardGimmickRank(const TrialSpec(TrialKind.winged, card: '9')), '9');
      expect(singleCardGimmickRank(const TrialSpec(TrialKind.wingedEvens)), isNull);
      for (final seed in [1, 7, 19]) {
        final boosted = withExtraRankCopies(
          ['2', '2', '2', '2', '2', '3', '3'],
          '2',
          random: Random(seed),
        );
        expect(boosted.where((c) => c == '2'), hasLength(7));
        expect(boosted, hasLength(9));
      }
    });

    test('XL cards deck mixes grey highs into a near-normal sized deck', () {
      expect(const TrialSpec(TrialKind.xlCards).label, 'XL cards');
      expect(TrialSpec.xlCardRanks, ['15', '16', '17', '18', '19', '20']);
      expect(isXlCardRank('17'), isTrue);
      expect(isXlCardRank('k'), isFalse);
      for (final seed in [1, 7, 19]) {
        final deck = xlCardsDeck(Random(seed));
        expect(deck, hasLength(73));
        for (final rank in TrialSpec.xlCardRanks) {
          expect(deck.where((c) => c == rank), hasLength(3));
        }
        expect(deck.where((c) => c == 'a'), hasLength(4));
        expect(deck.where((c) => c == '7'), hasLength(4));
        expect(deck.where((c) => c == 'jkr'), hasLength(3));
        expect(deck.where((c) => c == '10'), hasLength(4));
      }
    });

    test('Binary trials merge a pair into ten hybrids and flip with the clock', () {
      for (final pair in TrialSpec.binaryPairs) {
        final spec = TrialSpec(TrialKind.binary, card: pair.$1);
        expect(spec.label, 'Binary ${binaryPairLabel(pair.$1)}');
        expect(trialCompletionId(spec), 'binary:${pair.$1}');
        expect(binaryPairLabel(pair.$1), '${cardLabel(pair.$1, null)}/${cardLabel(pair.$2, null)}');
        final hybrid = binaryCardId(pair.$1, pair.$2);
        expect(isBinaryCard(hybrid), isTrue);
        expect(binaryFaceAt(hybrid, 6), pair.$1);
        expect(binaryFaceAt(hybrid, 5), pair.$2);
        expect(binaryFaceAt(hybrid, 0), pair.$1);
        final stripsJoker = pair.$1 == 'jkr' || pair.$2 == 'jkr';
        final stripsAce = pair.$1 == 'a' || pair.$2 == 'a' || pair.$1 == '1' || pair.$2 == '1' || pair.$1 == '14' || pair.$2 == '14';
        for (final seed in [1, 7, 19]) {
          final deck = binaryDeck(pair.$1, pair.$2, Random(seed));
          expect(deck.where((c) => c == hybrid), hasLength(10));
          expect(deck.where((c) => c == pair.$1), isEmpty);
          expect(deck.where((c) => c == pair.$2), isEmpty);
          expect(deck.where((c) => c == 'jkr'), stripsJoker ? isEmpty : hasLength(3));
          expect(deck.where((c) => c == 'a'), stripsAce ? isEmpty : hasLength(5));
        }
      }
      expect(const TrialSpec(TrialKind.binary, card: 'jkr').label, 'Binary 0.5/1');
      expect(const TrialSpec(TrialKind.binary, card: 'k').label, 'Binary 13/14');
      expect(binaryAiFaces('bin:2:10'), ['2', '10']);
      expect(binaryAiFaces('bin:jkr:1'), ['jkr', '1']);
      expect(binaryAiFaces('bin:k:14'), ['k', '14']);
      expect(binaryAiFaces('7'), isEmpty);

      expect(climbFaceAt('7', TrialKind.ascendingOdds, 0), '7');
      expect(climbFaceAt('7', TrialKind.ascendingOdds, 1), '8');
      expect(climbFaceAt('7', TrialKind.ascendingOdds, 6), 'k'); // caps at 13
      expect(climbFaceAt('8', TrialKind.ascendingOdds, 3), '8'); // evens untouched
      expect(climbFaceAt('8', TrialKind.ascendingEvens, 2), '10');
      expect(climbFaceAt('q', TrialKind.ascendingEvens, 5), '14'); // caps at 14
      expect(climbFaceAt('9', TrialKind.descendingOdds, 2), '7');
      expect(climbFaceAt('3', TrialKind.descendingOdds, 5), '1'); // floor 1
      expect(climbFaceAt('6', TrialKind.descendingEvens, 3), '3');
      expect(climbFaceAt('4', TrialKind.descendingEvens, 5), '2'); // floor 2
      expect(climbFaceAt('a', TrialKind.ascendingOdds, 3), 'a'); // ace excluded
      expect(climbFaceAt('jkr', TrialKind.ascendingEvens, 3), 'jkr');
      expect(const TrialSpec(TrialKind.ascendingOdds).label, 'Ascending Odds');
      expect(const TrialSpec(TrialKind.descendingEvens).label, 'Descending Evens');
      expect(kTrialCompletionIds, containsAll([
        'binary:2',
        'binary:3',
        'binary:4',
        'binary:5',
        'binary:6',
        'binary:jkr',
        'binary:k',
      ]));
    });

    test('Chaotic trials cycle 0.5↔14 and mark one rank per trial', () {
      for (final rank in TrialSpec.uniqueCardRanks) {
        final spec = TrialSpec(TrialKind.chaotic, card: rank);
        expect(spec.label, 'Chaotic ${hexedCardLabel(rank)}');
        expect(trialCompletionId(spec), 'chaotic:$rank');
        expect(chaoticRank(spec), rank);
        expect(isChaoticRankCard(rank, rank), isTrue);
      }
      expect(const TrialSpec(TrialKind.chaotic, card: 'jkr').label, 'Chaotic 0.5');
      expect(const TrialSpec(TrialKind.chaotic, card: 'a').label, 'Chaotic 1(4)');
      expect(chaoticFaceAt(0), 'jkr');
      expect(chaoticFaceAt(1), '1');
      expect(chaoticFaceAt(7), '7');
      expect(chaoticFaceAt(14), '14');
      expect(chaoticFaceAt(15), 'k');
      expect(chaoticFaceAt(27), '1');
      expect(chaoticFaceAt(28), 'jkr');
      expect(kChaoticFaces, hasLength(15));
      expect(kChaoticStepDuration, const Duration(milliseconds: 200));
      expect(
        kTrialCompletionIds.where((id) => id.startsWith('chaotic:')),
        hasLength(TrialSpec.uniqueCardRanks.length),
      );
    });
  });

  group('Lucky Mode', () {
    test('deals four prize cards and rolls two distinct effect kinds', () {
      expect(kLuckyStocks, 4);
      final rng = Random(7);
      final seenKinds = <LuckyEffectKind>{};
      var sameRank = false;
      for (var i = 0; i < 400; i++) {
        final effects = rollLuckyEffects(rng);
        expect(effects, hasLength(2));
        expect(effects[0].kind, isNot(effects[1].kind));
        for (final effect in effects) {
          seenKinds.add(effect.kind);
          if (effect.kind == LuckyEffectKind.binary) {
            expect(binaryPairFor(effect.card), isNotNull);
          } else {
            expect(TrialSpec.uniqueCardRanks, contains(effect.card));
          }
        }
        if (effects[0].card == effects[1].card) sameRank = true;
      }
      expect(seenKinds, LuckyEffectKind.values.toSet());
      expect(sameRank, isTrue);
      final roundTrip = luckyEffectsFromFirebase(
        luckyEffectsToFirebase([
          const LuckyEffect(LuckyEffectKind.chaotic, '10'),
          const LuckyEffect(LuckyEffectKind.hexed, '3'),
        ]),
      );
      expect(roundTrip.map((e) => e.label).toList(), ['Chaotic 10', 'Hexed 3']);
      final legacy = luckyEffectsFromFirebase({'charmed': '9', 'hexed': 'a'});
      expect(legacy.map((e) => e.label).toList(), ['Charmed 9', 'Hexed 1(4)']);
    });

    testWidgets('a card both charmed and hexed is painted split', (tester) async {
      HexedCard.rank = '5';
      CharmedCard.rank = '5';
      addTearDown(() {
        HexedCard.rank = null;
        CharmedCard.rank = null;
      });
      Future<bool?> splitFor(String value) async {
        await tester.pumpWidget(MaterialApp(
          home: SizedBox(width: 88, height: 126, child: TactileCardFace(value: value)),
        ));
        final painters = tester
            .widgetList<CustomPaint>(find.byType(CustomPaint))
            .map((c) => c.painter)
            .where((p) => p.runtimeType.toString() == '_CardFacePainter');
        return painters.isEmpty ? null : (painters.first as dynamic).split as bool;
      }

      expect(await splitFor('5'), isTrue);
      expect(await splitFor('6'), isFalse);
      CharmedCard.rank = '6';
      expect(await splitFor('5'), isFalse);
    });
  });
  group('Trials match', () {
    setUp(() {
      GameVisuals.current = VisualTheme.tactile;
      GameVisuals.ambientMotion = false;
    });

    Future<void> pumpHome(WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({'hasCompletedTutorial': true});
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MyApp());
      await tester.pump(const Duration(milliseconds: 500));
    }

    Future<void> tearDownApp(WidgetTester tester) async {
      HexedCard.rank = null;
      CharmedCard.rank = null;
      ChaoticCard.rank = null;
      RushedCard.rank = null;
      WingedCard.rank = null;
      RushedCard.allOdds = false;
      WingedCard.allEvens = false;
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    }

    dynamic game(WidgetTester tester) => tester.state(find.byType(GameScreen));

    Future<void> tapSlab(WidgetTester tester, Finder finder) async {
      await tester.tap(finder);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 400));
    }

    Future<void> settleDeal(WidgetTester tester) async {
      for (var i = 0; i < 22; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('every 5th regular streak trial rolls a compatible 2X pair', (tester) async {
      await pumpHome(tester);
      final st = game(tester);

      st.trialsStreak = 4; // next round is trial #5
      st.beginTrialForTest(keepStreak: true);
      await settleDeal(tester);
      expect(st.trialsStreak, 4);
      expect(st.activeTrialsForTest, hasLength(2));
      expect(
        trialsCompatible(st.activeTrialsForTest[0], st.activeTrialsForTest[1]),
        isTrue,
      );
      expect(st.activeTrialsForTest[0].kind, isNot(st.activeTrialsForTest[1].kind));
      expect(find.textContaining(st.activeTrialsForTest[0].label), findsWidgets);
      expect(find.textContaining(st.activeTrialsForTest[1].label), findsWidgets);

      st.trialsStreak = 5; // next round is trial #6 — single
      st.beginTrialForTest(keepStreak: true);
      await settleDeal(tester);
      expect(st.activeTrialsForTest, hasLength(1));

      st.trialsStreak = 9; // next round is trial #10
      st.beginTrialForTest(keepStreak: true);
      await settleDeal(tester);
      expect(st.activeTrialsForTest, hasLength(2));
      expect(
        trialsCompatible(st.activeTrialsForTest[0], st.activeTrialsForTest[1]),
        isTrue,
      );

      st.beginTrialForTest(keepStreak: false); // fresh run → trial #1
      await settleDeal(tester);
      expect(st.trialsStreak, 0);
      expect(st.activeTrialsForTest, hasLength(1));
      await tearDownApp(tester);
    });

    testWidgets(
        '2X Trials every 5th round rolls three mutually compatible trials',
        (tester) async {
      await pumpHome(tester);
      final st = game(tester);
      st.setDoubledTrialsModeForTest(true);

      st.beginTrialForTest(keepStreak: false); // round #1 → pair
      await settleDeal(tester);
      expect(st.activeTrialsForTest, hasLength(2));
      expect(
        trialsCompatible(st.activeTrialsForTest[0], st.activeTrialsForTest[1]),
        isTrue,
      );

      st.trialsStreak = 4; // next round is trial #5 → triple
      st.beginTrialForTest(keepStreak: true);
      await settleDeal(tester);
      expect(st.activeTrialsForTest, hasLength(3));
      expect(trialsMutuallyCompatible(st.activeTrialsForTest), isTrue);
      expect(
        st.activeTrialsForTest.map((s) => s.kind).toSet(),
        hasLength(3),
      );
      for (final spec in st.activeTrialsForTest) {
        expect(find.textContaining(spec.label), findsWidgets);
      }

      st.trialsStreak = 5; // round #6 → back to pair
      st.beginTrialForTest(keepStreak: true);
      await settleDeal(tester);
      expect(st.activeTrialsForTest, hasLength(2));

      st.trialsStreak = 9; // round #10 → triple again
      st.beginTrialForTest(keepStreak: true);
      await settleDeal(tester);
      expect(st.activeTrialsForTest, hasLength(3));
      expect(trialsMutuallyCompatible(st.activeTrialsForTest), isTrue);
      await tearDownApp(tester);
    });

    testWidgets('swiping right on Trials enables 3X Trials mode', (tester) async {
      await pumpHome(tester);
      final trials = find.byKey(const ValueKey('tactile-home-trials'));
      expect(find.text('Trials'), findsOneWidget);
      expect(find.text('3X Trials'), findsNothing);
      await tester.fling(trials, const Offset(120, 0), 800);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('3X Trials'), findsOneWidget);
      await tester.fling(trials, const Offset(-120, 0), 800);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Trials'), findsOneWidget);
      expect(find.text('3X Trials'), findsNothing);
      await tearDownApp(tester);
    });

    testWidgets('swiping right on Arcade enables 3X Arcade mode', (tester) async {
      await pumpHome(tester);
      final arcade = find.byKey(const ValueKey('tactile-home-arcade'));
      expect(find.text('Arcade'), findsOneWidget);
      expect(find.text('3X Arcade'), findsNothing);
      final before = tester.widget<TactileSlabButton>(arcade);
      expect(before.color, TactilePalette.sky);
      expect(before.splitColor, isNull);
      await tester.fling(arcade, const Offset(120, 0), 800);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('3X Arcade'), findsOneWidget);
      final on = tester.widget<TactileSlabButton>(arcade);
      expect(on.color, TactilePalette.arcade3xOrange);
      expect(on.splitColor, TactilePalette.sky);
      expect(game(tester).tripledArcadeModeForTest, isTrue);
      await tester.fling(arcade, const Offset(-120, 0), 800);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Arcade'), findsOneWidget);
      expect(find.text('3X Arcade'), findsNothing);
      expect(game(tester).tripledArcadeModeForTest, isFalse);
      await tearDownApp(tester);
    });

    testWidgets('Arcade Hexed miss that zeroes the clock ends the run', (tester) async {
      await pumpHome(tester);
      final st = game(tester);
      st.setTripledArcadeModeForTest(true);
      await tester.tap(find.byKey(const ValueKey('tactile-home-arcade')));
      await settleDeal(tester);
      st.turnTimer?.cancel();
      st.timerSeconds = 1;
      st.field
        ..clear()
        ..add('8');
      st.fieldPlayedByPlayer
        ..clear()
        ..add(true);
      st.playerHand
        ..clear()
        ..addAll(['3', '5']);
      st.playerArcadeGimmicks
        ..clear()
        ..addAll([
          {ArcadeGimmick.hexed},
          <ArcadeGimmick>{},
        ]);
      st.isPlayerTurn = true;
      st.setState(() {});
      st.selectedIndices
        ..clear()
        ..add(0);
      await st.playSelectedCards();
      expect(st.gameOver, isTrue);
      expect(st.timerSeconds, 0);
      expect(st.message, "Time's Up!");
      await tearDownApp(tester);
    });

    testWidgets('Arcade ends after 3 non-scoring plays stuck at 1 second', (tester) async {
      await pumpHome(tester);
      await tester.tap(find.byKey(const ValueKey('tactile-home-arcade')));
      await settleDeal(tester);
      final st = game(tester);
      st.turnTimer?.cancel();
      st.timerSeconds = 1;
      st.field
        ..clear()
        ..add('8');
      st.fieldPlayedByPlayer
        ..clear()
        ..add(true);
      st.playerHand
        ..clear()
        ..addAll(['3', '5']);
      st.playerArcadeGimmicks
        ..clear()
        ..addAll([<ArcadeGimmick>{}, <ArcadeGimmick>{}]);
      st.isPlayerTurn = true;
      st.setState(() {});

      for (var i = 0; i < 2; i++) {
        st.timerSeconds = 1;
        st.playerHand
          ..clear()
          ..addAll(['3', '5']);
        st.selectedIndices
          ..clear()
          ..add(0);
        await st.playSelectedCards();
        expect(st.gameOver, isFalse);
        expect(st.arcadeOneSecondMissStreakForTest, i + 1);
        st.turnTimer?.cancel();
        // Drop the queued AI turn so the next miss stays on the player.
        st.invalidateOpponentTurnsForTest();
        st.isPlayerTurn = true;
        st.setState(() {});
      }
      st.timerSeconds = 1;
      st.playerHand
        ..clear()
        ..addAll(['3', '5']);
      st.selectedIndices
        ..clear()
        ..add(0);
      await st.playSelectedCards();
      expect(st.gameOver, isTrue);
      expect(st.message, "Time's Up!");
      await tearDownApp(tester);
    });

    testWidgets('3X Arcade deals tagged hands and rushes the clock', (tester) async {
      await pumpHome(tester);
      final st = game(tester);
      st.setTripledArcadeModeForTest(true);
      await tester.tap(find.byKey(const ValueKey('tactile-home-arcade')));
      await settleDeal(tester);
      expect(st.gameMode, 'arcade');
      expect(st.playerHand, hasLength(2));
      expect(st.playerArcadeGimmicksForTest, hasLength(2));
      // Force a rushed card so the shared clock ticks twice as fast.
      st.playerArcadeGimmicksForTest[0] = {ArcadeGimmick.rushed};
      st.turnTimer?.cancel();
      st.timerSeconds = 10;
      st.startTimer();
      await tester.pump(const Duration(milliseconds: 500));
      expect(st.timerSeconds, 9);
      await tester.pump(const Duration(milliseconds: 500));
      expect(st.timerSeconds, 8);
      st.turnTimer?.cancel();
      await tearDownApp(tester);
    });

    testWidgets(
        'Arcade Winged mulligan leaves the turn swipe-down mulligan available',
        (tester) async {
      await pumpHome(tester);
      final st = game(tester);
      st.setTripledArcadeModeForTest(true);
      await tester.tap(find.byKey(const ValueKey('tactile-home-arcade')));
      await settleDeal(tester);
      st.turnTimer?.cancel();
      st.playerHand
        ..clear()
        ..addAll(['8', '4']);
      st.playerArcadeGimmicks
        ..clear()
        ..addAll([
          {ArcadeGimmick.winged},
          <ArcadeGimmick>{},
        ]);
      st.playerDrawPile
        ..clear()
        ..addAll(['2', '3', '5', '6']);
      st.isPlayerTurn = true;
      st.hasShuffledThisTurn = false;
      st.setState(() {});

      await st.handleWingedMulliganForTest(0);
      await tester.pump(const Duration(milliseconds: 250));
      expect(st.playerHand[0], isNot('8'));
      expect(st.playerDrawPile, contains('8'));
      expect(st.hasShuffledThisTurn, isFalse);
      expect(st.playerHand[1], '4');

      // Force a plain replacement so the once-per-turn Arcade shuffle is next.
      st.playerHand[0] = '6';
      st.playerArcadeGimmicks[0] = <ArcadeGimmick>{};
      final beforeShuffle = List<String>.from(st.playerHand);
      await st.handleArcadeCardShuffleForTest(1);
      await tester.pump(const Duration(milliseconds: 250));
      expect(st.hasShuffledThisTurn, isTrue);
      expect(st.playerHand[1], isNot(beforeShuffle[1]));
      expect(st.message, isNot("Already shuffled this turn!"));
      await tearDownApp(tester);
    });

    testWidgets(
        'Arcade turn mulligan still allows Winged swipe-down afterward',
        (tester) async {
      await pumpHome(tester);
      final st = game(tester);
      st.setTripledArcadeModeForTest(true);
      await tester.tap(find.byKey(const ValueKey('tactile-home-arcade')));
      await settleDeal(tester);
      st.turnTimer?.cancel();
      st.playerHand
        ..clear()
        ..addAll(['5', '3']);
      st.playerArcadeGimmicks
        ..clear()
        ..addAll([<ArcadeGimmick>{}, <ArcadeGimmick>{}]);
      st.isPlayerTurn = true;
      st.hasShuffledThisTurn = false;
      st.setState(() {});

      await st.handleArcadeCardShuffleForTest(0);
      await tester.pump(const Duration(milliseconds: 250));
      expect(st.hasShuffledThisTurn, isTrue);

      // The shuffle can deal a Winged card; that Winged mulligan is still free.
      st.playerHand[0] = '8';
      st.playerArcadeGimmicks[0] = {ArcadeGimmick.winged};
      st.playerDrawPile
        ..clear()
        ..addAll(['2', '3', '4', '5']);
      await st.handleWingedMulliganForTest(0);
      await tester.pump(const Duration(milliseconds: 250));
      expect(st.playerHand[0], isNot('8'));
      expect(st.playerDrawPile, contains('8'));
      expect(st.hasShuffledThisTurn, isTrue,
          reason: 'Winged mulligan must not clear the turn shuffle latch');
      await tearDownApp(tester);
    });

    testWidgets('2X trial clear credits both gallery win counts', (tester) async {
      await pumpHome(tester);
      final st = game(tester);
      st.loadTrial(
        const TrialSpec(TrialKind.fourSeconds),
        extra: const TrialSpec(TrialKind.highs),
        streak: 0,
      );
      await settleDeal(tester);
      await tapSlab(tester, find.byKey(const ValueKey('tactile-trial-go')));
      expect(find.textContaining('4 seconds'), findsWidgets);
      expect(find.textContaining('Highs only'), findsWidgets);
      st.turnTimer?.cancel();
      st.playerPrizeCards.clear();
      st.checkForWin();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(st.trialWinCounts['fourSeconds'], 1);
      expect(st.trialWinCounts['highs'], 1);
      expect(st.completedTrials, containsAll(['fourSeconds', 'highs']));
      expect(st.trialWins, 1);
      await tearDownApp(tester);
    });

    testWidgets('the Trials button opens a Sharp challenge and parks the condition up top', (tester) async {
      await pumpHome(tester);
      await tapSlab(tester, find.byKey(const ValueKey('tactile-home-trials')));
      expect(find.byKey(const ValueKey('tactile-trial-go')), findsOneWidget);
      expect(find.byKey(const ValueKey('tactile-home-difficulty')), findsNothing);
      expect(find.byKey(const ValueKey('tactile-home-play')), findsNothing);
      final chip = find.byKey(const ValueKey('tactile-trial-chip'));
      final chipText = tester.widget<Text>(find.descendant(of: chip, matching: find.byType(Text)));
      final label = chipText.data ?? chipText.textSpan?.toPlainText();
      expect(label, isNotNull);
      expect(find.text(label!), findsWidgets);
      expect(game(tester).gameMode, 'trials');
      expect(game(tester).aiDifficulty, 3);
      expect(game(tester).trialsStreak, 0);
      expect(find.text(': 0'), findsOneWidget);

      await tapSlab(tester, find.byKey(const ValueKey('tactile-trial-go')));
      expect(find.byKey(const ValueKey('tactile-trial-go')), findsNothing);
      expect(find.byKey(const ValueKey('tactile-trial-chip')), findsOneWidget);
      final expectedClock = label == '2 seconds'
          ? 2
          : label == '3 seconds'
              ? 3
              : label == '4 seconds'
                  ? 4
                  : label == '30-second countdown'
                      ? 30
                      : label == '20-second countdown'
                          ? 20
                          : label == '25-second countdown'
                              ? 25
                              : 6;
      expect(game(tester).timerSeconds, expectedClock);
      await tearDownApp(tester);
    });

    testWidgets('a previously completed trial tints both condition boxes seafoam', (tester) async {
      await pumpHome(tester);
      final st = game(tester);
      const evens = TrialSpec(TrialKind.evens);

      Color fillOf(Key key) => tester.widget<TactilePanel>(find.byKey(key)).color;

      st.loadTrial(evens);
      await tester.pump();
      expect(fillOf(const ValueKey('tactile-trial-briefing')), TactilePalette.cream);
      expect(fillOf(const ValueKey('tactile-trial-chip')), TactilePalette.cream);

      await tapSlab(tester, find.byKey(const ValueKey('tactile-trial-go')));
      expect(find.byKey(const ValueKey('tactile-trial-briefing')), findsNothing);
      expect(fillOf(const ValueKey('tactile-trial-chip')), TactilePalette.cream);

      // Completing mid-run must not retint this run's chip.
      st.completedTrials.add('evens');
      await tester.pump();
      expect(fillOf(const ValueKey('tactile-trial-chip')), TactilePalette.cream);

      st.loadTrial(evens);
      await tester.pump();
      expect(fillOf(const ValueKey('tactile-trial-briefing')), TactilePalette.trialCompleteFill);
      expect(fillOf(const ValueKey('tactile-trial-chip')), TactilePalette.trialCompleteFill);

      await tapSlab(tester, find.byKey(const ValueKey('tactile-trial-go')));
      expect(fillOf(const ValueKey('tactile-trial-chip')), TactilePalette.trialCompleteFill);
      await tearDownApp(tester);
    });

    testWidgets('first-time trial clear fills the whole pill seafoam and shakes it', (tester) async {
      await pumpHome(tester);
      final st = game(tester);
      Color fillOf(Key key) => tester.widget<TactilePanel>(find.byKey(key)).color;

      st.loadTrial(const TrialSpec(TrialKind.noModifiers), streak: 0);
      await settleDeal(tester);
      await tapSlab(tester, find.byKey(const ValueKey('tactile-trial-go')));
      expect(fillOf(const ValueKey('tactile-trial-chip')), TactilePalette.cream);

      st.turnTimer?.cancel();
      st.playerPrizeCards.clear();
      st.checkForWin();
      await tester.pump();
      expect(st.winner, 'player');
      expect(st.completedTrials, contains('noModifiers'));
      expect(fillOf(const ValueKey('tactile-trial-chip')), TactilePalette.trialCompleteFill);
      await tester.pump(const Duration(milliseconds: 16));
      expect(st.trialFirstClearShakeForTest, greaterThan(0));
      await tester.pump(const Duration(milliseconds: 320));
      expect(st.trialFirstClearShakeForTest, 1);
      expect(fillOf(const ValueKey('tactile-trial-chip')), TactilePalette.trialCompleteFill);
      await tearDownApp(tester);
    });

    testWidgets('card gimmick trials deal two extra copies of the affected rank', (tester) async {
      await pumpHome(tester);
      final st = game(tester);
      for (final kind in [
        TrialKind.charmed,
        TrialKind.hexed,
        TrialKind.chaotic,
        TrialKind.rushed,
        TrialKind.winged,
      ]) {
        st.loadTrial(TrialSpec(kind, card: '7'));
        await settleDeal(tester);
        expect(st.fullDeck.where((c) => c == '7'), hasLength(7));
        expect(st.fullDeck, hasLength(70));
        expect(st.playerDeck, hasLength(34));
        expect(st.opponentDeck, hasLength(34));
      }
      st.loadTrial(const TrialSpec(TrialKind.winged, card: 'jkr'));
      await settleDeal(tester);
      expect(st.fullDeck.where((c) => c == 'jkr'), hasLength(5));

      st.loadTrial(const TrialSpec(TrialKind.charmed, card: '8'),
          extra: const TrialSpec(TrialKind.evens));
      await settleDeal(tester);
      // Evens deals ~5 eights (one non-ace may be dropped); gimmick adds two more.
      expect(st.playerDeck.length, 36);
      expect(st.playerDeck.where((c) => c == '8').length, greaterThanOrEqualTo(6));
      await tearDownApp(tester);
    });

    testWidgets('a loaded trial deals its rule and keeps the Sharp streak alone', (tester) async {
      await pumpHome(tester);
      final st = game(tester);
      st.winStreak = 4;
      st.loadTrial(const TrialSpec(TrialKind.evens));
      await settleDeal(tester);
      final List<String> deck = List<String>.from(st.playerDeck);
      expect(deck.toSet(), TrialSpec.evenRanks.toSet());
      expect(deck, isNot(contains('jkr')));
      expect(st.opponentPrizeCards.length, 3);
      expect(st.playerPrizeCards.length, 3);

      st.loadTrial(const TrialSpec(TrialKind.twoStocks));
      await settleDeal(tester);
      expect(st.opponentPrizeCards.length, 2);
      expect(st.playerPrizeCards.length, 3);

      st.loadTrial(const TrialSpec(TrialKind.oneStock));
      await settleDeal(tester);
      expect(st.playerPrizeCards.length, 3);
      expect(st.opponentPrizeCards.length, 1);
      expect(st.playerAvailableModifiers, ['shield', 'shield', 'shield']);

      st.loadTrial(const TrialSpec(TrialKind.fourStocks));
      await settleDeal(tester);
      expect(st.playerPrizeCards.length, 4);
      expect(st.opponentPrizeCards.length, 4);
      expect(st.playerAvailableModifiers, hasLength(4));
      expect(st.opponentAvailableModifiers, hasLength(4));

      st.loadTrial(const TrialSpec(TrialKind.noModifiers));
      await settleDeal(tester);
      expect(st.playerAvailableModifiers, isEmpty);

      st.loadTrial(const TrialSpec(TrialKind.modifierPoint, modifier: '2x'));
      await settleDeal(tester);
      expect(st.playerAvailableModifiers, ['2x', '2x', '2x']);

      st.loadTrial(const TrialSpec(TrialKind.modifierPoint, modifier: 'mulligan'));
      await settleDeal(tester);
      expect(st.playerAvailableModifiers, ['mulligan', 'mulligan', 'mulligan', 'mulligan']);

      st.loadTrial(const TrialSpec(TrialKind.highs));
      await settleDeal(tester);
      expect(List<String>.from(st.playerDeck).toSet(), TrialSpec.highRanks.toSet());
      expect(List<String>.from(st.playerDeck), isNot(contains('jkr')));

      st.loadTrial(const TrialSpec(TrialKind.lows));
      await settleDeal(tester);
      expect(List<String>.from(st.playerDeck).toSet(), TrialSpec.lowRanks.toSet());
      expect(List<String>.from(st.playerDeck), contains('jkr'));

      st.loadTrial(const TrialSpec(TrialKind.countdown));
      await settleDeal(tester);
      expect(find.text('30-second countdown'), findsWidgets);
      await tapSlab(tester, find.byKey(const ValueKey('tactile-trial-go')));
      expect(st.timerSeconds, 30);
      st.timerSeconds = 17;
      st.startTimer();
      expect(st.timerSeconds, 17);
      st.turnTimer?.cancel();

      st.loadTrial(const TrialSpec(TrialKind.twoSeconds));
      await settleDeal(tester);
      await tapSlab(tester, find.byKey(const ValueKey('tactile-trial-go')));
      expect(st.timerSeconds, 2);
      expect(st.winStreak, 4);

      st.turnTimer?.cancel();
      st.playerPrizeCards.clear();
      st.checkForWin();
      await tester.pump(const Duration(milliseconds: 900));
      expect(tester.widget<TactileResultBanner>(find.byType(TactileResultBanner)).isWin, isTrue);
      expect(find.byKey(const ValueKey('trial-next')), findsOneWidget);
      expect(st.trialsStreak, 1);
      expect(st.winStreak, 4);

      await tapSlab(tester, find.byKey(const ValueKey('trial-next')));
      expect(find.byKey(const ValueKey('tactile-trial-go')), findsOneWidget);
      expect(st.trialsStreak, 1);
      expect(st.gameMode, 'trials');
      await tearDownApp(tester);
    });

    testWidgets('4 seconds and 25-second countdown use their clocks', (tester) async {
      await pumpHome(tester);
      final st = game(tester);

      st.loadTrial(const TrialSpec(TrialKind.fourSeconds));
      await settleDeal(tester);
      expect(find.text('4 seconds'), findsWidgets);
      await tapSlab(tester, find.byKey(const ValueKey('tactile-trial-go')));
      expect(st.timerSeconds, 4);
      st.turnTimer?.cancel();

      st.loadTrial(const TrialSpec(TrialKind.countdown25));
      await settleDeal(tester);
      expect(find.text('25-second countdown'), findsWidgets);
      await tapSlab(tester, find.byKey(const ValueKey('tactile-trial-go')));
      expect(st.timerSeconds, 25);
      st.timerSeconds = 11;
      st.startTimer();
      expect(st.timerSeconds, 11);
      st.turnTimer?.cancel();
      await tearDownApp(tester);
    });
    testWidgets('the 20-second countdown shares a 20s clock and times out like the 30s one', (tester) async {
      await pumpHome(tester);
      final st = game(tester);
      const twenty = TrialSpec(TrialKind.countdown20);

      st.loadTrial(twenty);
      await settleDeal(tester);
      expect(find.text('20-second countdown'), findsWidgets);
      expect(tester.widget<TactilePanel>(find.byKey(const ValueKey('tactile-trial-briefing'))).color, TactilePalette.cream);
      await tapSlab(tester, find.byKey(const ValueKey('tactile-trial-go')));
      expect(st.timerSeconds, 20);
      st.timerSeconds = 14;
      st.startTimer();
      expect(st.timerSeconds, 14);
      st.turnTimer?.cancel();

      st.completedTrials.add('countdown');
      st.loadTrial(twenty);
      await tester.pump();
      expect(tester.widget<TactilePanel>(find.byKey(const ValueKey('tactile-trial-briefing'))).color, TactilePalette.cream);
      st.completedTrials.add('countdown20');
      st.loadTrial(twenty);
      await tester.pump();
      expect(tester.widget<TactilePanel>(find.byKey(const ValueKey('tactile-trial-briefing'))).color, TactilePalette.trialCompleteFill);
      expect(tester.widget<TactilePanel>(find.byKey(const ValueKey('tactile-trial-chip'))).color, TactilePalette.trialCompleteFill);

      await tapSlab(tester, find.byKey(const ValueKey('tactile-trial-go')));
      await settleDeal(tester);
      st.turnTimer?.cancel();
      st.playerPrizeCards
        ..clear()
        ..addAll(['p', 'p', 'p']);
      st.opponentPrizeCards
        ..clear()
        ..addAll(['p']);
      st.timerSeconds = 1;
      st.gameOver = false;
      st.winner = null;
      st.isPlayerTurn = true;
      st.startTimer();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 900));
      expect(st.timerSeconds, lessThanOrEqualTo(0));
      expect(st.gameOver, isTrue);
      expect(tester.widget<TactileResultBanner>(find.byType(TactileResultBanner)).isWin, isFalse);
      await tearDownApp(tester);
    });

    testWidgets('odds show a fixed 1 and evens a fixed 14', (tester) async {
      await pumpHome(tester);
      final st = game(tester);

      Future<void> showAce(TrialKind kind) async {
        st.loadTrial(TrialSpec(kind));
        await settleDeal(tester);
        await tapSlab(tester, find.byKey(const ValueKey('tactile-trial-go')));
        st.turnTimer?.cancel();
        st.playerHand
          ..clear()
          ..addAll(['a', '3']);
        st.setState(() {});
        await tester.pump();
      }

      Finder faces(String label) => find.descendant(
            of: find.byType(TactileCardFace),
            matching: find.text(label),
          );

      await showAce(TrialKind.odds);
      expect(faces('1(4)'), findsNothing);
      expect(faces('1'), findsWidgets);
      await tester.fling(faces('1').first, const Offset(500, 0), 2000);
      await tester.pump();
      expect(faces('14'), findsNothing);
      expect(faces('1'), findsWidgets);

      await showAce(TrialKind.evens);
      expect(faces('1(4)'), findsNothing);
      expect(faces('1'), findsNothing);
      expect(faces('14'), findsWidgets);
      await tester.fling(faces('14').first, const Offset(-500, 0), 2000);
      await tester.pump();
      expect(faces('1'), findsNothing);
      expect(faces('14'), findsWidgets);
      await tearDownApp(tester);
    });

    testWidgets('a loss or a missed objective resets the Trials streak and Next deals another', (tester) async {
      await pumpHome(tester);
      final st = game(tester);
      st.loadTrial(const TrialSpec(TrialKind.twoStocks), streak: 3);
      await settleDeal(tester);
      expect(st.opponentPrizeCards.length, 2);
      await tapSlab(tester, find.byKey(const ValueKey('tactile-trial-go')));
      st.turnTimer?.cancel();
      st.opponentPrizeCards.clear();
      st.checkForWin();
      await tester.pump(const Duration(milliseconds: 900));
      expect(tester.widget<TactileResultBanner>(find.byType(TactileResultBanner)).isWin, isFalse);
      expect(st.trialsStreak, 0);
      await tapSlab(tester, find.byKey(const ValueKey('trial-next')));
      expect(find.byKey(const ValueKey('tactile-trial-go')), findsOneWidget);
      expect(st.trialsStreak, 0);

      st.loadTrial(const TrialSpec(TrialKind.modifierPoint, modifier: '2x'), streak: 2);
      await settleDeal(tester);
      await tapSlab(tester, find.byKey(const ValueKey('tactile-trial-go')));
      st.turnTimer?.cancel();
      st.playerPrizeCards.clear();
      st.checkForWin();
      await tester.pump(const Duration(milliseconds: 900));
      expect(tester.widget<TactileResultBanner>(find.byType(TactileResultBanner)).isWin, isFalse);
      expect(st.trialsStreak, 0);
      await tearDownApp(tester);
    });

    testWidgets('Unlocks shows locked cards and mods until that trial is won', (tester) async {
      await pumpHome(tester);
      await tapSlab(tester, find.byKey(const ValueKey('tactile-home-unlocks')));
      final page = find.byKey(const ValueKey('tactile-unlocks-page'));
      expect(page, findsOneWidget);
      expect(find.byKey(const ValueKey('unlock-tab-cardbacks')), findsOneWidget);
      expect(find.descendant(of: page, matching: find.byType(TactileCardBack)), findsOneWidget);
      expect(find.descendant(of: page, matching: find.byType(TactileLockedFace)), findsNWidgets(8));
      await tester.tap(find.byKey(const ValueKey('unlock-cardback-onyx')));
      await tester.pump();
      expect(find.text('Reach a 3 winstreak to unlock.'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const ValueKey('unlock-cardback-emerald')));
      await tester.tap(find.byKey(const ValueKey('unlock-cardback-emerald')));
      await tester.pump();
      expect(find.text('Reach a 3 Trial winstreak to unlock.'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('unlock-tab-cards')));
      await tester.pump();
      expect(find.descendant(of: page, matching: find.byType(TactileLockedFace)), findsNWidgets(14));
      expect(find.descendant(of: page, matching: find.byType(TactileCardFace)), findsNothing);
      await tester.tap(find.byKey(const ValueKey('unlock-card-k')));
      await tester.pump();
      expect(find.text('Complete Score with 13 trial'), findsOneWidget);
      final trial = tester.widget<Text>(find.text('Complete Score with 13 trial')).textSpan! as TextSpan;
      final name = trial.children!.whereType<TextSpan>().firstWhere((span) => span.text == 'Score with 13');
      expect(name.style!.fontWeight, FontWeight.w800);
      final tail = trial.children!.whereType<TextSpan>().last;
      expect(tail.text, ' trial');
      expect(tail.style?.fontWeight, isNot(FontWeight.w800));
      await tapSlab(tester, find.byKey(const ValueKey('tactile-unlocks-close')));
      expect(find.byKey(const ValueKey('tactile-unlocks-page')), findsNothing);

      final st = game(tester);
      st.loadTrial(const TrialSpec(TrialKind.finalCard, card: 'k'));
      await settleDeal(tester);
      await tapSlab(tester, find.byKey(const ValueKey('tactile-trial-go')));
      st.turnTimer?.cancel();
      st.debugSatisfyTrialObjective();
      st.playerPrizeCards.clear();
      st.checkForWin();
      await tester.pump(const Duration(milliseconds: 400));
      expect(st.unlockedInversions, contains('card:k'));

      await tester.tap(find.byTooltip('Exit to Menu'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tapSlab(tester, find.byKey(const ValueKey('tactile-home-unlocks')));
      await tester.tap(find.byKey(const ValueKey('unlock-tab-cards')));
      await tester.pump();
      final king = find.byKey(const ValueKey('unlock-card-k'));
      expect(
        tester.widget<TactileCardFace>(find.descendant(of: king, matching: find.byType(TactileCardFace))).inverted,
        isTrue,
      );
      expect(find.descendant(of: find.byKey(const ValueKey('unlock-card-2')), matching: find.byType(TactileLockedFace)), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('unlock-card-k')));
      await tester.pump();
      expect(st.equippedCard, 'card:k');
      await tester.tap(find.byKey(const ValueKey('unlock-tab-mods')));
      await tester.pump();
      expect(find.descendant(of: find.byKey(const ValueKey('unlock-mod-2x')), matching: find.byType(TactileLockedFace)), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('unlock-mod-2x')));
      await tester.pump();
      expect(st.equippedCard, 'card:k');
      expect(find.text('Complete Score with 2× trial'), findsOneWidget);
      st.unlockedInversions.add('mod:2x');
      st.setState(() {});
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('unlock-mod-2x')));
      await tester.pump();
      expect(st.equippedMod, 'mod:2x');
      expect(st.equippedCard, 'card:k');
      expect(find.byKey(const ValueKey('unlock-equipped')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('unlock-mod-2x')));
      await tester.pump();
      expect(st.equippedMod, isNull);
      expect(st.equippedCard, 'card:k');
      await tearDownApp(tester);
    });

    testWidgets('an equipped card inverts that face on the home fan', (tester) async {
      TactileHomeHero.debugInitialValues = const ['q', '10', '2'];
      addTearDown(() {
        TactileHomeHero.debugInitialValues = null;
        InversionEquip.card = null;
      });
      InversionEquip.card = 'card:q';
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: Center(child: TactileHomeHero(isMobile: true))),
      ));
      await tester.pump();

      Color big(String key, String label) {
        final text = find.descendant(
          of: find.byKey(ValueKey(key)),
          matching: find.byWidgetPredicate((w) => w is Text && w.data == label && (w.style?.fontSize ?? 0) > 16),
        );
        return tester.widget<Text>(text).style!.color!;
      }

      expect(big('tactile-home-card-0', '12'), TactilePalette.cream);
      expect(big('tactile-home-card-1', '10'), isNot(TactilePalette.cream));
    });

    testWidgets('leaving a trial drops the Trials streak', (tester) async {
      await pumpHome(tester);
      final st = game(tester);
      st.winStreak = 6;
      st.loadTrial(const TrialSpec(TrialKind.odds), streak: 5);
      await settleDeal(tester);
      // Briefing scrim covers Exit; dismiss it first, then leave.
      await tapSlab(tester, find.byKey(const ValueKey('tactile-trial-go')));
      await tapSlab(tester, find.byKey(const ValueKey('tactile-game-home')));
      expect(find.byKey(const ValueKey('tactile-home-play')), findsOneWidget);
      expect(st.trialsStreak, 0);
      expect(st.gameMode, 'ai');
      await tearDownApp(tester);
    });

    testWidgets('a Trials winstreak unlocks that cardback and keeps it after the streak resets', (tester) async {
      await pumpHome(tester);
      final st = game(tester);
      st.loadTrial(const TrialSpec(TrialKind.noModifiers), streak: 2);
      await settleDeal(tester);
      await tapSlab(tester, find.byKey(const ValueKey('tactile-trial-go')));
      st.turnTimer?.cancel();
      st.debugSatisfyTrialObjective();
      st.playerPrizeCards.clear();
      st.checkForWin();
      await tester.pump(const Duration(milliseconds: 200));
      expect(st.trialsStreak, 3);
      expect(st.unlockedEmerald, isTrue);
      expect(st.unlockedSapphire, isFalse);
      expect(find.text('Unlocked Emerald cardback!'), findsOneWidget);

      await tapSlab(tester, find.byKey(const ValueKey('trial-next')));
      await settleDeal(tester);
      await tapSlab(tester, find.byKey(const ValueKey('tactile-trial-go')));
      st.turnTimer?.cancel();
      st.opponentPrizeCards.clear();
      st.checkForWin();
      await tester.pump(const Duration(milliseconds: 200));
      expect(st.trialsStreak, 0);
      expect(st.unlockedEmerald, isTrue);
      expect((await SharedPreferences.getInstance()).getBool('unlockedEmerald'), isTrue);

      st.trialsStreak = 9;
      st.loadTrial(const TrialSpec(TrialKind.noModifiers), streak: 9);
      await settleDeal(tester);
      await tapSlab(tester, find.byKey(const ValueKey('tactile-trial-go')));
      st.turnTimer?.cancel();
      st.debugSatisfyTrialObjective();
      st.playerPrizeCards.clear();
      st.checkForWin();
      await tester.pump(const Duration(milliseconds: 200));
      expect(st.unlockedEmerald, isTrue);
      expect(st.unlockedRuby, isTrue);
      expect(st.unlockedAmetrine, isTrue);
      expect(find.text('Unlocked Ametrine cardback!'), findsOneWidget);

      await tester.tap(find.byTooltip('Exit to Menu'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tapSlab(tester, find.byKey(const ValueKey('tactile-home-unlocks')));
      await tester.ensureVisible(find.byKey(const ValueKey('unlock-cardback-sapphire')));
      expect(find.descendant(of: find.byKey(const ValueKey('unlock-cardback-sapphire')), matching: find.byType(TactileCardBack)), findsOneWidget);
      await tester.ensureVisible(find.byKey(const ValueKey('unlock-cardback-ametrine')));
      expect(find.descendant(of: find.byKey(const ValueKey('unlock-cardback-ametrine')), matching: find.byType(TactileCardBack)), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('unlock-cardback-sapphire')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(st.cardbackChoice, 'Sapphire');
      expect(st.selectedCardback, 'assets/images/cardback-sapphire.png');
      await tearDownApp(tester);
    });

    testWidgets('an equipped card inverts the player copy and leaves the opponent copy', (tester) async {
      await pumpHome(tester);
      final st = game(tester);
      st.unlockedInversions.add('card:k');
      st.equippedCard = 'card:k';
      InversionEquip.card = 'card:k';
      st.loadTrial(const TrialSpec(TrialKind.noModifiers));
      await settleDeal(tester);
      await tapSlab(tester, find.byKey(const ValueKey('tactile-trial-go')));
      st.turnTimer?.cancel();
      st.playerHand
        ..clear()
        ..addAll(['k', '2']);
      st.field
        ..clear()
        ..addAll(['k', 'k']);
      st.fieldPlayedByPlayer
        ..clear()
        ..addAll([true, false]);
      st.setState(() {});
      await tester.pump();

      final faces = find.byWidgetPredicate((w) => w is TactileCardFace && w.value == 'k');
      final colors = <Color>[];
      for (final el in faces.evaluate()) {
        final big = find.descendant(
          of: find.byElementPredicate((e) => e == el),
          matching: find.byWidgetPredicate((w) => w is Text && w.data == '13' && (w.style?.fontSize ?? 0) > 16),
        );
        colors.add(tester.widget<Text>(big).style!.color!);
      }
      expect(colors.where((c) => c == TactilePalette.cream).length, 2);
      expect(colors.where((c) => c != TactilePalette.cream).length, 1);
      await tearDownApp(tester);
    });

    Future<dynamic> startTrial(WidgetTester tester, TrialSpec spec) async {
      await pumpHome(tester);
      final st = game(tester);
      st.loadTrial(spec);
      await settleDeal(tester);
      await tapSlab(tester, find.byKey(const ValueKey('tactile-trial-go')));
      st.turnTimer?.cancel();
      return st;
    }

    void setBoard(dynamic st, {required List<String> hand, required List<String> field}) {
      st.playerHand
        ..clear()
        ..addAll(hand);
      st.field
        ..clear()
        ..addAll(field);
      st.fieldPlayedByPlayer
        ..clear()
        ..addAll(List.filled(field.length, false));
      st.fieldAceValue = null;
      st.isPlayerTurn = true;
      st.setState(() {});
    }

    testWidgets('Hexed: playing the hexed card without a double/half scores for the opponent', (tester) async {
      final st = await startTrial(tester, const TrialSpec(TrialKind.hexed, card: '3'));
      setBoard(st, hand: ['3', '5'], field: ['8']);
      expect(st.opponentPrizeCards.length, 3);
      st.selectedIndices
        ..clear()
        ..add(0);
      await st.playSelectedCards();
      expect(st.opponentPrizeCards.length, 2, reason: 'hexed 3 vs 8 is no double/half');
      expect(st.playerPrizeCards.length, 3);
      await tearDownApp(tester);
    });

    testWidgets('Hexed: a non-hexed invalid play, or a hexed double/half, costs nothing', (tester) async {
      final st = await startTrial(tester, const TrialSpec(TrialKind.hexed, card: '3'));
      setBoard(st, hand: ['5', '6'], field: ['8']);
      st.selectedIndices
        ..clear()
        ..add(0);
      await st.playSelectedCards();
      expect(st.opponentPrizeCards.length, 3);
      expect(st.playerPrizeCards.length, 3);

      setBoard(st, hand: ['4', '5'], field: ['8']);
      st.selectedIndices
        ..clear()
        ..add(0);
      await st.playSelectedCards();
      expect(st.playerPrizeCards.length, 2, reason: '4 halves 8: a normal point');
      await tearDownApp(tester);
    });

    testWidgets('Hexed: the opponent last prize ends the game as a loss', (tester) async {
      final st = await startTrial(tester, const TrialSpec(TrialKind.hexed, card: '3'));
      st.opponentPrizeCards
        ..clear()
        ..add('p');
      setBoard(st, hand: ['3', '5'], field: ['8']);
      st.selectedIndices
        ..clear()
        ..add(0);
      await st.playSelectedCards();
      expect(st.opponentPrizeCards, isEmpty);
      expect(st.gameOver, isTrue);
      expect(st.winner, isNot('player'));
      await tearDownApp(tester);
    });

    testWidgets('Binary: AI can choose either hybrid face', (tester) async {
      final st = await startTrial(tester, const TrialSpec(TrialKind.binary, card: '2'));
      st.turnTimer?.cancel();
      st.aiDifficulty = 3;
      st.isPlayerTurn = false;
      // No value mods — otherwise a random +N on 3 can outscore the hybrid 10.
      st.opponentAvailableModifiers.clear();
      st.opponentModifiers.updateAll((key, value) => true);
      st.opponentActualHand
        ..clear()
        ..addAll(['bin:2:10', '3']);
      st.opponentHand
        ..clear()
        ..addAll(['cardback', 'cardback']);
      st.field
        ..clear()
        ..add('5');
      st.fieldPlayedByPlayer
        ..clear()
        ..add(false);
      st.fieldAceValueHistory
        ..clear()
        ..add(null);
      st.setState(() {});
      st.opponentTurn();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      final fieldCards = List<String>.from(st.field as List);
      expect(fieldCards, contains('10'),
          reason: 'AI should halve 5 with the 10 face, not the frozen timer face');
      expect(fieldCards.any((c) => c.startsWith('bin:')), isFalse);

      // Player hybrids still follow the player timer, not the AI choice.
      st.isPlayerTurn = true;
      st.timerSeconds = 6;
      expect(st.cardValue('bin:2:10'), 2);
      st.timerSeconds = 5;
      expect(st.cardValue('bin:2:10'), 10);
      await tearDownApp(tester);
    });

    testWidgets('Climb: odd cards rise on the player timer and snapshot on play', (tester) async {
      final st = await startTrial(tester, const TrialSpec(TrialKind.ascendingOdds));
      expect(find.textContaining('Ascending Odds'), findsWidgets);
      st.turnTimer?.cancel();
      st.isPlayerTurn = true;
      st.startTimer(); // baseline = Sharp 6s
      st.turnTimer?.cancel();
      st.timerSeconds = 4; // elapsed 2
      setBoard(st, hand: ['7', '4'], field: []);
      st.selectedIndices
        ..clear()
        ..add(0);
      await st.playSelectedCards();
      expect(st.field.last, '9', reason: 'elapsed 2 climbs 7 → 9');
      await tearDownApp(tester);
    });

    testWidgets('Binary: both decks share ten hybrids; play freezes the face', (tester) async {
      final st = await startTrial(tester, const TrialSpec(TrialKind.binary, card: '2'));
      expect(find.textContaining('Binary'), findsWidgets);
      final dealt = [...st.playerDeck, ...st.opponentDeck];
      expect(dealt.whereType<String>().where(isBinaryCard), hasLength(10));
      expect(dealt.where((c) => c == '2' || c == '10'), isEmpty);

      st.timerSeconds = 6;
      st.isPlayerTurn = true;
      setBoard(st, hand: ['bin:2:10', '5'], field: []);
      expect(st.cardValue('bin:2:10'), 2);
      st.timerSeconds = 5;
      expect(st.cardValue('bin:2:10'), 10);

      st.selectedIndices
        ..clear()
        ..add(0);
      await st.playSelectedCards();
      expect(st.field.last, '10');
      expect(st.field.last.startsWith('bin:'), isFalse);
      await tearDownApp(tester);
    });

    testWidgets('XL cards: both sides can be dealt 15-20, painted grey', (tester) async {
      final st = await startTrial(tester, const TrialSpec(TrialKind.xlCards));
      expect(find.text('XL cards'), findsWidgets);
      expect(st.playerDeck, hasLength(34));
      expect(st.opponentDeck, hasLength(34));
      final dealt = [...st.playerDeck, ...st.opponentDeck];
      expect(dealt.whereType<String>().any(isXlCardRank), isTrue);

      await tester.pumpWidget(MaterialApp(
        home: SizedBox(
          width: 88,
          height: 126,
          child: TactileCardFace(value: '17'),
        ),
      ));
      final painters = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((c) => c.painter)
          .where((p) => p.runtimeType.toString() == '_CardFacePainter');
      expect(painters, isNotEmpty);
      expect((painters.first as dynamic).xl, isTrue);
      expect((painters.first as dynamic).fill, TactilePalette.xlGrey);
      await tearDownApp(tester);
    });

    testWidgets('XS mods: player is dealt ±0.5, ±1, ±2', (tester) async {
      final st = await startTrial(tester, const TrialSpec(TrialKind.xsMods));
      expect(st.playerAvailableModifiers, ['±0.5', '±1', '±2']);
      expect(find.textContaining('XS mods'), findsWidgets);
      st.turnTimer?.cancel();
      st.isPlayerTurn = true;
      setBoard(st, hand: ['3', '5'], field: ['8']);
      st.selectedIndices
        ..clear()
        ..add(0);
      st.activePlayerModifier = '±1';
      final prizesBefore = st.playerPrizeCards.length as int;
      await st.playSelectedCards();
      expect(st.playerPrizeCards.length, prizesBefore - 1,
          reason: '3 ±1 → 4 halves 8');
      await tearDownApp(tester);
    });

    testWidgets('XL mods: both sides get three mods from the XL pool', (tester) async {
      final st = await startTrial(tester, const TrialSpec(TrialKind.xlMods));
      expect(st.playerAvailableModifiers, hasLength(3));
      expect(st.opponentAvailableModifiers, hasLength(3));
      expect(st.playerAvailableModifiers.toSet().intersection(TrialSpec.xlModifiers.toSet()),
          st.playerAvailableModifiers.toSet());
      expect(st.opponentAvailableModifiers.toSet().intersection(TrialSpec.xlModifiers.toSet()),
          st.opponentAvailableModifiers.toSet());
      expect(
        <String>{...st.playerAvailableModifiers, ...st.opponentAvailableModifiers},
        hasLength(6),
        reason: 'the six dealt mods are distinct draws from the XL pool',
      );
      await tearDownApp(tester);
    });
    testWidgets('Finish by doubling: only the final point needs to be a double', (tester) async {
      final st = await startTrial(tester, const TrialSpec(TrialKind.finishByDoubling));
      // Mid-game half still scores a point.
      setBoard(st, hand: ['4', '5'], field: ['8']);
      st.selectedIndices
        ..clear()
        ..add(0);
      await st.playSelectedCards();
      expect(st.playerPrizeCards.length, 2);
      expect(st.gameOver, isFalse);

      // Final play by doubling completes the trial.
      setBoard(st, hand: ['8', '3'], field: ['4']);
      st.playerPrizeCards
        ..clear()
        ..add('cardback');
      st.selectedIndices
        ..clear()
        ..add(0);
      await st.playSelectedCards();
      expect(st.gameOver, isTrue);
      expect(st.winner, 'player');
      await tearDownApp(tester);
    });

    testWidgets('Finish by doubling: a non-double final play misses the trial', (tester) async {
      final st = await startTrial(tester, const TrialSpec(TrialKind.finishByDoubling));
      setBoard(st, hand: ['4', '5'], field: ['8']);
      st.playerPrizeCards
        ..clear()
        ..add('cardback');
      st.selectedIndices
        ..clear()
        ..add(0);
      await st.playSelectedCards();
      expect(st.gameOver, isTrue);
      expect(st.winner, isNot('player'));
      await tearDownApp(tester);
    });
    testWidgets('Score with Downscale: player is dealt three exclusive mods', (tester) async {
      final st = await startTrial(tester, const TrialSpec(TrialKind.modifierPoint, modifier: 'downscale'));
      expect(st.playerAvailableModifiers, ['downscale', 'downscale', 'downscale']);
      expect(downscaleHandCard('q'), '6');
      await tearDownApp(tester);
    });

    testWidgets('Downscale: after 1st/2nd point next draw is high', (tester) async {
      final st = await startTrial(tester, const TrialSpec(TrialKind.modifierPoint, modifier: 'downscale'));
      st.playerDrawPile
        ..clear()
        ..addAll(['2', '3', '4', 'k', '5']);
      st.biasSizeTrialNextDrawForTest(3);
      expect(st.playerDrawPile.first, 'k');
      expect(st.playerDrawPile.length, 5);
      st.playerDrawPile
        ..clear()
        ..addAll(['2', '3', '4', '5']);
      st.biasSizeTrialNextDrawForTest(2);
      expect(st.playerDrawPile, ['2', '3', '4', '5']);
      await tearDownApp(tester);
    });

    testWidgets('Upscale: after 1st/2nd point next draw is low', (tester) async {
      final st = await startTrial(tester, const TrialSpec(TrialKind.modifierPoint, modifier: 'upscale'));
      st.playerDrawPile
        ..clear()
        ..addAll(['k', 'q', 'j', '3', '10']);
      st.biasSizeTrialNextDrawForTest(3);
      expect(st.playerDrawPile.first, '3');
      expect(st.playerDrawPile.length, 5);
      st.playerDrawPile
        ..clear()
        ..addAll(['k', 'q', 'j', '10']);
      st.biasSizeTrialNextDrawForTest(2);
      expect(st.playerDrawPile, ['k', 'q', 'j', '10']);
      await tearDownApp(tester);
    });

    testWidgets('Score with ±4: adjusted result can score a point', (tester) async {
      final st = await startTrial(tester, const TrialSpec(TrialKind.modifierPoint, modifier: '±4'));
      st.turnTimer?.cancel();
      st.isPlayerTurn = true;
      setBoard(st, hand: ['12', '5'], field: ['8']);
      st.selectedIndices
        ..clear()
        ..add(0);
      st.activePlayerModifier = '±4';
      final prizesBefore = st.playerPrizeCards.length as int;
      await st.playSelectedCards();
      expect(st.playerPrizeCards.length, prizesBefore - 1);
      await tearDownApp(tester);
    });

    testWidgets('1 stock: Shield blocks the opponent point on their next turn', (tester) async {
      final st = await startTrial(tester, const TrialSpec(TrialKind.oneStock));
      expect(st.playerPrizeCards.length, 3);
      expect(st.opponentPrizeCards.length, 1);
      expect(st.playerAvailableModifiers, ['shield', 'shield', 'shield']);

      setBoard(st, hand: ['6', '5'], field: ['8']);
      st.selectedIndices
        ..clear()
        ..add(0);
      st.activePlayerModifier = 'shield';
      await st.playSelectedCards();
      expect(st.shieldBlocksOpponentPointForTest, isTrue);
      expect(st.playerAvailableModifiers.where((m) => m == 'shield').length, 3);

      final oppBefore = st.opponentPrizeCards.length as int;
      expect(st.tryAwardOpponentPrizeForTest(), isFalse);
      expect(st.opponentPrizeCards.length, oppBefore);
      expect(st.shieldBlocksOpponentPointForTest, isFalse);
      expect(st.activityLog.last, 'Shield!');

      // Without a fresh Shield, the next opponent score lands.
      expect(st.tryAwardOpponentPrizeForTest(), isTrue);
      expect(st.opponentPrizeCards.length, oppBefore - 1);
      await tearDownApp(tester);
    });

    testWidgets('Score with card: any scoring play with the card completes the trial', (tester) async {
      final st = await startTrial(tester, const TrialSpec(TrialKind.finalCard, card: '4'));
      setBoard(st, hand: ['4', '5'], field: ['8']);
      st.selectedIndices
        ..clear()
        ..add(0);
      await st.playSelectedCards();
      expect(st.playerPrizeCards.length, 2);
      // Final play without the card still wins the trial, because an earlier
      // score already used it.
      setBoard(st, hand: ['5', '3'], field: ['10']);
      st.playerPrizeCards
        ..clear()
        ..add('cardback');
      st.selectedIndices
        ..clear()
        ..add(0);
      await st.playSelectedCards();
      expect(st.gameOver, isTrue);
      expect(st.winner, 'player');
      await tearDownApp(tester);
    });
    testWidgets('Charmed: a valid double/half with the charmed card scores two points', (tester) async {
      final st = await startTrial(tester, const TrialSpec(TrialKind.charmed, card: '4'));
      setBoard(st, hand: ['4', '5'], field: ['8']);
      st.selectedIndices
        ..clear()
        ..add(0);
      await st.playSelectedCards();
      expect(st.playerPrizeCards.length, 1);

      // Another card halving the field is worth one, and an invalid charmed play nothing.
      setBoard(st, hand: ['4', '5'], field: ['9']);
      st.selectedIndices
        ..clear()
        ..add(0);
      await st.playSelectedCards();
      expect(st.playerPrizeCards.length, 1);
      await tearDownApp(tester);
    });

    testWidgets('Rushed: holding the rushed card forces a 2s player timer', (tester) async {
      final st = await startTrial(tester, const TrialSpec(TrialKind.rushed, card: '7'));
      setBoard(st, hand: ['7', '3'], field: []);
      st.isPlayerTurn = true;
      st.startTimer();
      expect(st.timerSeconds, 2);
      expect(RushedCard.rank, '7');
      await tearDownApp(tester);
    });

    testWidgets('Rushed Odds: any odd card forces a 2s player timer', (tester) async {
      final st = await startTrial(tester, const TrialSpec(TrialKind.rushedOdds));
      expect(RushedCard.allOdds, isTrue);
      expect(RushedCard.rank, isNull);
      expect(RushedCard.matches('9'), isTrue);
      expect(RushedCard.matches('8'), isFalse);
      setBoard(st, hand: ['9', '5'], field: []);
      st.isPlayerTurn = true;
      st.startTimer();
      expect(st.timerSeconds, 2);
      await tearDownApp(tester);
    });

    testWidgets('Winged Evens: even cards are winged and can be mulliganed', (tester) async {
      final st = await startTrial(tester, const TrialSpec(TrialKind.wingedEvens));
      expect(WingedCard.allEvens, isTrue);
      expect(WingedCard.rank, isNull);
      expect(WingedCard.matches('8'), isTrue);
      expect(WingedCard.matches('7'), isFalse);
      setBoard(st, hand: ['8', '7'], field: []);
      expect(st.cardIsWingedForTest('8'), isTrue);
      expect(st.cardIsWingedForTest('7'), isFalse);
      st.playerDrawPile
        ..clear()
        ..addAll(['2', '3', '4', '5']);
      final before = List<String>.from(st.playerHand);
      await st.handleWingedMulliganForTest(0);
      await tester.pump(const Duration(milliseconds: 250));
      expect(st.playerHand.length, before.length);
      expect(st.playerHand[0], isNot('8'));
      expect(st.playerDrawPile, contains('8'));
      expect(st.playerDrawPile.length, 4);
      await tearDownApp(tester);
    });

    testWidgets('Winged: mulligan can be used repeatedly in one turn', (tester) async {
      final st = await startTrial(tester, const TrialSpec(TrialKind.wingedEvens));
      setBoard(st, hand: ['8', '6'], field: []);
      st.playerDrawPile
        ..clear()
        ..addAll(['2', '4', '10', 'q']);
      final seen = <String>{};
      for (var i = 0; i < 4; i++) {
        expect(st.cardIsWingedForTest(st.playerHand[0]), isTrue,
            reason: 'slot 0 stays even/winged across mulligans');
        final before = st.playerHand[0];
        await st.handleWingedMulliganForTest(0);
        await tester.pump(const Duration(milliseconds: 250));
        expect(st.playerHand[0], isNot(before));
        seen.add(st.playerHand[0]);
        expect(st.playerHand[1], '6');
        expect(st.playerDrawPile.length, 4);
      }
      expect(seen, isNotEmpty);
      await tearDownApp(tester);
    });

    testWidgets('Winged: swipe-down mulligans the winged card into a deck card', (tester) async {
      final st = await startTrial(tester, const TrialSpec(TrialKind.winged, card: '8'));
      expect(WingedCard.rank, '8');
      setBoard(st, hand: ['8', '4'], field: ['6']);
      expect(st.cardIsWingedForTest('8'), isTrue);
      expect(st.cardIsWingedForTest('4'), isFalse);
      st.playerDrawPile
        ..clear()
        ..addAll(['9', '10', 'j']);
      await st.handleWingedMulliganForTest(0);
      await tester.pump(const Duration(milliseconds: 250));
      expect(st.playerHand[0], isNot('8'));
      expect(st.playerHand[1], '4');
      expect(st.playerDrawPile, contains('8'));
      expect(st.playerDrawPile.length, 3);
      // Non-winged cards cannot mulligan this way.
      final handBefore = List<String>.from(st.playerHand);
      await st.handleWingedMulliganForTest(1);
      await tester.pump(const Duration(milliseconds: 250));
      expect(st.playerHand, handBefore);
      await tearDownApp(tester);
    });

    testWidgets('Winged: AI mulligans when stuck without a scoring play', (tester) async {
      final st = await startTrial(tester, const TrialSpec(TrialKind.winged, card: '8'));
      st.turnTimer?.cancel();
      st.aiDifficulty = 3;
      st.isPlayerTurn = false;
      st.field
        ..clear()
        ..add('10');
      st.fieldPlayedByPlayer
        ..clear()
        ..add(false);
      st.fieldAceValueHistory
        ..clear()
        ..add(null);
      st.opponentActualHand
        ..clear()
        ..addAll(['8', '7']);
      st.opponentHand
        ..clear()
        ..addAll(['cardback', 'cardback']);
      st.opponentActualDrawPile
        ..clear()
        ..addAll(['5', '5', '5']);
      expect(st.aiCollectValidPlaysForTest(), isEmpty,
          reason: '8 and 7 cannot double/half 10');
      final plays = st.aiPreparePlaysWithWingedForTest();
      expect(st.opponentActualDrawPile, contains('8'),
          reason: 'stuck AI mulligans the winged 8 away');
      expect(st.opponentActualHand, isNot(contains('8')));
      expect(plays, isNotEmpty, reason: 'drawing 5 should unlock a half of 10');
      expect(st.activityLog, contains('Opp winged mulligan!'));
      await tearDownApp(tester);
    });

    testWidgets('Winged: AI keeps a winged card that already scores', (tester) async {
      final st = await startTrial(tester, const TrialSpec(TrialKind.winged, card: '5'));
      st.turnTimer?.cancel();
      st.aiDifficulty = 3;
      st.isPlayerTurn = false;
      st.field
        ..clear()
        ..add('10');
      st.fieldPlayedByPlayer
        ..clear()
        ..add(false);
      st.opponentActualHand
        ..clear()
        ..addAll(['5', '8']);
      st.opponentHand
        ..clear()
        ..addAll(['cardback', 'cardback']);
      st.opponentActualDrawPile
        ..clear()
        ..addAll(['2', '3', '4']);
      final before = List<String>.from(st.opponentActualHand);
      final plays = st.aiPreparePlaysWithWingedForTest();
      expect(plays, isNotEmpty);
      // Best play uses the winged 5; unused 8 may be mulliganed on Hard.
      expect(st.opponentActualHand[0], '5',
          reason: 'scoring winged stays in its slot');
      expect(before[0], '5');
      await tearDownApp(tester);
    });

    testWidgets('Lucky Mode: the chip names the pair and a prize card goes on a hexed play', (tester) async {
      final st = await startTrial(tester, const TrialSpec(TrialKind.threeCardHand));
      st.gameMode = 'human';
      st.roomLucky = true;
      st.luckyEffects = const [
        LuckyEffect(LuckyEffectKind.charmed, '3'),
        LuckyEffect(LuckyEffectKind.hexed, 'a'),
      ];
      st.setState(() {});
      await tester.pump();
      final chip = find.byKey(const ValueKey('tactile-lucky-chip'));
      expect(chip, findsOneWidget);
      final text = tester.widget<Text>(find.descendant(of: chip, matching: find.byType(Text)));
      expect(text.textSpan?.toPlainText(), 'Charmed 3\nHexed 1(4)');
      expect(HexedCard.rank, 'a');
      expect(CharmedCard.rank, '3');

      // Hexed card played without scoring: the opponent loses a prize card.
      final before = st.opponentPrizeCards.length;
      st.playerHand
        ..clear()
        ..addAll(['a', '5']);
      st.applyHexedPenaltyForTest(['a'], true);
      expect(st.opponentPrizeCards.length, before - 1);
      // Charmed card on a scoring play removes a second prize card.
      final mine = st.playerPrizeCards.length;
      st.applyCharmBonusForTest(['3'], true);
      expect(st.playerPrizeCards.length, mine - 1);
      st.gameMode = 'trials';
      await tearDownApp(tester);
    });

    testWidgets('Lucky Mode: Winged card can be swipe-down mulliganed', (tester) async {
      final st = await startTrial(tester, const TrialSpec(TrialKind.threeCardHand));
      st.gameMode = 'human';
      st.roomLucky = true;
      st.luckyEffects = const [
        LuckyEffect(LuckyEffectKind.winged, '8'),
        LuckyEffect(LuckyEffectKind.charmed, '3'),
      ];
      st.setState(() {});
      await tester.pump();
      expect(WingedCard.rank, '8');
      setBoard(st, hand: ['8', '4'], field: []);
      expect(st.cardIsWingedForTest('8'), isTrue);
      expect(st.cardIsWingedForTest('4'), isFalse);
      st.playerDrawPile
        ..clear()
        ..addAll(['9', '10', 'j']);
      await st.handleWingedMulliganForTest(0);
      await tester.pump(const Duration(milliseconds: 250));
      expect(st.playerHand[0], isNot('8'));
      expect(st.playerDrawPile, contains('8'));
      st.gameMode = 'trials';
      await tearDownApp(tester);
    });
    testWidgets('the trial dice re-rolls at once on a first game and asks first mid-streak', (tester) async {
      final st = await startTrial(tester, const TrialSpec(TrialKind.evens));
      String chipLabel() {
        final chip = find.byKey(const ValueKey('tactile-trial-chip'));
        final text = tester.widget<Text>(find.descendant(of: chip, matching: find.byType(Text)));
        return text.data ?? text.textSpan!.toPlainText();
      }

      final dice = find.byKey(const ValueKey('tactile-dice-button'));
      expect(dice, findsOneWidget);
      final first = chipLabel();
      await tester.tap(dice);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Start new run?'), findsNothing);
      expect(chipLabel(), isNot(first));
      expect(st.trialsStreak, 0);

      // Mid-streak: a prompt, Cancel keeps everything.
      await tapSlab(tester, find.byKey(const ValueKey('tactile-trial-go')));
      st.trialsStreak = 2;
      st.setState(() {});
      await tester.pump();
      final keep = chipLabel();
      await tester.tap(dice);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Start new run?'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('tactile-confirm-cancel')));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Start new run?'), findsNothing);
      expect(st.trialsStreak, 2);
      expect(chipLabel(), keep);

      // Confirm starts a new random trial and a new run.
      await tester.tap(dice);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.byKey(const ValueKey('tactile-confirm-ok')));
      await tester.pump(const Duration(milliseconds: 400));
      expect(st.trialsStreak, 0);
      expect(chipLabel(), isNot(keep));
      await tearDownApp(tester);
    });
    testWidgets('a game over behind the Start new run modal closes it and shows game over', (tester) async {
      final st = await startTrial(tester, const TrialSpec(TrialKind.evens));
      st.trialsStreak = 2;
      st.setState(() {});
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('tactile-dice-button')));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Start new run?'), findsOneWidget);
      expect(find.text('Your streak of 2 will reset.'), findsNothing);

      st.setState(() {
        st.gameOver = true;
        st.winner = 'miss';
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Start new run?'), findsNothing);
      expect(st.trialsStreak, 2);
      expect(st.gameOver, isTrue);
      await tearDownApp(tester);
    });
    testWidgets('the in-game home button is a Tactile slab that still exits to the menu', (tester) async {
      await startTrial(tester, const TrialSpec(TrialKind.evens));
      final home = find.byKey(const ValueKey('tactile-game-home'));
      expect(home, findsOneWidget);
      expect(tester.getSize(home).width, closeTo(35.7, 0.01));
      expect(find.byIcon(Icons.home_filled), findsNothing);
      await tearDownApp(tester);
    });
    testWidgets('icon slabs press like the menu buttons: animate, then act', (tester) async {
      var taps = 0;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Center(
            child: TactileIconSlab(glyph: TactileGlyphIcon.home, onPressed: () => taps++),
          ),
        ),
      ));
      final gesture = await tester.startGesture(tester.getCenter(find.byType(TactileIconSlab)));
      await tester.pump(const Duration(milliseconds: 50));
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 60));
      expect(taps, 0, reason: 'the action waits for the squash');
      await tester.pump(const Duration(milliseconds: 120));
      expect(taps, 1);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpWidget(const SizedBox());
    });
    testWidgets('3-card hand: both sides are dealt three and refill to three', (tester) async {
      final st = await startTrial(tester, const TrialSpec(TrialKind.threeCardHand));
      expect(st.playerHand.length, 3);
      expect(st.opponentHand.length, 3);
      expect(st.opponentActualHand.length, 3);
      expect(st.playerPrizeCards.length, 3);
      setBoard(st, hand: [...st.playerHand], field: ['8']);
      st.selectedIndices
        ..clear()
        ..add(0);
      await st.playSelectedCards();
      expect(st.playerHand.length, 3);
      await tearDownApp(tester);
    });

    testWidgets('Single digits: the player deck is only 1-9 and the ace is locked as 1', (tester) async {
      final st = await startTrial(tester, const TrialSpec(TrialKind.singleDigits));
      final all = <String>[...st.playerHand, ...st.playerDrawPile, ...st.playerPrizeCards];
      expect(all.toSet().difference(TrialSpec.singleDigitRanks.toSet()), isEmpty);
      expect(st.playerHand.length, 2);
      expect(st.playerDeck.length, 34);
      await tearDownApp(tester);
    });

    testWidgets('Versus has a Lucky Mode checkbox under Create and Join, off by default', (tester) async {
      await pumpHome(tester);
      await tapSlab(tester, find.byKey(const ValueKey('tactile-home-versus')));
      final lucky = find.byKey(const ValueKey('tactile-versus-lucky'));
      expect(lucky, findsOneWidget);
      expect(find.text('3X Mode'), findsOneWidget);
      expect(game(tester).luckyMode, isFalse);
      expect(
        tester.getTopLeft(lucky).dy,
        greaterThan(tester.getBottomLeft(find.text('Join')).dy),
        reason: 'sits below the Create / Join row',
      );
      Color boxFill() {
        final box = tester.widget<AnimatedContainer>(find.descendant(of: lucky, matching: find.byKey(const ValueKey('tactile-check-box'))));
        return (box.decoration! as BoxDecoration).color!;
      }

      double boxDip() => tester
          .widget<AnimatedContainer>(find.descendant(of: lucky, matching: find.byKey(const ValueKey('tactile-check-box'))))
          .transform!
          .getTranslation()
          .y;

      await tapSlab(tester, lucky);
      expect(game(tester).luckyMode, isTrue);
      expect(boxFill(), TactilePalette.indigo);
      expect(boxDip(), 0, reason: 'the box springs back after a tap');
      await tapSlab(tester, lucky);
      expect(game(tester).luckyMode, isFalse);

      // While held, the box sinks a little.
      final press = await tester.startGesture(tester.getCenter(lucky));
      await tester.pump(const Duration(milliseconds: 120));
      expect(boxDip(), inInclusiveRange(1, 3));
      await press.up();
      await tester.pump(const Duration(milliseconds: 400));
      expect(boxDip(), 0);
      await tearDownApp(tester);
    });

    testWidgets('rounds 3, 5, 7 and 10 face the cardback that round unlocks', (tester) async {
      await pumpHome(tester);
      final st = game(tester);
      // streak N is upcoming round N+1; gates are 3 / 5 / 7 / 10.
      const expected = {2: 'emerald', 4: 'sapphire', 6: 'ruby', 9: 'ametrine'};
      for (final streak in [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10]) {
        st.loadTrial(const TrialSpec(TrialKind.noModifiers), streak: streak);
        await settleDeal(tester);
        final asset = st.aiOpponentCardbackAsset as String;
        final name = expected[streak];
        if (name != null) {
          expect(asset, contains('cardback-$name'), reason: 'streak $streak is round ${streak + 1}');
        } else {
          expect(asset, isNot(contains('emerald')));
          expect(asset, isNot(contains('sapphire')));
          expect(asset, isNot(contains('ruby')));
          expect(asset, isNot(contains('ametrine')));
        }
        st.turnTimer?.cancel();
      }
      await tearDownApp(tester);
    });

    testWidgets('an opponent equipped card shows inverted without a local unlock', (tester) async {
      await pumpHome(tester);
      final st = game(tester);
      st.loadTrial(const TrialSpec(TrialKind.noModifiers));
      await settleDeal(tester);
      await tapSlab(tester, find.byKey(const ValueKey('tactile-trial-go')));
      st.turnTimer?.cancel();
      st.unlockedInversions.clear();
      st.equippedCard = null;
      InversionEquip.card = null;
      st.opponentId = 'them';
      st.playerEquippedCards['them'] = 'card:q';
      // Keep Q off prizes/hands so only the two field faces are matched.
      st.playerPrizeCards
        ..clear()
        ..addAll(['2', '3', '4']);
      st.opponentPrizeCards
        ..clear()
        ..addAll(['2', '3', '4']);
      st.playerHand
        ..clear()
        ..addAll(['2', '3']);
      st.opponentHand
        ..clear()
        ..addAll(['2', '3']);
      if (st.opponentActualHand.isNotEmpty) {
        st.opponentActualHand
          ..clear()
          ..addAll(['2', '3']);
      }
      st.field
        ..clear()
        ..addAll(['q', 'q']);
      st.fieldPlayedByPlayer
        ..clear()
        ..addAll([true, false]);
      st.setState(() {});
      await tester.pump();

      final faces = find.byWidgetPredicate((w) => w is TactileCardFace && w.value == 'q');
      final colors = <Color>[];
      for (final el in faces.evaluate()) {
        final big = find.descendant(
          of: find.byElementPredicate((e) => e == el),
          matching: find.byWidgetPredicate((w) => w is Text && w.data == '12' && (w.style?.fontSize ?? 0) > 16),
        );
        colors.add(tester.widget<Text>(big).style!.color!);
      }
      // Order of field faces in the tree can vary; one must be inverted (cream
      // numeral) and one must stay the normal queen colour.
      expect(colors, hasLength(2));
      expect(colors.where((c) => c == TactilePalette.cream), hasLength(1));
      expect(colors.where((c) => c != TactilePalette.cream), hasLength(1));
      await tearDownApp(tester);
    });

    void winMatch(dynamic st, {required String mode, int difficulty = 1, int opponentPrizes = 3}) {
      st.gameMode = mode;
      st.aiDifficulty = difficulty;
      st.gameOver = false;
      st.playerPrizeCards = <String>[];
      st.opponentPrizeCards = List<String>.filled(opponentPrizes, 'p');
      st.checkForWin();
    }

    testWidgets('playmat locks follow gimmick sets, Sharp, multiplayer, trials, and Arcade', (tester) async {
      await pumpHome(tester);
      final st = game(tester);
      final mats = GameVisuals.playmatRecolors;
      expect(mats, hasLength(12));

      st.completedTrials.addAll(gimmickTrialCompletionIds(TrialKind.charmed));
      winMatch(st, mode: 'ai');
      expect(st.unlockedPlaymats, contains(mats[0]));
      st.completedTrials.addAll(gimmickTrialCompletionIds(TrialKind.hexed));
      winMatch(st, mode: 'ai');
      expect(st.unlockedPlaymats, contains(mats[1]));
      st.completedTrials.addAll(gimmickTrialCompletionIds(TrialKind.binary));
      winMatch(st, mode: 'ai');
      expect(st.unlockedPlaymats, contains(mats[2]));
      st.completedTrials.addAll(gimmickTrialCompletionIds(TrialKind.chaotic));
      winMatch(st, mode: 'ai');
      expect(st.unlockedPlaymats, contains(mats[3]));
      st.completedTrials.addAll(gimmickTrialCompletionIds(TrialKind.winged));
      winMatch(st, mode: 'ai');
      expect(st.unlockedPlaymats, contains(mats[4]));
      st.completedTrials.addAll(gimmickTrialCompletionIds(TrialKind.rushed));
      winMatch(st, mode: 'ai');
      expect(st.unlockedPlaymats, contains(mats[5]));

      for (var n = 0; n < 3; n++) {
        winMatch(st, mode: 'ai', difficulty: 3);
      }
      expect(st.perfectSharpStreak, 3);
      expect(st.unlockedPlaymats, contains(mats[6]));

      winMatch(st, mode: 'ai', difficulty: 3, opponentPrizes: 2);
      expect(st.perfectSharpStreak, 0);
      expect(st.unlockedPlaymats, contains(mats[6]));

      st.totalWins = 99;
      winMatch(st, mode: 'ai', difficulty: 3, opponentPrizes: 2);
      expect(st.totalWins, 100);
      expect(st.unlockedPlaymats, contains(mats[7]));

      st.multiplayerWins = 99;
      winMatch(st, mode: 'human');
      expect(st.multiplayerWins, 100);
      expect(st.unlockedPlaymats, contains(mats[8]));

      st.loadTrial(const TrialSpec(TrialKind.noModifiers));
      await settleDeal(tester);
      st.debugSatisfyTrialObjective();
      st.playerPrizeCards.clear();
      st.checkForWin();
      await tester.pump();
      expect(st.completedTrials, contains('noModifiers'));
      expect(st.unlockedPlaymats, isNot(contains(mats[9])));
      st.completedTrials.addAll(kTrialCompletionIds);
      st.gameOver = false;
      st.playerPrizeCards.clear();
      st.checkForWin();
      await tester.pump();
      expect(st.unlockedPlaymats, contains(mats[9]));

      st.arcadeHighScore = 5000;
      winMatch(st, mode: 'ai');
      expect(st.unlockedPlaymats, contains(mats[10]));

      st.unlockedOnyx = true;
      st.unlockedAmber = true;
      st.unlockedAmethyst = true;
      st.unlockedOpal = true;
      st.unlockedEmerald = true;
      st.unlockedSapphire = true;
      st.unlockedRuby = true;
      st.unlockedAmetrine = true;
      st.unlockedInversions.addAll([
        for (final rank in TrialSpec.uniqueCardRanks) 'card:$rank',
        for (final modifier in TrialSpec.unlockModifiers) 'mod:$modifier',
      ]);
      for (var i = 0; i < mats.length - 1; i++) {
        st.unlockedPlaymats.add(mats[i]);
      }
      winMatch(st, mode: 'ai');
      expect(st.unlockedPlaymats, contains(mats[11]));
      await tearDownApp(tester);
    });

    testWidgets('Playmats tab shows the twelve recolors at cardback size', (tester) async {
      await pumpHome(tester);
      final st = game(tester);
      // Playtest unlock-all grants everything at launch; clear so lock UI is
      // still testable.
      st.unlockedPlaymats.clear();
      st.enabledPlaymats.clear();
      st.completedTrials.clear();
      st.unlockedInversions.clear();
      st.unlockedOpal = false;
      st.unlockedOnyx = false;
      st.unlockedAmber = false;
      st.unlockedAmethyst = false;
      st.unlockedSapphire = false;
      st.unlockedEmerald = false;
      st.unlockedRuby = false;
      st.unlockedAmetrine = false;
      st.setState(() {});
      await tapSlab(tester, find.byKey(const ValueKey('tactile-home-unlocks')));
      await tester.tap(find.byKey(const ValueKey('unlock-tab-playmats')));
      await tester.pump();
      final page = find.byKey(const ValueKey('tactile-unlocks-page'));
      final grid = tester.widget<GridView>(find.descendant(of: page, matching: find.byType(GridView)));
      final delegate = grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
      expect(delegate.crossAxisCount, 3);
      expect(delegate.childAspectRatio, kTactilePlaymatPreviewAspect);
      expect(find.descendant(of: page, matching: find.byType(TactilePlaymatPreview)), findsNothing);
      expect(find.descendant(of: page, matching: find.byType(TactileLockedFace)), findsNWidgets(12));
      await tester.tap(find.byKey(const ValueKey('unlock-playmat-1')));
      await tester.pump();
      expect(find.text('Complete every Charmed trial to unlock. (0/14)'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('unlock-playmat-7')));
      await tester.pump();
      expect(find.text('Win 3 consecutive perfect Sharp games to unlock.'), findsOneWidget);
      st.totalWins = 14;
      await tester.tap(find.byKey(const ValueKey('unlock-playmat-8')));
      await tester.pump();
      expect(find.text('Win 100 Sharp games to unlock. (14/100)'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('unlock-playmat-12')));
      await tester.pump();
      // 8 cardbacks + 14 cards + 15 mods + 11 other playmats = 48
      expect(find.text('Get every unlock. (0/48)'), findsOneWidget);
      st.unlockedPlaymats.addAll(GameVisuals.playmatRecolors);
      st.setState(() {});
      await tester.pump();
      expect(find.byType(TactilePlaymatPreview), findsNWidgets(12));
      await tester.tap(find.byKey(const ValueKey('unlock-playmat-2')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('unlock-playmat-5')));
      await tester.pump();
      expect(st.enabledPlaymats, {GameVisuals.playmatRecolors[1], GameVisuals.playmatRecolors[4]});
      await tester.tap(find.byKey(const ValueKey('unlock-playmat-2')));
      await tester.pump();
      expect(st.enabledPlaymats, {GameVisuals.playmatRecolors[4]});
      await tearDownApp(tester);
    });

    testWidgets('Settings shows Sharp and Trial stats and leaves existing Sharp keys alone', (tester) async {
      SharedPreferences.setMockInitialValues({
        'hasCompletedTutorial': true,
        'totalWinsSharp': 17,
        'winStreakHighScore': 6,
        'completedTrials': <String>['evens'],
        'trialWins': 2,
        'trialBestStreak': 4,
      });
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MyApp());
      await tester.pump(const Duration(milliseconds: 500));
      final st = game(tester);
      expect(st.totalWins, 17);
      expect(st.highScore, 6);
      expect(st.trialWins, 2);
      expect(st.trialBestStreak, 4);
      await tester.tap(find.byKey(const ValueKey('tactile-home-settings')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Sharp Wins'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('tactile-settings-stats')));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Sharp Wins'), findsOneWidget);
      expect(find.text('Sharp Streak'), findsOneWidget);
      expect(find.text('Trial Wins'), findsOneWidget);
      expect(find.text('Trial Streak'), findsOneWidget);
      expect(find.text('Versus Wins'), findsOneWidget);
      expect(find.text('Versus Losses'), findsOneWidget);
      expect(find.text('17'), findsOneWidget);
      expect(find.text('Total wins:'), findsNothing);
      expect(find.text('Best Streak:'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('tactile-settings-back')));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.text('Save'));
      await tester.pump(const Duration(milliseconds: 600));

      st.winStreak = 6;
      st.totalWins = 17;
      st.highScore = 6;
      st.loadTrial(const TrialSpec(TrialKind.evens));
      await settleDeal(tester);
      await tapSlab(tester, find.byKey(const ValueKey('tactile-trial-go')));
      st.turnTimer?.cancel();
      st.playerPrizeCards.clear();
      st.checkForWin();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(st.trialWins, 3);
      expect(st.trialsStreak, 1);
      expect(st.trialBestStreak, 4);
      expect(st.totalWins, 17);
      expect(st.highScore, 6);
      expect(st.winStreak, 6);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt('totalWinsSharp'), 17);
      expect(prefs.getInt('winStreakHighScore'), 6);
      expect(prefs.getStringList('completedTrials'), ['evens']);
      expect(st.trialWinCounts['evens'], 2);
      expect(prefs.getInt('trialWins'), 3);
      expect(prefs.getInt('trialBestStreak'), 4);
      await tearDownApp(tester);
    });

    testWidgets('trial wins and best streak increment, and a loss or quit resets only the current streak', (tester) async {
      await pumpHome(tester);
      final st = game(tester);
      st.totalWins = 9;
      st.highScore = 5;
      st.winStreak = 5;
      st.trialWins = 0;
      st.trialBestStreak = 0;
      st.loadTrial(const TrialSpec(TrialKind.noModifiers), streak: 0);
      await settleDeal(tester);
      await tapSlab(tester, find.byKey(const ValueKey('tactile-trial-go')));
      st.turnTimer?.cancel();
      st.playerPrizeCards.clear();
      st.checkForWin();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(st.trialWins, 1);
      expect(st.trialWinCounts['noModifiers'], 1);
      expect(st.trialsStreak, 1);
      expect(st.trialBestStreak, 1);
      expect(st.totalWins, 9);
      expect(st.highScore, 5);
      expect(st.winStreak, 5);

      st.loadTrial(const TrialSpec(TrialKind.noModifiers), streak: st.trialsStreak);
      await settleDeal(tester);
      await tapSlab(tester, find.byKey(const ValueKey('tactile-trial-go')));
      st.turnTimer?.cancel();
      st.playerPrizeCards.clear();
      st.checkForWin();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(st.trialWins, 2);
      expect(st.trialsStreak, 2);
      expect(st.trialBestStreak, 2);

      st.loadTrial(const TrialSpec(TrialKind.twoStocks), streak: st.trialsStreak);
      await settleDeal(tester);
      await tapSlab(tester, find.byKey(const ValueKey('tactile-trial-go')));
      st.turnTimer?.cancel();
      st.opponentPrizeCards.clear();
      st.checkForWin();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(st.trialWins, 2);
      expect(st.trialsStreak, 0);
      expect(st.trialBestStreak, 2);
      expect(st.totalWins, 9);
      expect(st.winStreak, 5);

      st.loadTrial(const TrialSpec(TrialKind.odds), streak: 3);
      await settleDeal(tester);
      expect(st.trialsStreak, 3);
      expect(st.trialBestStreak, 2);
      await tapSlab(tester, find.byKey(const ValueKey('tactile-trial-go')));
      await tapSlab(tester, find.byKey(const ValueKey('tactile-game-home')));
      expect(st.trialsStreak, 0);
      expect(st.trialWins, 2);
      expect(st.trialBestStreak, 2);
      expect(st.gameMode, 'ai');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt('trialWins'), 2);
      expect(prefs.getInt('trialBestStreak'), 2);
      expect(prefs.getInt('totalWinsSharp') ?? 0, 0);
      expect(prefs.getInt('winStreakHighScore') ?? 0, 0);
      await tearDownApp(tester);
    });

    testWidgets('a missed trial objective does not count as a trial win', (tester) async {
      await pumpHome(tester);
      final st = game(tester);
      st.trialWins = 4;
      st.trialBestStreak = 3;
      st.loadTrial(const TrialSpec(TrialKind.modifierPoint, modifier: '2x'), streak: 2);
      await settleDeal(tester);
      await tapSlab(tester, find.byKey(const ValueKey('tactile-trial-go')));
      st.turnTimer?.cancel();
      st.playerPrizeCards.clear();
      st.checkForWin();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.widget<TactileResultBanner>(find.byType(TactileResultBanner)).isWin, isFalse);
      expect(st.trialWins, 4);
      expect(st.trialsStreak, 0);
      expect(st.trialBestStreak, 3);
      await tearDownApp(tester);
    });

    testWidgets('the first trial from the menu keeps the home playmat, then Next follows the regular sequence', (tester) async {
      await pumpHome(tester);
      final st = game(tester);
      expect(st.currentBackgroundIndex, 0);
      expect(st.backgrounds[st.currentBackgroundIndex], GameVisuals.playmats[0]);
      final homeMat = st.backgrounds[st.currentBackgroundIndex];

      await tapSlab(tester, find.byKey(const ValueKey('tactile-home-trials')));
      expect(st.backgrounds[st.currentBackgroundIndex], homeMat);
      expect(st.currentBackgroundIndex, 0);

      st.loadTrial(const TrialSpec(TrialKind.noModifiers));
      await settleDeal(tester);
      expect(st.currentBackgroundIndex, 0);
      expect(st.backgrounds[st.currentBackgroundIndex], homeMat);

      await tapSlab(tester, find.byKey(const ValueKey('tactile-trial-go')));
      st.turnTimer?.cancel();
      st.playerPrizeCards.clear();
      st.checkForWin();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(st.currentBackgroundIndex, 0);

      await tapSlab(tester, find.byKey(const ValueKey('trial-next')));
      expect(st.currentBackgroundIndex, 1);
      expect(st.backgrounds[st.currentBackgroundIndex], GameVisuals.playmats[1]);

      st.loadTrial(const TrialSpec(TrialKind.noModifiers), rotateBackground: true);
      expect(st.currentBackgroundIndex, 2);
      expect(st.backgrounds[st.currentBackgroundIndex], GameVisuals.playmats[2]);
      st.loadTrial(const TrialSpec(TrialKind.noModifiers), rotateBackground: true);
      st.loadTrial(const TrialSpec(TrialKind.noModifiers), rotateBackground: true);
      st.loadTrial(const TrialSpec(TrialKind.noModifiers), rotateBackground: true);
      st.loadTrial(const TrialSpec(TrialKind.noModifiers), rotateBackground: true);
      expect(st.currentBackgroundIndex, 0);
      expect(st.backgrounds[st.currentBackgroundIndex], GameVisuals.playmats[0]);
      await tearDownApp(tester);
    });

    testWidgets('a regular Next Game still advances the playmat', (tester) async {
      await pumpHome(tester);
      final st = game(tester);
      expect(st.currentBackgroundIndex, 0);
      await tapSlab(tester, find.byKey(const ValueKey('tactile-home-play')));
      await settleDeal(tester);
      expect(st.currentBackgroundIndex, 0);
      expect(st.backgrounds[st.currentBackgroundIndex], GameVisuals.playmats[0]);
      expect(st.gameMode, 'ai');
      st.turnTimer?.cancel();
      st.aiDifficulty = 3;
      st.playerPrizeCards.clear();
      st.checkForWin();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(st.currentBackgroundIndex, 0);
      await tapSlab(tester, find.text('Next Game'));
      expect(st.currentBackgroundIndex, 1);
      expect(st.backgrounds[st.currentBackgroundIndex], GameVisuals.playmats[1]);
      expect(st.gameMode, 'ai');
      await tearDownApp(tester);
    });
  });
}


