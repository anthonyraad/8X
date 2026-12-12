import 'dart:math';

/// TEMP testing switch: when true, [TrialSpec.roll] only returns XL mods /
/// XL cards. Flip back to false before shipping.
const bool kForceXlTrialsOnly = false;

/// TEMP testing switch: when true, [TrialSpec.roll] only returns Binary
/// card trials. Flip back to false before shipping. Ignored under `flutter test`.
const bool kForceBinaryTrialsOnly = false;

/// TEMP testing switch: when true, [TrialSpec.roll] only returns the climb
/// parity trials. Flip back to false before shipping.
const bool kForceClimbTrialsOnly = false;

/// TEMP testing switch: when true, [TrialSpec.roll] only returns the four
/// exclusive Score-with mods. Flip back to false before shipping.
const bool kForceExclusiveModTrialsOnly = false;

/// TEMP testing switch: when true, [TrialSpec.roll] only returns Chaotic
/// card trials. Flip back to false before shipping.
const bool kForceChaoticTrialsOnly = false;

/// TEMP testing switch: when true, [TrialSpec.roll] only returns the current
/// test pool (1 stock, XS mods). Flip back to false before shipping.
const bool kForceOneStockTrialsOnly = false;

/// TEMP testing switch: when true, [TrialSpec.roll] only returns Winged
/// card trials. Flip back to false before shipping. Ignored under `flutter test`.
const bool kForceWingedTrialsOnly = false;

/// TEMP testing switch: when true, [TrialSpec.roll] only returns Rushed Odds
/// and Winged Evens. Flip back to false before shipping. Ignored under
/// `flutter test`.
const bool kForceRushedOddsWingedEvensOnly = false;

/// TEMP testing switch: when true, every unlockable (cardbacks, inversions,
/// playmats) is granted at launch for playtesting. Flip back to false before
/// shipping. Ignored under `flutter test`.
const bool kUnlockAllForPlaytest = false;

/// TEMP testing switch: when true, tapping Trials enables 2X and starts on
/// trial #5 (three compatible trials). Flip back to false before shipping.
/// Ignored under `flutter test`.
const bool kForce2xTrialTriplePlaytest = false;

/// Tests can force-disable playtest flags without flipping the consts above.
bool debugDisablePlaytestFlags = false;

/// Playtest force flags stay on in the app, but stay off in unit/widget tests.
bool get forceWingedTrialsOnly =>
    kForceWingedTrialsOnly && !debugDisablePlaytestFlags;

bool get forceRushedOddsWingedEvensOnly =>
    kForceRushedOddsWingedEvensOnly && !debugDisablePlaytestFlags;

bool get forceBinaryTrialsOnly =>
    kForceBinaryTrialsOnly && !debugDisablePlaytestFlags;

bool get unlockAllForPlaytest =>
    kUnlockAllForPlaytest && !debugDisablePlaytestFlags;

bool get force2xTrialTriplePlaytest =>
    kForce2xTrialTriplePlaytest && !debugDisablePlaytestFlags;

/// A single Trials challenge. Every trial is played at Sharp's base clock
/// except the challenges that replace that clock.
enum TrialKind {
  noModifiers,
  fourSeconds,
  threeSeconds,
  twoSeconds,
  fourStocks,
  twoStocks,
  /// Opponent starts with 1 stock; player keeps 3 and gets three Shield mods.
  oneStock,
  evens,
  odds,
  plusMinusOnly,
  modifierPoint,
  finalCard,
  countdown,
  countdown25,
  countdown20,
  highs,
  lows,
  doublesOnly,
  halvesOnly,
  matchingOnly,
  /// Only the cards 1-9, with the ace locked as 1.
  singleDigits,
  /// Both sides hold three cards instead of two.
  threeCardHand,
  /// One card is cursed: playing it without a double/half costs a point.
  hexed,
  /// One card is blessed: a successful double/half with it scores 2 points.
  charmed,
  /// The final point must use a modifier.
  finishWithMod,
  /// The final point must use addition or subtraction.
  finishWithPlusMinus,
  /// The final point must double the last-played card.
  finishByDoubling,
  /// The final point must halve the last-played card.
  finishByHalving,
  /// The final point must match the last-played card.
  finishByMatching,
  /// Both sides get three large +/- mods instead of the usual pool.
  xlMods,
  /// Player always gets three dual +/- mods: ±0.5, ±1, ±2.
  xsMods,
  /// Both decks include grey 15-20 cards, with fewer copies of the usual ranks.
  xlCards,
  /// Two ranks merge into hybrid cards that flip with the turn clock.
  binary,
  /// Player odd cards climb +1/sec toward 13 on the turn clock.
  ascendingOdds,
  /// Player even cards climb +1/sec toward 14 on the turn clock.
  ascendingEvens,
  /// Player odd cards drop −1/sec toward 1 on the turn clock.
  descendingOdds,
  /// Player even cards drop −1/sec toward 2 on the turn clock.
  descendingEvens,
  /// One card oscillates 0.5↔14 during the player's turn.
  chaotic,
  /// Holding this card forces the player's turn timer to 2 seconds.
  rushed,
  /// Winged card: swipe down in hand to mulligan it into a random deck card.
  winged,
  /// Every odd card in a normal deck is Rushed.
  rushedOdds,
  /// Every even card in a normal deck is Winged.
  wingedEvens,
}

class TrialSpec {
  final TrialKind kind;
  final String? modifier;
  final String? card;
  final int? aceValue;

  const TrialSpec(this.kind, {this.modifier, this.card, this.aceValue});

  /// Regular modifiers. Matches [GameScreen]'s non-arcade pool.
  static const List<String> modifiers = [
    'mulligan',
    '2x',
    '+3',
    '-3',
    '-1',
    '+1',
    '+11',
    'draw1',
    '-0.5',
    'rewind',
  ];

  /// Score-with-only mods. Never dealt in the normal pool.
  static const List<String> exclusiveModifiers = [
    'copycat',
    'downscale',
    'upscale',
    '±4',
  ];

  /// Mods shown in Unlocks: regular score-with, then exclusives, then Shield.
  static List<String> get unlockModifiers => [
        ...modifiers,
        ...exclusiveModifiers,
        'shield',
      ];

  /// One of each card in a deck. The ace is the single 1(4) face.
  static const List<String> uniqueCardRanks = [
    '2', '3', '4', '5', '6', '7', '8', '9', '10', 'j', 'q', 'k', 'a', 'jkr',
  ];

  static const List<String> evenRanks = ['2', '4', '6', '8', '10', 'q', 'a'];
  static const List<String> oddRanks = ['3', '5', '7', '9', 'j', 'k', 'a'];
  static const List<String> highRanks = ['8', '9', '10', 'j', 'q', 'k', 'a'];
  static const List<String> lowRanks = ['2', '3', '4', '5', '6', '7', 'a', 'jkr'];
  static const List<String> singleDigitRanks = ['a', '2', '3', '4', '5', '6', '7', '8', '9'];

  /// Large +/- mods used only by the XL mods trial.
  static const List<String> xlModifiers = [
    '+5', '+6', '+7', '+8', '+9', '+10', '+11',
    '-5', '-6', '-7', '-8', '-9', '-10', '-11',
  ];

  /// Fixed dual +/- mods dealt by the XS mods trial (same rules as ±4).
  static const List<String> xsModifiers = [
    '±0.5',
    '±1',
    '±2',
  ];

  /// High-value ranks used only by the XL cards trial.
  static const List<String> xlCardRanks = ['15', '16', '17', '18', '19', '20'];

  /// Binary trial pairs: (even-second face, odd-second face).
  static const List<(String, String)> binaryPairs = [
    ('2', '10'),
    ('3', '9'),
    ('4', '8'),
    ('5', '7'),
    ('6', 'q'),
    ('jkr', '1'),
    ('k', '14'),
  ];

  /// Gallery / completion list order: easier → harder, categories kept together.
  /// [TrialKind.oneStock] is last — the harshest race (opponent needs one prize).
  static const List<TrialKind> galleryBaseOrder = [
    TrialKind.noModifiers,
    // Turn clocks: more time → less.
    TrialKind.fourSeconds,
    TrialKind.threeSeconds,
    TrialKind.twoSeconds,
    // Stocks (1-stock deferred to the end of the whole gallery).
    TrialKind.fourStocks,
    TrialKind.twoStocks,
    // Match countdowns: more time → less.
    TrialKind.countdown,
    TrialKind.countdown25,
    TrialKind.countdown20,
    // Deck filters.
    TrialKind.highs,
    TrialKind.lows,
    TrialKind.evens,
    TrialKind.odds,
    TrialKind.singleDigits,
    TrialKind.threeCardHand,
    TrialKind.plusMinusOnly,
    // Play-relation locks.
    TrialKind.matchingOnly,
    TrialKind.doublesOnly,
    TrialKind.halvesOnly,
    // Finish requirements.
    TrialKind.finishWithMod,
    TrialKind.finishWithPlusMinus,
    TrialKind.finishByMatching,
    TrialKind.finishByDoubling,
    TrialKind.finishByHalving,
    // Special pools.
    TrialKind.xlMods,
    TrialKind.xsMods,
    TrialKind.xlCards,
    // Climb / sink clocks.
    TrialKind.ascendingOdds,
    TrialKind.ascendingEvens,
    TrialKind.descendingOdds,
    TrialKind.descendingEvens,
  ];

  /// Every distinct trial a player can complete. Matches [kTrialCompletionIds].
  /// Ordered for the Trial Gallery (see [galleryBaseOrder]); variant categories
  /// follow, then 1-stock as the finale.
  static List<TrialSpec> get allDistinct => [
        for (final kind in galleryBaseOrder) TrialSpec(kind),
        // Score-with mods: regular pool, then exclusive.
        for (final modifier in modifiers)
          TrialSpec(TrialKind.modifierPoint, modifier: modifier),
        for (final modifier in exclusiveModifiers)
          TrialSpec(TrialKind.modifierPoint, modifier: modifier),
        // Score-with cards.
        for (final rank in uniqueCardRanks)
          if (rank != 'a') TrialSpec(TrialKind.finalCard, card: rank),
        const TrialSpec(TrialKind.finalCard, card: 'a', aceValue: 1),
        const TrialSpec(TrialKind.finalCard, card: 'a', aceValue: 14),
        // Card gimmicks: blessing → curse → hybrid → chaotic → rushed → winged.
        for (final rank in uniqueCardRanks)
          TrialSpec(TrialKind.charmed, card: rank),
        for (final rank in uniqueCardRanks)
          TrialSpec(TrialKind.hexed, card: rank),
        for (final pair in binaryPairs)
          TrialSpec(TrialKind.binary, card: pair.$1),
        for (final rank in uniqueCardRanks)
          TrialSpec(TrialKind.chaotic, card: rank),
        for (final rank in uniqueCardRanks)
          TrialSpec(TrialKind.rushed, card: rank),
        for (final rank in uniqueCardRanks)
          TrialSpec(TrialKind.winged, card: rank),
        // Full deck; every card of that parity carries the gimmick.
        const TrialSpec(TrialKind.rushedOdds),
        const TrialSpec(TrialKind.wingedEvens),
        // Boss: opponent is one prize from winning.
        const TrialSpec(TrialKind.oneStock),
      ];

  /// Picks uniformly among [allDistinct], so "Score with +3" and "Score with 7"
  /// show up as often as "No modifiers". Rolling by [TrialKind] alone buried the
  /// specific mod/card challenges (~1% each vs ~9% for a base kind).
  ///
  /// When [openingRun] is true (first trial of a new run), harsh openers —
  /// 20s countdown and 2s timer — are left out of the pool.
  static TrialSpec roll(Random random, {bool openingRun = false}) {
    List<TrialSpec> pool;
    if (forceRushedOddsWingedEvensOnly) {
      pool = const [
        TrialSpec(TrialKind.rushedOdds),
        TrialSpec(TrialKind.wingedEvens),
      ];
    } else if (forceWingedTrialsOnly) {
      pool = [
        for (final rank in uniqueCardRanks) TrialSpec(TrialKind.winged, card: rank),
      ];
    } else if (kForceOneStockTrialsOnly) {
      pool = const [
        TrialSpec(TrialKind.oneStock),
        TrialSpec(TrialKind.xsMods),
      ];
    } else if (kForceChaoticTrialsOnly) {
      pool = [
        for (final rank in uniqueCardRanks) TrialSpec(TrialKind.chaotic, card: rank),
      ];
    } else if (kForceExclusiveModTrialsOnly) {
      pool = [
        for (final modifier in exclusiveModifiers)
          TrialSpec(TrialKind.modifierPoint, modifier: modifier),
      ];
    } else if (kForceClimbTrialsOnly) {
      pool = const [
        TrialSpec(TrialKind.ascendingOdds),
        TrialSpec(TrialKind.ascendingEvens),
        TrialSpec(TrialKind.descendingOdds),
        TrialSpec(TrialKind.descendingEvens),
      ];
    } else if (forceBinaryTrialsOnly) {
      pool = [
        for (final pair in binaryPairs) TrialSpec(TrialKind.binary, card: pair.$1),
      ];
    } else if (kForceXlTrialsOnly) {
      pool = const [
        TrialSpec(TrialKind.xlMods),
        TrialSpec(TrialKind.xlCards),
      ];
    } else {
      pool = allDistinct;
    }
    if (openingRun) {
      final filtered = [
        for (final spec in pool)
          if (!isOpeningRunExcluded(spec.kind)) spec,
      ];
      // Keep the forced pool when it is itself an opening-run exclusion (1 stock).
      if (filtered.isNotEmpty) pool = filtered;
    }
    return pool[random.nextInt(pool.length)];
  }

  /// Two compatible trials for 2X mode. Retries until a valid pair is found.
  static (TrialSpec, TrialSpec) roll2x(Random random, {bool openingRun = false}) {
    for (var attempt = 0; attempt < 80; attempt++) {
      final a = roll(random, openingRun: openingRun);
      final b = roll(random, openingRun: openingRun);
      if (trialsCompatible(a, b)) return (a, b);
    }
    // Fallback: pick a partner for [a] from the full pool.
    final a = roll(random, openingRun: openingRun);
    final pool = [
      for (final spec in allDistinct)
        if (!openingRun || !isOpeningRunExcluded(spec.kind))
          if (trialsCompatible(a, spec)) spec,
    ];
    if (pool.isEmpty) {
      // Extremely unlikely; pair with 3-card hand which conflicts with almost nothing.
      return (a, const TrialSpec(TrialKind.threeCardHand));
    }
    return (a, pool[random.nextInt(pool.length)]);
  }

  /// Three mutually compatible trials for 2X mode's every-5th milestone.
  static (TrialSpec, TrialSpec, TrialSpec) roll3x(
    Random random, {
    bool openingRun = false,
  }) {
    for (var attempt = 0; attempt < 160; attempt++) {
      final a = roll(random, openingRun: openingRun);
      final b = roll(random, openingRun: openingRun);
      final c = roll(random, openingRun: openingRun);
      if (trialsMutuallyCompatible([a, b, c])) return (a, b, c);
    }
    // Fallback: grow a compatible set from the full pool.
    final pool = [
      for (final spec in allDistinct)
        if (!openingRun || !isOpeningRunExcluded(spec.kind)) spec,
    ];
    final a = roll(random, openingRun: openingRun);
    final seconds = [
      for (final spec in pool)
        if (trialsCompatible(a, spec)) spec,
    ]..shuffle(random);
    for (final b in seconds) {
      final thirds = [
        for (final spec in pool)
          if (trialsCompatible(a, spec) && trialsCompatible(b, spec)) spec,
      ];
      if (thirds.isEmpty) continue;
      return (a, b, thirds[random.nextInt(thirds.length)]);
    }
    // Soft axes that almost never conflict with each other.
    return (
      const TrialSpec(TrialKind.threeCardHand),
      const TrialSpec(TrialKind.highs),
      const TrialSpec(TrialKind.fourSeconds),
    );
  }

  /// The label split around its card or mod value, so the UI can colour the
  /// value. Null when the label names neither a card nor a mod.
  ({String prefix, String value, bool isMod})? get labelParts {
    switch (kind) {
      case TrialKind.modifierPoint:
        return (prefix: 'Score with ', value: modifierLabel(modifier ?? ''), isMod: true);
      case TrialKind.finalCard:
        return (prefix: 'Score with ', value: cardLabel(card ?? '', aceValue), isMod: false);
      case TrialKind.hexed:
        return (prefix: 'Hexed ', value: hexedCardLabel(card ?? ''), isMod: false);
      case TrialKind.charmed:
        return (prefix: 'Charmed ', value: hexedCardLabel(card ?? ''), isMod: false);
      case TrialKind.finishWithPlusMinus:
        return (prefix: 'Finish with a ', value: '+/−', isMod: true);
      case TrialKind.binary:
        return (prefix: 'Binary ', value: binaryPairLabel(card), isMod: false);
      case TrialKind.chaotic:
        return (prefix: 'Chaotic ', value: hexedCardLabel(card ?? ''), isMod: false);
      case TrialKind.rushed:
        return (prefix: 'Rushed ', value: hexedCardLabel(card ?? ''), isMod: false);
      case TrialKind.winged:
        return (prefix: 'Winged ', value: hexedCardLabel(card ?? ''), isMod: false);
      default:
        return null;
    }
  }
  String get label {
    switch (kind) {
      case TrialKind.noModifiers:
        return 'No modifiers';
      case TrialKind.threeSeconds:
        return '3 seconds';
      case TrialKind.twoSeconds:
        return '2 seconds';
      case TrialKind.fourSeconds:
        return '4 seconds';
      case TrialKind.twoStocks:
        return '2 stocks';
      case TrialKind.oneStock:
        return '1 stock';
      case TrialKind.fourStocks:
        return '4 stocks';
      case TrialKind.evens:
        return 'Evens only';
      case TrialKind.odds:
        return 'Odds only';
      case TrialKind.plusMinusOnly:
        return '+/− only';
      case TrialKind.modifierPoint:
        return 'Score with ${modifierLabel(modifier ?? '')}';
      case TrialKind.finalCard:
        return 'Score with ${cardLabel(card ?? '', aceValue)}';
      case TrialKind.countdown:
        return '30-second countdown';
      case TrialKind.countdown20:
        return '20-second countdown';
      case TrialKind.countdown25:
        return '25-second countdown';
      case TrialKind.highs:
        return 'Highs only';
      case TrialKind.lows:
        return 'Lows only';
      case TrialKind.doublesOnly:
        return 'Doubles only';
      case TrialKind.halvesOnly:
        return 'Halves only';
      case TrialKind.matchingOnly:
        return 'Matching only';
      case TrialKind.singleDigits:
        return 'Single digits only';
      case TrialKind.threeCardHand:
        return '3-card hand';
      case TrialKind.hexed:
        return 'Hexed ${hexedCardLabel(card ?? '')}';
      case TrialKind.charmed:
        return 'Charmed ${hexedCardLabel(card ?? '')}';
      case TrialKind.finishWithMod:
        return 'Finish with a mod';
      case TrialKind.finishWithPlusMinus:
        return 'Finish with a +/−';
      case TrialKind.finishByDoubling:
        return 'Finish by doubling';
      case TrialKind.finishByHalving:
        return 'Finish by halving';
      case TrialKind.finishByMatching:
        return 'Finish by matching';
      case TrialKind.xlMods:
        return 'XL mods';
      case TrialKind.xsMods:
        return 'XS mods';
      case TrialKind.xlCards:
        return 'XL cards';
      case TrialKind.binary:
        return 'Binary ${binaryPairLabel(card)}';
      case TrialKind.ascendingOdds:
        return 'Ascending Odds';
      case TrialKind.ascendingEvens:
        return 'Ascending Evens';
      case TrialKind.descendingOdds:
        return 'Descending Odds';
      case TrialKind.descendingEvens:
        return 'Descending Evens';
      case TrialKind.chaotic:
        return 'Chaotic ${hexedCardLabel(card ?? '')}';
      case TrialKind.rushed:
        return 'Rushed ${hexedCardLabel(card ?? '')}';
      case TrialKind.winged:
        return 'Winged ${hexedCardLabel(card ?? '')}';
      case TrialKind.rushedOdds:
        return 'Rushed Odds';
      case TrialKind.wingedEvens:
        return 'Winged Evens';
    }
  }
}

String modifierLabel(String modifier) {
  switch (modifier) {
    case '2x':
      return '2×';
    case 'mulligan':
      return 'Mulligan';
    case 'draw1':
      return 'Draw 1';
    case 'rewind':
      return 'Rewind';
    case '-0.5':
      return '−0.5';
    case '-3':
      return '−3';
    case '-1':
      return '−1';
    case 'copycat':
      return 'Copycat';
    case 'downscale':
      return 'Downscale';
    case 'upscale':
      return 'Upscale';
    case '±0.5':
      return '±0.5';
    case '±1':
      return '±1';
    case '±2':
      return '±2';
    case '±4':
      return '±4';
    case 'shield':
      return 'Shield';
    default:
      return modifier;
  }
}

/// Label for a hexed card. The ace is one card with two values, so it reads 1(4).
String hexedCardLabel(String rank) => rank == 'a' ? '1(4)' : cardLabel(rank, null);

String cardLabel(String rank, int? aceValue) {
  switch (rank) {
    case 'j':
      return '11';
    case 'q':
      return '12';
    case 'k':
      return '13';
    case 'jkr':
      return '0.5';
    case 'a':
      return aceValue == 1 ? '1' : '14';
    default:
      return rank;
  }
}

/// Sharp's base clock, unless the trial replaces it. Streak never shortens it.
int trialClockSeconds(TrialKind kind) {
  switch (kind) {
    case TrialKind.twoSeconds:
      return 2;
    case TrialKind.threeSeconds:
      return 3;
    case TrialKind.fourSeconds:
      return 4;
    case TrialKind.countdown:
      return 30;
    case TrialKind.countdown20:
      return 20;
    case TrialKind.countdown25:
      return 25;
    default:
      return 6;
  }
}

/// Shared match budget that pauses on the opponent's turn instead of resetting.
bool usesSharedTrialClock(TrialKind? kind) =>
    kind == TrialKind.countdown ||
    kind == TrialKind.countdown20 ||
    kind == TrialKind.countdown25;

/// Harsh openers kept out of a run's first trial.
bool isOpeningRunExcluded(TrialKind kind) =>
    kind == TrialKind.countdown20 ||
    kind == TrialKind.twoSeconds ||
    kind == TrialKind.oneStock;

/// Setup / rule slots a trial occupies. 2X pairs must not share any axis.
enum TrialAxis {
  stock,
  turnClock,
  matchClock,
  deck,
  gimmick,
  playRelation,
  finish,
  modDeal,
  climb,
  handSize,
  scoreObjective,
}

/// Which exclusive setup slots [kind] claims.
Set<TrialAxis> trialAxes(TrialKind kind) {
  switch (kind) {
    case TrialKind.noModifiers:
      return {TrialAxis.modDeal};
    case TrialKind.fourSeconds:
    case TrialKind.threeSeconds:
    case TrialKind.twoSeconds:
      return {TrialAxis.turnClock};
    case TrialKind.countdown:
    case TrialKind.countdown25:
    case TrialKind.countdown20:
      return {TrialAxis.matchClock};
    case TrialKind.fourStocks:
      return {TrialAxis.stock, TrialAxis.modDeal};
    case TrialKind.twoStocks:
      return {TrialAxis.stock};
    case TrialKind.oneStock:
      return {TrialAxis.stock, TrialAxis.modDeal};
    case TrialKind.evens:
    case TrialKind.odds:
    case TrialKind.highs:
    case TrialKind.lows:
    case TrialKind.singleDigits:
    case TrialKind.xlCards:
      return {TrialAxis.deck};
    case TrialKind.binary:
      return {TrialAxis.deck, TrialAxis.gimmick};
    case TrialKind.hexed:
    case TrialKind.charmed:
    case TrialKind.chaotic:
    case TrialKind.rushed:
    case TrialKind.winged:
    case TrialKind.rushedOdds:
    case TrialKind.wingedEvens:
      return {TrialAxis.gimmick};
    case TrialKind.doublesOnly:
    case TrialKind.halvesOnly:
    case TrialKind.matchingOnly:
    case TrialKind.plusMinusOnly:
      return {TrialAxis.playRelation};
    case TrialKind.finishWithMod:
    case TrialKind.finishWithPlusMinus:
    case TrialKind.finishByDoubling:
    case TrialKind.finishByHalving:
    case TrialKind.finishByMatching:
      return {TrialAxis.finish};
    case TrialKind.xlMods:
    case TrialKind.xsMods:
      return {TrialAxis.modDeal};
    case TrialKind.modifierPoint:
      return {TrialAxis.modDeal, TrialAxis.scoreObjective};
    case TrialKind.finalCard:
      return {TrialAxis.scoreObjective};
    case TrialKind.threeCardHand:
      return {TrialAxis.handSize};
    case TrialKind.ascendingOdds:
    case TrialKind.ascendingEvens:
    case TrialKind.descendingOdds:
    case TrialKind.descendingEvens:
      return {TrialAxis.climb};
  }
}

/// Whether two trials can run as a simultaneous 2X pair.
bool trialsCompatible(TrialSpec a, TrialSpec b) {
  // Same kind always conflicts (including two different hexed ranks).
  if (a.kind == b.kind) return false;
  final overlap = trialAxes(a.kind).intersection(trialAxes(b.kind));
  if (overlap.isNotEmpty) return false;
  // Climb and shared countdowns both own the turn-clock semantics.
  final kinds = {a.kind, b.kind};
  final climb = kinds.any(isClimbTrial);
  final matchClock = kinds.any(usesSharedTrialClock);
  if (climb && matchClock) return false;
  // No-mod pool cannot satisfy "Finish with a mod".
  if (kinds.contains(TrialKind.noModifiers) &&
      kinds.contains(TrialKind.finishWithMod)) {
    return false;
  }
  // Relation-every-prize vs a conflicting finish-by rule.
  if (_relationFinishConflict(a, b) || _relationFinishConflict(b, a)) {
    return false;
  }
  return true;
}

/// Whether every pair in [specs] is [trialsCompatible].
bool trialsMutuallyCompatible(List<TrialSpec> specs) {
  for (var i = 0; i < specs.length; i++) {
    for (var j = i + 1; j < specs.length; j++) {
      if (!trialsCompatible(specs[i], specs[j])) return false;
    }
  }
  return true;
}

bool _relationFinishConflict(TrialSpec relation, TrialSpec finish) {
  if (!isFinishConditionTrial(finish.kind)) return false;
  switch (relation.kind) {
    case TrialKind.doublesOnly:
      return finish.kind == TrialKind.finishByHalving ||
          finish.kind == TrialKind.finishByMatching;
    case TrialKind.halvesOnly:
      return finish.kind == TrialKind.finishByDoubling ||
          finish.kind == TrialKind.finishByMatching;
    case TrialKind.matchingOnly:
      return finish.kind == TrialKind.finishByDoubling ||
          finish.kind == TrialKind.finishByHalving;
    case TrialKind.plusMinusOnly:
      return finish.kind == TrialKind.finishByDoubling ||
          finish.kind == TrialKind.finishByHalving ||
          finish.kind == TrialKind.finishByMatching;
    default:
      return false;
  }
}

/// Player prize cards at deal. Null keeps the usual three.
int? playerStockCount(TrialKind kind) {
  switch (kind) {
    case TrialKind.fourStocks:
      return 4;
    default:
      return null;
  }
}

/// Opponent prize cards. Null keeps the usual three.
int? opponentStockCount(TrialKind kind) {
  switch (kind) {
    case TrialKind.oneStock:
      return 1;
    case TrialKind.twoStocks:
      return 2;
    case TrialKind.fourStocks:
      return 4;
    default:
      return null;
  }
}

/// Modifier slots at deal. Null keeps the usual three.
int? trialModifierCount(TrialKind kind) {
  switch (kind) {
    case TrialKind.fourStocks:
      return 4;
    case TrialKind.xlMods:
      return 3;
    default:
      return null;
  }
}

/// Charges dealt for a Score-with-[mod] trial. Mulligan gets an extra charge.
int scoreWithModCharges(String? modifier) => modifier == 'mulligan' ? 4 : 3;

/// Modifier pool for a trial. Null keeps the usual set.
List<String>? trialModifierPool(TrialKind kind) {
  switch (kind) {
    case TrialKind.xlMods:
      return TrialSpec.xlModifiers;
    default:
      return null;
  }
}

/// Amount for a dual ±N mod (`±4`, `±0.5`, …), or null when not one.
double? plusMinusAmount(String? modifier) {
  if (modifier == null || !modifier.startsWith('±')) return null;
  return double.tryParse(modifier.substring(1));
}

/// True for calculation mods that adjust the play's result (2×, +N, −N, ±N).
bool isValueModifier(String modifier) {
  if (modifier == '2x' || plusMinusAmount(modifier) != null) return true;
  if (modifier.startsWith('+') || modifier.startsWith('-')) {
    return double.tryParse(modifier.substring(1)) != null;
  }
  return false;
}

/// Mods selected with a play rather than used instantly (value mods + Shield).
bool isAttachableModifier(String modifier) =>
    modifier == 'shield' || isValueModifier(modifier);

/// Applies a value modifier to [value]. Unknown or null leave it unchanged.
/// Dual ±N mods are not applied here — validation tries both +N and −N.
double applyModifierValue(double value, String? modifier) {
  if (modifier == null || plusMinusAmount(modifier) != null) return value;
  if (modifier == '2x') return value * 2;
  if (modifier.startsWith('+')) {
    final n = double.tryParse(modifier.substring(1));
    return n == null ? value : value + n;
  }
  if (modifier.startsWith('-')) {
    final n = double.tryParse(modifier.substring(1));
    return n == null ? value : value - n;
  }
  return value;
}

/// Applies value mods: additives first (in order), then one 2× if present.
/// Shield is ignored. ±N must be expanded by the caller into +N/−N.
double applyModifierStack(double value, List<String> modifiers) {
  var v = value;
  var doubleIt = false;
  for (final m in modifiers) {
    if (m == '2x') {
      doubleIt = true;
      continue;
    }
    if (m == 'shield' || plusMinusAmount(m) != null) continue;
    v = applyModifierValue(v, m);
  }
  if (doubleIt) v *= 2;
  return v;
}

/// Expands each ±N in [modifiers] into concrete +N / −N stacks.
List<List<String>> expandPlusMinusModifierStacks(List<String> modifiers) {
  var stacks = <List<String>>[[]];
  for (final m in modifiers) {
    final pm = plusMinusAmount(m);
    if (pm == null) {
      for (final stack in stacks) {
        stack.add(m);
      }
      continue;
    }
    final label = pm == pm.truncateToDouble() ? '${pm.toInt()}' : '$pm';
    stacks = [
      for (final stack in stacks) ...[
        [...stack, '+$label'],
        [...stack, '-$label'],
      ],
    ];
  }
  return stacks;
}

/// Whether [raw] reaches [target] after applying [modifiers] (±N tries both).
bool reachesFieldWithModifiers(
  double raw,
  double target,
  List<String> modifiers, {
  bool allowMatch = false,
}) {
  final valueMods = [
    for (final m in modifiers)
      if (m == '2x' || isValueModifier(m)) m,
  ];
  if (valueMods.isEmpty) {
    return reachesFieldTarget(raw, target, allowMatch: allowMatch);
  }
  for (final stack in expandPlusMinusModifierStacks(valueMods)) {
    if (reachesFieldTarget(
      applyModifierStack(raw, stack),
      target,
      allowMatch: allowMatch,
    )) {
      return true;
    }
  }
  return false;
}

/// Field relation after applying value mods (±N tries both signs).
FieldPlayRelation? fieldRelationWithModifiers(
  double raw,
  double lastVal,
  List<String> modifiers,
) {
  final valueMods = [
    for (final m in modifiers)
      if (m == '2x' || isValueModifier(m)) m,
  ];
  if (valueMods.isEmpty) return fieldPlayRelation(raw, lastVal);
  FieldPlayRelation? fallback;
  for (final stack in expandPlusMinusModifierStacks(valueMods)) {
    final rel = fieldPlayRelation(applyModifierStack(raw, stack), lastVal);
    if (rel == FieldPlayRelation.doubled || rel == FieldPlayRelation.halved) {
      return rel;
    }
    fallback ??= rel;
  }
  return fallback;
}

/// True when [result] doubles or halves [lastVal] (matching does not count).
bool reachesDoubleOrHalf(double result, double lastVal) =>
    result == lastVal * 2 || result == lastVal / 2;

/// Dual ±[amount] succeeds when either adjusted result doubles or halves the field.
bool pmReachesField(double baseResult, double lastVal, double amount) =>
    reachesDoubleOrHalf(baseResult + amount, lastVal) ||
    reachesDoubleOrHalf(baseResult - amount, lastVal);

/// ±4 helper kept for existing call sites / tests.
bool pm4ReachesField(double baseResult, double lastVal) =>
    pmReachesField(baseResult, lastVal, 4);

/// Grey-numeral half ranks from Downscale (5.5, 6.5, …).
bool isHalfValueRank(String value) {
  final v = double.tryParse(value);
  return v != null && v != v.roundToDouble();
}

String formatClimbNumber(double value) {
  if (value == value.roundToDouble()) return '${value.round()}';
  return value.toString();
}

/// Printed numeric value for size mods. Null when the card has no single number.
double? sizeModBaseValue(String card) {
  switch (card.toLowerCase()) {
    case 'a':
      return null; // callers treat unresolved ace specially
    case 'jkr':
      return 0.5;
    case 'j':
      return 11;
    case 'q':
      return 12;
    case 'k':
      return 13;
    default:
      return double.tryParse(card);
  }
}

/// Downscale target: 7–14, or unresolved ace → 7. Seven becomes 4.5.
bool canDownscaleCard(String card) {
  if (card == 'a') return true;
  final v = sizeModBaseValue(card);
  return v != null && v >= 7 && v <= 14;
}

/// Upscale target: joker / 1–7, or unresolved ace → 2. Seven becomes locked 14.
bool canUpscaleCard(String card) {
  if (card == 'a') return true;
  if (card == 'jkr') return true;
  final v = sizeModBaseValue(card);
  return v != null && v >= 1 && v <= 7;
}

/// Transformed face after Downscale, or null if [card] is not a target.
String? downscaleHandCard(String card) {
  if (card == 'a') return '7';
  if (card == '7') return '4.5';
  final v = sizeModBaseValue(card);
  if (v == null || v < 7 || v > 14) return null;
  return formatClimbNumber(v / 2);
}

/// Transformed face after Upscale, or null if [card] is not a target.
/// Upscaled 7 becomes `'14'` — a fixed fourteen, not a swipable ace.
String? upscaleHandCard(String card) {
  if (card == 'a') return '2';
  if (card == 'jkr') return '1';
  if (card == '7') return '14';
  final v = sizeModBaseValue(card);
  if (v == null || v < 1 || v > 7) return null;
  return climbRankFromValue((v * 2).round());
}

/// High ranks useful for Downscale (7–14 / ace). Used to bias post-point draws.
bool isDownscaleDrawBiasCard(String card) => canDownscaleCard(card);

/// Low ranks useful for Upscale (joker / 1–7 / ace). Used to bias post-point draws.
bool isUpscaleDrawBiasCard(String card) => canUpscaleCard(card);

/// After the 1st or 2nd prize (3→2 or 2→1 stocks left), bias the next draw.
bool shouldBiasSizeTrialDraw(int prizesBefore) =>
    prizesBefore == 3 || prizesBefore == 2;

/// Ace is locked for a parity / range deck. Null leaves the usual choice.
int? lockedAceValue(TrialKind kind) {
  switch (kind) {
    case TrialKind.evens:
    case TrialKind.highs:
      return 14;
    case TrialKind.odds:
    case TrialKind.lows:
    case TrialKind.singleDigits:
      return 1;
    default:
      return null;
  }
}

/// 34-card player deck built from [ranks]. Seven ranks → five copies minus one
/// non-ace. Eight ranks → four copies plus two top-ups.
List<String> rangeDeck(List<String> ranks, Random random) {
  final copies = ranks.length <= 7 ? 5 : 4;
  final deck = <String>[for (final rank in ranks) for (var i = 0; i < copies; i++) rank];
  while (deck.length > 34) {
    final drop = deck.indexWhere((card) => card != 'a');
    if (drop >= 0) {
      deck.removeAt(drop);
    } else {
      deck.removeLast();
    }
  }
  while (deck.length < 34) {
    deck.add(ranks[random.nextInt(ranks.length)]);
  }
  deck.shuffle(random);
  return deck;
}

/// 34-card player deck. Evens include Q and the 14 ace. Odds include the 1 ace.
/// Jokers are left out of both. Five of each rank, then one non-ace is dropped.
List<String> parityDeck({required bool evens, required Random random}) {
  return rangeDeck(evens ? TrialSpec.evenRanks : TrialSpec.oddRanks, random);
}

/// High cards only: 8–K plus the 14 ace. No lows or joker.
List<String> highsDeck(Random random) => rangeDeck(TrialSpec.highRanks, random);

/// Low cards only: 2–7, the 1 ace, and joker.
List<String> lowsDeck(Random random) => rangeDeck(TrialSpec.lowRanks, random);

/// Single digits only: 1-9, with the ace always the 1. No faces, no joker.
List<String> singleDigitsDeck(Random random) => rangeDeck(TrialSpec.singleDigitRanks, random);

/// XL cards deck: 4 of each regular rank, 3 jokers, 3 of each 15-20 (73 cards).
/// Callers deal 34/34 from the shuffled deck; a few cards sit out.
List<String> xlCardsDeck(Random random) {
  const regular = ['2', '3', '4', '5', '6', '7', '8', '9', '10', 'j', 'q', 'k', 'a'];
  final deck = <String>[
    for (final rank in regular) for (var i = 0; i < 4; i++) rank,
    for (var i = 0; i < 3; i++) 'jkr',
    for (final rank in TrialSpec.xlCardRanks) for (var i = 0; i < 3; i++) rank,
  ];
  deck.shuffle(random);
  return deck;
}

/// Binary hybrid id encoding both faces, e.g. `bin:2:10`.
String binaryCardId(String evenFace, String oddFace) => 'bin:$evenFace:$oddFace';

bool isBinaryCard(String value) => value.startsWith('bin:');

/// Pair for a Binary trial whose [TrialSpec.card] is the even-second face.
(String, String)? binaryPairFor(String? evenFace) {
  if (evenFace == null) return null;
  for (final pair in TrialSpec.binaryPairs) {
    if (pair.$1 == evenFace) return pair;
  }
  return null;
}

String binaryPairLabel(String? evenFace) {
  final pair = binaryPairFor(evenFace);
  if (pair == null) return evenFace ?? '';
  return '${cardLabel(pair.$1, null)}/${cardLabel(pair.$2, null)}';
}

(String, String)? parseBinaryCard(String value) {
  if (!isBinaryCard(value)) return null;
  final parts = value.split(':');
  if (parts.length != 3) return null;
  return (parts[1], parts[2]);
}

/// Face shown for [seconds] remaining: even → first, odd → second.
String binaryFaceAt(String card, int seconds) {
  final pair = parseBinaryCard(card);
  if (pair == null) return card;
  return seconds.isEven ? pair.$1 : pair.$2;
}

/// Both faces an AI may choose for a Binary hybrid. Empty when [card] is not
/// binary. Does not involve the player timer.
List<String> binaryAiFaces(String card) {
  final pair = parseBinaryCard(card);
  if (pair == null) return const [];
  return [pair.$1, pair.$2];
}

bool isClimbTrial(TrialKind? kind) =>
    kind == TrialKind.ascendingOdds ||
    kind == TrialKind.ascendingEvens ||
    kind == TrialKind.descendingOdds ||
    kind == TrialKind.descendingEvens;

/// Printed numeric value for climb trials. Ace and joker are excluded (null).
int? climbBaseValue(String card) {
  switch (card.toLowerCase()) {
    case 'a':
    case 'jkr':
      return null;
    case 'j':
      return 11;
    case 'q':
      return 12;
    case 'k':
      return 13;
    default:
      return int.tryParse(card);
  }
}

bool climbCardAffected(String card, TrialKind kind) {
  final base = climbBaseValue(card);
  if (base == null) return false;
  switch (kind) {
    case TrialKind.ascendingOdds:
    case TrialKind.descendingOdds:
      return base.isOdd;
    case TrialKind.ascendingEvens:
    case TrialKind.descendingEvens:
      return base.isEven;
    default:
      return false;
  }
}

String climbRankFromValue(int value) {
  switch (value) {
    case 11:
      return 'j';
    case 12:
      return 'q';
    case 13:
      return 'k';
    default:
      return '$value';
  }
}

/// Face after [elapsed] player-turn seconds. Resets to base when elapsed is 0.
String climbFaceAt(String card, TrialKind kind, int elapsed) {
  if (!climbCardAffected(card, kind)) return card;
  final base = climbBaseValue(card)!;
  final ascending =
      kind == TrialKind.ascendingOdds || kind == TrialKind.ascendingEvens;
  final odds =
      kind == TrialKind.ascendingOdds || kind == TrialKind.descendingOdds;
  final cap = odds ? 13 : 14;
  final floor = odds ? 1 : 2;
  final stepped = ascending ? base + elapsed : base - elapsed;
  final value = ascending ? min(stepped, cap) : max(stepped, floor);
  return climbRankFromValue(value);
}

/// How often a Chaotic card advances one face during the player's turn.
const Duration kChaoticStepDuration = Duration(milliseconds: 200);

/// Chaotic oscillation faces from 0.5 up through 14.
const List<String> kChaoticFaces = [
  'jkr',
  '1',
  '2',
  '3',
  '4',
  '5',
  '6',
  '7',
  '8',
  '9',
  '10',
  'j',
  'q',
  'k',
  '14',
];

/// Triangle-wave face for a Chaotic card after [tick] 200ms steps.
/// 0.5 → … → 14 → … → 0.5, repeating. Only advanced on the player's turn.
String chaoticFaceAt(int tick) {
  const faces = kChaoticFaces;
  final span = faces.length - 1;
  final period = span * 2;
  final t = tick % period;
  final index = t <= span ? t : period - t;
  return faces[index];
}

/// Binary deck: 5 of each non-pair rank, 3 jokers (unless the pair is the
/// joker), and 10 hybrids. Ace faces use tokens `1` / `14` and still strip `a`.
List<String> binaryDeck(String evenFace, String oddFace, Random random) {
  const regular = ['2', '3', '4', '5', '6', '7', '8', '9', '10', 'j', 'q', 'k', 'a'];
  final hybrid = binaryCardId(evenFace, oddFace);
  final excluded = <String>{evenFace, oddFace};
  if (evenFace == '1' || oddFace == '1' || evenFace == '14' || oddFace == '14') {
    excluded.add('a');
  }
  final includeJokers = evenFace != 'jkr' && oddFace != 'jkr';
  final deck = <String>[
    for (final rank in regular)
      if (!excluded.contains(rank))
        for (var i = 0; i < 5; i++) rank,
    if (includeJokers)
      for (var i = 0; i < 3; i++) 'jkr',
    for (var i = 0; i < 10; i++) hybrid,
  ];
  deck.shuffle(random);
  return deck;
}

/// True for the grey high cards used only in the XL cards trial.
bool isXlCardRank(String value) => TrialSpec.xlCardRanks.contains(value.toLowerCase());

/// Cards each side holds at the start of a turn. Three in the 3-card hand
/// trial, two everywhere else.
int trialHandSize(TrialKind? kind) => kind == TrialKind.threeCardHand ? 3 : 2;

/// How a play landed relative to the field card.
enum FieldPlayRelation { doubled, halved, matched }

/// Relation of [result] to [lastVal], if any.
FieldPlayRelation? fieldPlayRelation(double result, double lastVal) {
  if (result == lastVal * 2) return FieldPlayRelation.doubled;
  if (result == lastVal / 2) return FieldPlayRelation.halved;
  if (result == lastVal) return FieldPlayRelation.matched;
  return null;
}

/// Whether [result] doubled the field. False when it halved. Null otherwise.
bool? resultIsDouble(double result, double lastVal) {
  switch (fieldPlayRelation(result, lastVal)) {
    case FieldPlayRelation.doubled:
      return true;
    case FieldPlayRelation.halved:
      return false;
    default:
      return null;
  }
}

/// Double/halve always count; matching only when [allowMatch] is on.
bool reachesFieldTarget(double result, double lastVal, {required bool allowMatch}) {
  final relation = fieldPlayRelation(result, lastVal);
  if (relation == FieldPlayRelation.doubled || relation == FieldPlayRelation.halved) {
    return true;
  }
  return allowMatch && relation == FieldPlayRelation.matched;
}

/// A valid play scores unless the trial withholds the prize.
bool playGrantsTrialPrize(
  TrialSpec? spec, {
  required String? modifier,
  required List<String> ops,
  FieldPlayRelation? relation,
}) {
  if (spec == null) return true;
  switch (spec.kind) {
    case TrialKind.plusMinusOnly:
      return ops.contains('+') || ops.contains('-');
    case TrialKind.doublesOnly:
      return relation == FieldPlayRelation.doubled;
    case TrialKind.halvesOnly:
      return relation == FieldPlayRelation.halved;
    case TrialKind.matchingOnly:
      return relation == FieldPlayRelation.matched;
    default:
      return true;
  }
}

/// Whether a scoring play uses the required card, alone or inside +/−.
bool scoringPlayUsesCard(TrialSpec spec, List<String> cards, List<int> aceValues) {
  if (spec.kind != TrialKind.finalCard || spec.card == null) return true;
  if (spec.card != 'a') return cards.contains(spec.card);
  var aceIndex = 0;
  for (final card in cards) {
    if (card != 'a') continue;
    final value = aceIndex < aceValues.length ? aceValues[aceIndex] : 14;
    aceIndex++;
    if (value == (spec.aceValue ?? 14)) return true;
  }
  return false;
}

/// Every distinct trial, including Score with 1 and Score with 14 as two.
Set<String> get kTrialCompletionIds => {
      for (final kind in TrialKind.values)
        if (kind != TrialKind.modifierPoint &&
            kind != TrialKind.finalCard &&
            kind != TrialKind.hexed &&
            kind != TrialKind.charmed &&
            kind != TrialKind.binary &&
            kind != TrialKind.chaotic &&
            kind != TrialKind.rushed &&
            kind != TrialKind.winged)
          kind.name,
      for (final modifier in TrialSpec.modifiers) 'point:$modifier',
      for (final modifier in TrialSpec.exclusiveModifiers) 'point:$modifier',
      for (final rank in TrialSpec.uniqueCardRanks)
        if (rank != 'a') 'finish:$rank',
      'finish:a:1',
      'finish:a:14',
      for (final rank in TrialSpec.uniqueCardRanks) 'hexed:$rank',
      for (final rank in TrialSpec.uniqueCardRanks) 'charmed:$rank',
      for (final pair in TrialSpec.binaryPairs) 'binary:${pair.$1}',
      for (final rank in TrialSpec.uniqueCardRanks) 'chaotic:$rank',
      for (final rank in TrialSpec.uniqueCardRanks) 'rushed:$rank',
      for (final rank in TrialSpec.uniqueCardRanks) 'winged:$rank',
    };

/// Stable id for recording that [spec] has been completed. Null when [spec]
/// does not name one of [kTrialCompletionIds].
String? trialCompletionId(TrialSpec spec) {
  final String id;
  switch (spec.kind) {
    case TrialKind.modifierPoint:
      id = 'point:${spec.modifier}';
    case TrialKind.finalCard:
      id = spec.card == 'a' ? 'finish:a:${spec.aceValue}' : 'finish:${spec.card}';
    case TrialKind.hexed:
      id = 'hexed:${spec.card}';
    case TrialKind.charmed:
      id = 'charmed:${spec.card}';
    case TrialKind.binary:
      id = 'binary:${spec.card}';
    case TrialKind.chaotic:
      id = 'chaotic:${spec.card}';
    case TrialKind.rushed:
      id = 'rushed:${spec.card}';
    case TrialKind.winged:
      id = 'winged:${spec.card}';
    default:
      id = spec.kind.name;
  }
  return kTrialCompletionIds.contains(id) ? id : null;
}

/// The Unlocks gallery id earned by completing [spec], if that trial has one.
/// Finishing with either ace value unlocks the one ace card.
String? inversionIdForCompletedTrial(TrialSpec spec) {
  switch (spec.kind) {
    case TrialKind.finalCard:
      final card = spec.card;
      if (card == null || !TrialSpec.uniqueCardRanks.contains(card)) return null;
      return 'card:$card';
    case TrialKind.modifierPoint:
      final modifier = spec.modifier;
      if (modifier == null) return null;
      if (TrialSpec.modifiers.contains(modifier) ||
          TrialSpec.exclusiveModifiers.contains(modifier)) {
        return 'mod:$modifier';
      }
      return null;
    case TrialKind.oneStock:
      return 'mod:shield';
    default:
      return null;
  }
}

/// Single-rank card gimmicks (not parity-wide rushedOdds / wingedEvens).
bool isSingleCardGimmick(TrialKind kind) {
  switch (kind) {
    case TrialKind.charmed:
    case TrialKind.hexed:
    case TrialKind.chaotic:
    case TrialKind.rushed:
    case TrialKind.winged:
      return true;
    default:
      return false;
  }
}

/// Affected rank for a single-card gimmick trial, or null.
String? singleCardGimmickRank(TrialSpec? spec) =>
    spec != null && isSingleCardGimmick(spec.kind) ? spec.card : null;

/// Appends [extra] copies of [rank] to [base] and shuffles.
List<String> withExtraRankCopies(
  List<String> base,
  String rank, {
  int extra = 2,
  required Random random,
}) {
  final deck = <String>[...base, for (var i = 0; i < extra; i++) rank];
  deck.shuffle(random);
  return deck;
}

/// The cursed card rank of a Hexed trial, or null for any other trial.
String? hexedRank(TrialSpec? spec) => spec?.kind == TrialKind.hexed ? spec!.card : null;

/// Whether playing [cards] without a successful double/half costs a point.
/// The same rule applies to the player and the opponent.
bool hexedPlayPenalized(TrialSpec? spec, List<String> cards) {
  final rank = hexedRank(spec);
  return rank != null && cards.contains(rank);
}

/// The card currently hexed on screen. Its face is drawn black with cream type
/// and replaces any equipped card variant, for everyone's copy of that card.
class HexedCard {
  static String? rank;

  static bool matches(String value, {bool isJoker = false}) {
    final r = rank;
    if (r == null) return false;
    return InversionEquip.cardMatches('card:$r', value, isJoker: isJoker);
  }
}

/// The blessed card rank of a Charmed trial, or null for any other trial.
String? charmedRank(TrialSpec? spec) => spec?.kind == TrialKind.charmed ? spec!.card : null;

/// Whether a scoring play with [cards] earns a second point. The caller only
/// asks after a valid double/half has already scored, for either side.
bool charmedPlayDoubled(TrialSpec? spec, List<String> cards) {
  final rank = charmedRank(spec);
  return rank != null && cards.contains(rank);
}

/// The card currently charmed on screen. Its face is drawn seafoam green with
/// cream type and replaces any equipped card variant, for everyone's copy.
class CharmedCard {
  static String? rank;

  static bool matches(String value, {bool isJoker = false}) {
    final r = rank;
    if (r == null) return false;
    return InversionEquip.cardMatches('card:$r', value, isJoker: isJoker);
  }
}

/// The oscillating card rank of a Chaotic trial, or null for any other trial.
String? chaoticRank(TrialSpec? spec) =>
    spec?.kind == TrialKind.chaotic ? spec!.card : null;

/// True when [card] is the Chaotic trial's designated rank.
bool isChaoticRankCard(String card, String? rank) {
  if (rank == null) return false;
  return InversionEquip.cardMatches('card:$rank', card, isJoker: card == 'jkr');
}

/// The card currently chaotic on screen. Cloudy purple/grey/blue face with cream
/// type; wins over equipped variants. Hand copies keep this mark while cycling.
class ChaoticCard {
  static String? rank;

  static bool matches(String value, {bool isJoker = false}) {
    final r = rank;
    if (r == null) return false;
    return InversionEquip.cardMatches('card:$r', value, isJoker: isJoker);
  }
}

/// The rushed card rank of a single-card Rushed trial, or null otherwise.
String? rushedRank(TrialSpec? spec) =>
    spec?.kind == TrialKind.rushed ? spec!.card : null;

/// True when [spec] is the all-odds Rushed trial.
bool isRushedOddsTrial(TrialSpec? spec) => spec?.kind == TrialKind.rushedOdds;

/// True when [card] is the designated [rank] (ace matches 1/14/a).
bool cardMatchesTrialRank(String card, String? rank) {
  if (rank == null) return false;
  return InversionEquip.cardMatches('card:$rank', card, isJoker: card == 'jkr');
}

/// Odd parity for Rushed Odds (ace as 1). Jokers and the 14-ace are excluded.
bool cardMatchesOddParity(String card) {
  final v = card.toLowerCase();
  if (v == 'jkr' || v == '0.5' || v == '14') return false;
  if (v == 'a' || v == '1') return true;
  for (final rank in TrialSpec.oddRanks) {
    if (rank == 'a') continue;
    if (cardMatchesTrialRank(card, rank)) return true;
  }
  return false;
}

/// Even parity for Winged Evens (ace as 14). Jokers and the 1-ace are excluded.
bool cardMatchesEvenParity(String card) {
  final v = card.toLowerCase();
  if (v == 'jkr' || v == '0.5' || v == '1') return false;
  if (v == 'a' || v == '14') return true;
  for (final rank in TrialSpec.evenRanks) {
    if (rank == 'a') continue;
    if (cardMatchesTrialRank(card, rank)) return true;
  }
  return false;
}

/// The card currently rushed on screen. Red face with cream type.
/// [allOdds] paints every odd card (Rushed Odds trial).
class RushedCard {
  static String? rank;
  static bool allOdds = false;

  static bool matches(String value, {bool isJoker = false}) {
    if (allOdds) return !isJoker && cardMatchesOddParity(value);
    final r = rank;
    if (r == null) return false;
    return InversionEquip.cardMatches('card:$r', value, isJoker: isJoker);
  }
}

/// The winged card rank of a single-card Winged trial, or null otherwise.
String? wingedRank(TrialSpec? spec) =>
    spec?.kind == TrialKind.winged ? spec!.card : null;

/// True when [spec] is the all-evens Winged trial.
bool isWingedEvensTrial(TrialSpec? spec) =>
    spec?.kind == TrialKind.wingedEvens;

/// The card currently winged on screen. Blue→lavender diagonal with cream type.
/// [allEvens] paints every even card (Winged Evens trial).
class WingedCard {
  static String? rank;
  static bool allEvens = false;

  static bool matches(String value, {bool isJoker = false}) {
    if (allEvens) return !isJoker && cardMatchesEvenParity(value);
    final r = rank;
    if (r == null) return false;
    return InversionEquip.cardMatches('card:$r', value, isJoker: isJoker);
  }
}


/// The inverted card and modifier worn in matches. One of each.
class InversionEquip {
  static String? card;
  static String? mod;

  static bool matchesCard(String value, {bool isJoker = false}) =>
      cardMatches(card, value, isJoker: isJoker);

  /// True when [id] is an equipped card inversion for this face value.
  /// The viewer does not need to own or equip that inversion.
  static bool cardMatches(String? id, String value, {bool isJoker = false}) {
    if (id == null || !id.startsWith('card:')) return false;
    final rank = id.substring(5);
    if (isJoker || value.toLowerCase() == 'jkr') return rank == 'jkr';
    final v = value.toLowerCase();
    if (rank == 'a') return v == 'a' || v == '1' || v == '14';
    return v == rank;
  }

  static bool matchesMod(String type) => mod == 'mod:$type';
}

/// Winning the match completes the trial, plus the extra objective when there is one.
bool isFinishConditionTrial(TrialKind? kind) =>
    kind == TrialKind.finishWithMod ||
    kind == TrialKind.finishWithPlusMinus ||
    kind == TrialKind.finishByDoubling ||
    kind == TrialKind.finishByHalving ||
    kind == TrialKind.finishByMatching;

/// Whether the final scoring play met a Finish-with/by trial's condition.
bool finishPlaySatisfied(
  TrialSpec spec, {
  required String? modifier,
  required List<String> ops,
  FieldPlayRelation? relation,
}) {
  switch (spec.kind) {
    case TrialKind.finishWithMod:
      return modifier != null;
    case TrialKind.finishWithPlusMinus:
      return ops.contains('+') || ops.contains('-');
    case TrialKind.finishByDoubling:
      return relation == FieldPlayRelation.doubled;
    case TrialKind.finishByHalving:
      return relation == FieldPlayRelation.halved;
    case TrialKind.finishByMatching:
      return relation == FieldPlayRelation.matched;
    default:
      return false;
  }
}

bool trialObjectiveMet(TrialSpec spec, {required bool scoredWithMod, required bool finalPlayOk}) {
  switch (spec.kind) {
    case TrialKind.modifierPoint:
      return scoredWithMod;
    case TrialKind.finalCard:
      return finalPlayOk;
    case TrialKind.finishWithMod:
    case TrialKind.finishWithPlusMinus:
    case TrialKind.finishByDoubling:
    case TrialKind.finishByHalving:
    case TrialKind.finishByMatching:
      return finalPlayOk;
    default:
      return true;
  }
}

/// Prize cards each side starts with in a Lucky Mode multiplayer game.
const int kLuckyStocks = 4;

/// Effect kinds Lucky Mode can roll. Each game picks two distinct kinds.
enum LuckyEffectKind { charmed, hexed, chaotic, binary, rushed, winged }

/// One Lucky Mode effect: a kind plus its card (or Binary even-face).
class LuckyEffect {
  final LuckyEffectKind kind;
  final String card;

  const LuckyEffect(this.kind, this.card);

  String get labelPrefix {
    switch (kind) {
      case LuckyEffectKind.charmed:
        return 'Charmed ';
      case LuckyEffectKind.hexed:
        return 'Hexed ';
      case LuckyEffectKind.chaotic:
        return 'Chaotic ';
      case LuckyEffectKind.binary:
        return 'Binary ';
      case LuckyEffectKind.rushed:
        return 'Rushed ';
      case LuckyEffectKind.winged:
        return 'Winged ';
    }
  }

  String get labelValue {
    switch (kind) {
      case LuckyEffectKind.binary:
        return binaryPairLabel(card);
      case LuckyEffectKind.charmed:
      case LuckyEffectKind.hexed:
      case LuckyEffectKind.chaotic:
      case LuckyEffectKind.rushed:
      case LuckyEffectKind.winged:
        return hexedCardLabel(card);
    }
  }

  String get label => '$labelPrefix$labelValue';

  Map<String, String> toJson() => {'kind': kind.name, 'card': card};

  static LuckyEffect? fromJson(Map<dynamic, dynamic>? data) {
    if (data == null) return null;
    var kindName = data['kind']?.toString();
    final card = data['card']?.toString();
    if (kindName == null || card == null || card.isEmpty) return null;
    // Legacy rename: Magnetic → Winged.
    if (kindName == 'magnetic') kindName = 'winged';
    for (final kind in LuckyEffectKind.values) {
      if (kind.name == kindName) return LuckyEffect(kind, card);
    }
    return null;
  }
}

/// Migrates persisted trial ids from the Magnetic → Winged rename.
String migrateTrialCompletionId(String id) {
  if (id == 'magneticEvens') return 'wingedEvens';
  if (id.startsWith('magnetic:')) return 'winged:${id.substring('magnetic:'.length)}';
  return id;
}

LuckyEffect _rollLuckyEffect(LuckyEffectKind kind, Random rng) {
  switch (kind) {
    case LuckyEffectKind.binary:
      final pair = TrialSpec.binaryPairs[rng.nextInt(TrialSpec.binaryPairs.length)];
      return LuckyEffect(kind, pair.$1);
    case LuckyEffectKind.charmed:
    case LuckyEffectKind.hexed:
    case LuckyEffectKind.chaotic:
    case LuckyEffectKind.rushed:
    case LuckyEffectKind.winged:
      final ranks = TrialSpec.uniqueCardRanks;
      return LuckyEffect(kind, ranks[rng.nextInt(ranks.length)]);
  }
}

/// Rolls two Lucky effects of different kinds. Card/pair targets are independent,
/// so two effects may name the same rank. Type-first keeps Binary as common as
/// Charmed/Hexed/Chaotic in Versus.
List<LuckyEffect> rollLuckyEffects(Random rng) {
  final kinds = List<LuckyEffectKind>.from(LuckyEffectKind.values)..shuffle(rng);
  return [
    _rollLuckyEffect(kinds[0], rng),
    _rollLuckyEffect(kinds[1], rng),
  ];
}

/// Firebase payload for a Lucky Mode roll.
Map<String, dynamic> luckyEffectsToFirebase(List<LuckyEffect> effects) => {
      'effects': [for (final e in effects) e.toJson()],
    };

/// Reads Lucky effects from Firebase. Supports the legacy `{charmed, hexed}` shape.
List<LuckyEffect> luckyEffectsFromFirebase(Map<dynamic, dynamic>? data) {
  if (data == null) return const [];
  final raw = data['effects'];
  if (raw is List) {
    final out = <LuckyEffect>[];
    for (final item in raw) {
      if (item is Map) {
        final effect = LuckyEffect.fromJson(Map<dynamic, dynamic>.from(item));
        if (effect != null) out.add(effect);
      }
    }
    return out;
  }
  final charmed = data['charmed']?.toString();
  final hexed = data['hexed']?.toString();
  if (charmed != null &&
      charmed.isNotEmpty &&
      hexed != null &&
      hexed.isNotEmpty) {
    return [
      LuckyEffect(LuckyEffectKind.charmed, charmed),
      LuckyEffect(LuckyEffectKind.hexed, hexed),
    ];
  }
  return const [];
}

String? luckyCardOf(List<LuckyEffect> effects, LuckyEffectKind kind) {
  for (final effect in effects) {
    if (effect.kind == kind) return effect.card;
  }
  return null;
}

/// Completion ids for every per-card trial of [kind] (Charmed, Hexed, …).
Set<String> gimmickTrialCompletionIds(TrialKind kind) {
  switch (kind) {
    case TrialKind.binary:
      return {for (final pair in TrialSpec.binaryPairs) 'binary:${pair.$1}'};
    case TrialKind.charmed:
    case TrialKind.hexed:
    case TrialKind.chaotic:
    case TrialKind.rushed:
    case TrialKind.winged:
      return {for (final rank in TrialSpec.uniqueCardRanks) '${kind.name}:$rank'};
    case TrialKind.rushedOdds:
    case TrialKind.wingedEvens:
      return {kind.name};
    default:
      return const {};
  }
}

/// Whether [completed] includes every trial id for the gimmick [kind].
bool completedEveryGimmickTrial(Set<String> completed, TrialKind kind) {
  final ids = gimmickTrialCompletionIds(kind);
  return ids.isNotEmpty && completed.containsAll(ids);
}

/// Per-card gimmicks rolled in 3X Arcade. A card may carry up to two at once.
enum ArcadeGimmick { charmed, hexed, binary, chaotic, winged, rushed }

/// Chance each gimmick kind is independently rolled onto a 3X Arcade draw.
const double kArcadeGimmickChance = 0.02;

/// Max distinct gimmicks on one 3X Arcade card.
const int kArcadeGimmickMax = 2;

/// Rolls 3X Arcade tags for [baseCard]. Binary may rewrite the face to a hybrid.
({String card, Set<ArcadeGimmick> gimmicks}) rollArcadeDealtCard(
  String baseCard,
  Random random, {
  double chance = kArcadeGimmickChance,
  int max = kArcadeGimmickMax,
}) {
  final kinds = List<ArcadeGimmick>.from(ArcadeGimmick.values)..shuffle(random);
  final gimmicks = <ArcadeGimmick>{};
  for (final kind in kinds) {
    if (gimmicks.length >= max) break;
    if (random.nextDouble() < chance) gimmicks.add(kind);
  }
  var card = baseCard;
  if (gimmicks.contains(ArcadeGimmick.binary)) {
    final pair = TrialSpec.binaryPairs[random.nextInt(TrialSpec.binaryPairs.length)];
    card = binaryCardId(pair.$1, pair.$2);
  }
  return (card: card, gimmicks: gimmicks);
}
