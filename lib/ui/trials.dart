import 'dart:math';

/// A single Trials challenge. Every trial is played at Sharp's base clock
/// except the challenges that replace that clock.
enum TrialKind {
  noModifiers,
  threeSeconds,
  twoSeconds,
  twoStocks,
  oneStock,
  fourStocks,
  evens,
  odds,
  modsOnly,
  plusMinusOnly,
  modifierPoint,
  finalCard,
  countdown,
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

  /// One of each card in a deck. The ace is the single 1(4) face.
  static const List<String> uniqueCardRanks = [
    '2', '3', '4', '5', '6', '7', '8', '9', '10', 'j', 'q', 'k', 'a', 'jkr',
  ];

  static const List<String> evenRanks = ['2', '4', '6', '8', '10', 'q', 'a'];
  static const List<String> oddRanks = ['3', '5', '7', '9', 'j', 'k', 'a'];
  static const List<String> highRanks = ['8', '9', '10', 'j', 'q', 'k', 'a'];
  static const List<String> lowRanks = ['2', '3', '4', '5', '6', '7', 'a', 'jkr'];
  static const List<String> singleDigitRanks = ['a', '2', '3', '4', '5', '6', '7', '8', '9'];

  /// Every distinct trial a player can complete. Matches [kTrialCompletionIds]:
  /// the base kinds, each modifier-point challenge, and each finish-card
  /// challenge (ace 1 and ace 14 counted separately).
  static List<TrialSpec> get allDistinct => [
        for (final kind in TrialKind.values)
          if (kind != TrialKind.modifierPoint &&
              kind != TrialKind.finalCard &&
              kind != TrialKind.hexed &&
              kind != TrialKind.charmed)
            TrialSpec(kind),
        for (final modifier in modifiers) TrialSpec(TrialKind.modifierPoint, modifier: modifier),
        for (final rank in uniqueCardRanks)
          if (rank != 'a') TrialSpec(TrialKind.finalCard, card: rank),
        const TrialSpec(TrialKind.finalCard, card: 'a', aceValue: 1),
        const TrialSpec(TrialKind.finalCard, card: 'a', aceValue: 14),
        // 1(4) is a single hexed card: either of its values counts.
        for (final rank in uniqueCardRanks) TrialSpec(TrialKind.hexed, card: rank),
        // Likewise 1(4) is one charmed card.
        for (final rank in uniqueCardRanks) TrialSpec(TrialKind.charmed, card: rank),
      ];

  /// Picks uniformly among [allDistinct], so "Point with +3" and "Finish with 7"
  /// show up as often as "No modifiers". Rolling by [TrialKind] alone buried the
  /// specific mod/card challenges (~1% each vs ~9% for a base kind).
  static TrialSpec roll(Random random) {
    final pool = allDistinct;
    return pool[random.nextInt(pool.length)];
  }

  /// The label split around its card or mod value, so the UI can colour the
  /// value. Null when the label names neither a card nor a mod.
  ({String prefix, String value, bool isMod})? get labelParts {
    switch (kind) {
      case TrialKind.modifierPoint:
        return (prefix: 'Point with ', value: modifierLabel(modifier ?? ''), isMod: true);
      case TrialKind.finalCard:
        return (prefix: 'Finish with ', value: cardLabel(card ?? '', aceValue), isMod: false);
      case TrialKind.hexed:
        return (prefix: 'Hexed ', value: hexedCardLabel(card ?? ''), isMod: false);
      case TrialKind.charmed:
        return (prefix: 'Charmed ', value: hexedCardLabel(card ?? ''), isMod: false);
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
      case TrialKind.modsOnly:
        return 'Mods only';
      case TrialKind.plusMinusOnly:
        return '+/− only';
      case TrialKind.modifierPoint:
        return 'Point with ${modifierLabel(modifier ?? '')}';
      case TrialKind.finalCard:
        return 'Finish with ${cardLabel(card ?? '', aceValue)}';
      case TrialKind.countdown:
        return '30-second countdown';
      case TrialKind.countdown20:
        return '20-second countdown';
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
    case TrialKind.countdown:
      return 30;
    case TrialKind.countdown20:
      return 20;
    default:
      return 6;
  }
}

/// Shared match budget that pauses on the opponent's turn instead of resetting.
bool usesSharedTrialClock(TrialKind? kind) =>
    kind == TrialKind.countdown || kind == TrialKind.countdown20;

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
    case TrialKind.twoStocks:
      return 2;
    case TrialKind.oneStock:
      return 1;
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
    default:
      return null;
  }
}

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
    case TrialKind.modsOnly:
      return modifier != null;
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

/// The match-winning play must use the required card, alone or inside +/−.
bool winningPlayUsesCard(TrialSpec spec, List<String> cards, List<int> aceValues) {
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

/// Every distinct trial, including Finish with 1 and Finish with 14 as two.
Set<String> get kTrialCompletionIds => {
      for (final kind in TrialKind.values)
        if (kind != TrialKind.modifierPoint &&
            kind != TrialKind.finalCard &&
            kind != TrialKind.hexed &&
            kind != TrialKind.charmed)
          kind.name,
      for (final modifier in TrialSpec.modifiers) 'point:$modifier',
      for (final rank in TrialSpec.uniqueCardRanks)
        if (rank != 'a') 'finish:$rank',
      'finish:a:1',
      'finish:a:14',
      for (final rank in TrialSpec.uniqueCardRanks) 'hexed:$rank',
      for (final rank in TrialSpec.uniqueCardRanks) 'charmed:$rank',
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
      if (modifier == null || !TrialSpec.modifiers.contains(modifier)) return null;
      return 'mod:$modifier';
    default:
      return null;
  }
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
bool trialObjectiveMet(TrialSpec spec, {required bool scoredWithMod, required bool finalPlayOk}) {
  switch (spec.kind) {
    case TrialKind.modifierPoint:
      return scoredWithMod;
    case TrialKind.finalCard:
      return finalPlayOk;
    default:
      return true;
  }
}

/// Prize cards each side starts with in a Lucky Mode multiplayer game.
const int kLuckyStocks = 4;

/// Lucky Mode's pair for one game: a charmed and a hexed card rank. Picked
/// independently from all 14 cards, so both can land on the same one.
({String charmed, String hexed}) rollLuckyCards(Random rng) {
  const ranks = TrialSpec.uniqueCardRanks;
  return (
    charmed: ranks[rng.nextInt(ranks.length)],
    hexed: ranks[rng.nextInt(ranks.length)],
  );
}
