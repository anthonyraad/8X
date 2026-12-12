import 'package:flutter/material.dart';

import 'tactile/tactile_cards.dart';
import 'trials.dart';
import 'visual_theme.dart';

class CardWidget extends StatelessWidget {
  final String value; // e.g., '2', '10', 'j', 'q', 'k', 'a'
  final bool isJoker; // true if this is a joker card
  final bool isCardBack; // true if this is the card back
  final bool isPrize; // true if this is a prize card
  final String? cardBackAsset; // optional per-instance card back asset
  final bool wearEquip; // this device's equipped inversion
  final String? equippedId; // another player's equipped card, applied as-is
  /// Paint the Chaotic trial face even when [value] has cycled away from the rank.
  final bool forceChaotic;

  /// 3X Arcade per-card tags (up to two).
  final Set<ArcadeGimmick> arcadeGimmicks;

  // Default asset used for card backs; can be changed at runtime.
  static String defaultCardBackAsset = 'assets/images/cardback.png';

  const CardWidget({
    super.key,
    this.value = '',
    this.isJoker = false,
    this.isCardBack = false,
    this.isPrize = false,
    this.cardBackAsset,
    this.wearEquip = false,
    this.equippedId,
    this.forceChaotic = false,
    this.arcadeGimmicks = const {},
  });

  @override
  Widget build(BuildContext context) {
    final backAsset = cardBackAsset ?? CardWidget.defaultCardBackAsset;
    // XL / half ranks have no classic PNG. Trial backs (emerald…) only exist
    // as tactile gems — never Image.asset those paths (debug red X).
    final tactileBack =
        isCardBack && (GameVisuals.isTactile || !cardbackHasClassicPng(backAsset));
    final tactileFace = !isCardBack &&
        !isPrize &&
        (GameVisuals.isTactile || isXlCardRank(value) || isHalfValueRank(value));
    if (tactileBack || tactileFace) {
      return SizedBox(
        width: 100,
        height: 150,
        child: isCardBack
            ? TactileCardBack(asset: backAsset)
            : TactileCardFace(
                value: value,
                isJoker: isJoker,
                wearEquip: wearEquip,
                equippedId: equippedId,
                forceChaotic: forceChaotic,
                arcadeGimmicks: arcadeGimmicks,
              ),
      );
    }

    String assetName;

    if (isCardBack) {
      assetName = backAsset;
    } else if (isPrize) {
      assetName = 'assets/images/prize.png';
    } else if (isJoker) {
      assetName = 'assets/images/jkr.png';
    } else {
      assetName = 'assets/images/${value.toLowerCase()}.png';
    }

    return Image.asset(
      assetName,
      width: 100,
      height: 150,
      fit: BoxFit.contain,
    );
  }
}

