// ignore_for_file: deprecated_member_use
// (withOpacity is kept so classic colours stay bit-identical to 1.0.2.)

// Visual theme tokens for 8X.
//
// Every colour, shadow and asset path that the game screens use for their
// look lives here, so the look can change without touching game logic.
//
// HOW TO REVERT: change [kVisualTheme] below to VisualTheme.classic. That one
// line brings back the exact 1.0.2 look (classic values are untouched).

import 'dart:math';

import 'package:flutter/material.dart';

import 'tactile/tactile_palette.dart';

/// The visual themes 8X can render.
enum VisualTheme {
  /// The original 1.0.2 look: pixel-art PNG cards over the photo playmats.
  classic,

  /// "Tactile Toy": chunky cel-shaded cards and slabs, Balatro for all text,
  /// playmats restyled with outlined clouds and a readability scrim.
  tactile,
}

/// THE switch: which look the app renders. Set to VisualTheme.classic to revert.
const VisualTheme kVisualTheme = VisualTheme.tactile;

/// Theme tokens. Read them from widgets instead of hard-coding values.
class GameVisuals {
  GameVisuals._();

  /// Active theme. Defaults to [kVisualTheme]; tests may override it.
  static VisualTheme current = kVisualTheme;

  /// Test-only: start on this playmat instead of the first one (null in the app).
  static int? debugInitialPlaymatIndex;

  /// True when the Tactile Toy look is active.
  static bool get isTactile => current == VisualTheme.tactile;

  /// Gently moving clouds and stars on the Tactile playmats.
  /// Tests switch this off so frames settle.
  static bool ambientMotion = true;

  // ---- Type -----------------------------------------------------------
  /// The one font family used for game text.
  static const String fontFamily = 'Balatro';

  /// App-wide default font family (null keeps the Material default).
  /// Tactile uses Balatro for every piece of text, dialogs and tooltips included.
  static String? get appFontFamily => isTactile ? fontFamily : null;

  // ---- Table / playmats ----------------------------------------------
  /// The six playmats, rotated one per game with a cross-fade.
  static const List<String> playmats = [
    'assets/images/playmat1.webp',
    'assets/images/playmat2.webp',
    'assets/images/playmat3.webp',
    'assets/images/playmat4.webp',
    'assets/images/playmat5.webp',
    'assets/images/playmat6.webp',
  ];

  /// Unlockable playmat recolors. The first six are the easier gimmick-set
  /// unlocks; the next six are the harder progression unlocks (same art order
  /// as [playmats]).
  static const List<String> playmatRecolors = [
    'assets/images/playmat-recolor-a1.webp',
    'assets/images/playmat-recolor-a2.webp',
    'assets/images/playmat-recolor-a3.webp',
    'assets/images/playmat-recolor-a4.webp',
    'assets/images/playmat-recolor-a5.webp',
    'assets/images/playmat-recolor-a6.webp',
    'assets/images/playmat-recolor1.webp',
    'assets/images/playmat-recolor2.webp',
    'assets/images/playmat-recolor3.webp',
    'assets/images/playmat-recolor4.webp',
    'assets/images/playmat-recolor5.webp',
    'assets/images/playmat-recolor6.webp',
  ];

  /// How far the pixel-art playmat is zoomed (centre crop).
  static const double playmatScale = 4.25;

  /// Colour behind the playmat while it cross-fades.
  static Color get tableBackdrop => isTactile ? TactilePalette.ink : Colors.black;

  // ---- Cards -----------------------------------------------------------
  /// Drop shadow under every card, modifier and operator tile.
  /// Tactile cards paint their own hard shadow, so the soft one is dropped.
  static List<BoxShadow> get cardShadow => isTactile
      ? const <BoxShadow>[]
      : [
          BoxShadow(
            color: Colors.black.withOpacity(0.4),
            blurRadius: 8,
            offset: const Offset(2, 4),
            spreadRadius: 1,
          ),
        ];

  /// Border of a selected card in the hand.
  static Color get selectedCardBorder =>
      isTactile ? TactilePalette.sun : const Color.fromARGB(200, 100, 180, 255);

  /// Glow under a selected card in the hand.
  static Color get selectedCardGlow => isTactile
      ? TactilePalette.sun.withOpacity(0.55)
      : const Color.fromARGB(60, 100, 180, 255);

  /// Border around the small copies in the selection row.
  static Color get selectionRowBorder =>
      isTactile ? TactilePalette.sun : const Color.fromARGB(227, 103, 164, 255);

  // ---- Modifiers -------------------------------------------------------
  static Color get modifierBorder =>
      isTactile ? Colors.transparent : const Color.fromARGB(255, 134, 158, 255);
  static Color get modifierSelectedBorder =>
      isTactile ? TactilePalette.sun : const Color.fromARGB(247, 0, 255, 229);
  static Color get modifierDisabledBorder =>
      isTactile ? Colors.transparent : const Color.fromARGB(100, 134, 158, 255);

  // ---- Home ------------------------------------------------------------
  /// Scrim over the board behind the home screen.
  static Color get homeScrim =>
      isTactile ? TactilePalette.ink.withOpacity(0.6) : Colors.black.withOpacity(0.7);

  /// Scissors icon and accent on the home screen.
  static Color get homeAccent =>
      isTactile ? TactilePalette.cream : const Color.fromARGB(255, 77, 104, 255);

  /// Home Play button fill.
  static Color get homePlayButton =>
      isTactile ? TactilePalette.playSeafoam : const Color.fromARGB(255, 95, 77, 255);

  // ---- Buttons ---------------------------------------------------------
  /// Primary button fill (Next Game).
  static Color get primaryButton =>
      isTactile ? TactilePalette.sun : const Color.fromARGB(255, 77, 104, 255);

  // ---- Activity log ----------------------------------------------------
  static Color get logBoxFill => isTactile
      ? TactilePalette.cream.withOpacity(0.94)
      : const Color.fromARGB(180, 48, 43, 51).withOpacity(0.15);
  static Color get logBoxBorder =>
      isTactile ? TactilePalette.ink : Colors.white.withOpacity(0.1);

  /// Text colour for the activity log, given the colour the game picked.
  /// Tactile keeps the meaning (good, bad, warning) but darkens it for cream.
  static Color logText(Color gameColor) {
    if (!isTactile) return gameColor;
    if (gameColor == Colors.greenAccent) return TactilePalette.mintInk;
    if (gameColor == Colors.redAccent) return TactilePalette.coralInk;
    if (gameColor == Colors.orange || gameColor == Colors.orangeAccent) {
      return TactilePalette.orangeInk;
    }
    return TactilePalette.ink;
  }

  // ---- HUD -------------------------------------------------------------
  static Color get hudChipFill =>
      isTactile ? TactilePalette.cream : Colors.black.withOpacity(0.45);
  static Color get hudChipBorder => isTactile
      ? TactilePalette.ink
      : const Color.fromARGB(153, 64, 182, 255).withOpacity(0.5);
  static double get hudChipBorderWidth => isTactile ? 2.5 : 1;
  static Color get hudAccent =>
      isTactile ? TactilePalette.ink : const Color.fromARGB(255, 64, 182, 255);
  static Color get hudText =>
      isTactile ? TactilePalette.ink : const Color.fromARGB(201, 64, 182, 255);
  static Color get hudTextDim =>
      isTactile ? TactilePalette.ink : const Color.fromARGB(192, 64, 182, 255);
  static Color get hudDropdownFill => isTactile ? TactilePalette.cream : Colors.black87;
  static Color get streakColor =>
      isTactile ? TactilePalette.sun : const Color.fromARGB(255, 58, 255, 196);
  static Color get streakIconColor =>
      isTactile ? TactilePalette.sun : const Color.fromARGB(255, 0, 255, 183);
  static Color get highScoreColor =>
      isTactile ? TactilePalette.sun : const Color.fromARGB(255, 0, 195, 255);
  static Color get settingsIconColor =>
      isTactile ? TactilePalette.cream : const Color.fromARGB(255, 0, 195, 255);

  /// Shadow behind HUD text and icons: soft in classic, a hard ink outline in Tactile.
  static List<Shadow> get hudTextShadows => isTactile
      ? TactilePalette.outline(2)
      : [
          Shadow(
            color: Colors.black.withOpacity(0.6),
            blurRadius: 4,
            offset: const Offset(1, 1),
          ),
        ];

  // ---- Results ---------------------------------------------------------
  static Color get victoryAccent => isTactile ? TactilePalette.playSeafoam : Colors.greenAccent;
  static Color get defeatAccent => isTactile ? TactilePalette.coral : Colors.redAccent;
  static double get resultsBackdropOpacity => isTactile ? 0.62 : 0.5;

  // ---- Tutorial --------------------------------------------------------
  static Color get tutorialBubbleFill =>
      isTactile ? TactilePalette.cream : const Color(0xFF141414);
  static Color get tutorialBubbleBorder =>
      isTactile ? TactilePalette.ink : const Color.fromARGB(255, 92, 96, 255);
  static Color get tutorialText => isTactile ? TactilePalette.ink : Colors.white;
}

/// Which of the six compositions [asset] belongs to (base or a recolor of it).
int playmatCompositionIndex(String asset) {
  final base = GameVisuals.playmats.indexOf(asset);
  if (base >= 0) return base;
  final recolor = GameVisuals.playmatRecolors.indexOf(asset);
  if (recolor >= 0) {
    return recolor % GameVisuals.playmats.length;
  }
  return -1;
}

/// Base plus every enabled recolor of composition [compositionIndex].
List<String> playmatVariantsForComposition(
  int compositionIndex,
  Set<String> enabledRecolors,
) {
  final n = GameVisuals.playmats.length;
  if (compositionIndex < 0 || compositionIndex >= n) {
    return List<String>.of(GameVisuals.playmats);
  }
  return [
    GameVisuals.playmats[compositionIndex],
    for (var set = 0; set * n < GameVisuals.playmatRecolors.length; set++)
      if (enabledRecolors.contains(GameVisuals.playmatRecolors[set * n + compositionIndex]))
        GameVisuals.playmatRecolors[set * n + compositionIndex],
  ];
}

/// Next table. Compositions always advance 1→2→…→6→1. When recolors are on,
/// the next slot randomly picks the base or an enabled recolor of that same
/// composition — selected mats join the mix without a separate full rotation.
({List<String> backgrounds, int index}) advancePlaymat({
  required List<String> backgrounds,
  required int currentIndex,
  required Set<String> enabledRecolors,
  required Random random,
}) {
  final current = (currentIndex >= 0 && currentIndex < backgrounds.length)
      ? backgrounds[currentIndex]
      : null;
  final n = GameVisuals.playmats.length;
  final currentComp = current == null ? -1 : playmatCompositionIndex(current);
  final nextComp = (currentComp + 1 + n) % n;

  if (enabledRecolors.isEmpty) {
    final list = List<String>.of(GameVisuals.playmats);
    return (backgrounds: list, index: nextComp);
  }

  final variants = playmatVariantsForComposition(nextComp, enabledRecolors);
  final pick = variants[random.nextInt(variants.length)];
  final pool = [
    ...GameVisuals.playmats,
    for (final asset in GameVisuals.playmatRecolors)
      if (enabledRecolors.contains(asset)) asset,
  ];
  return (backgrounds: pool, index: pool.indexOf(pick));
}

/// Show [asset] on this device. A recolor is shown even when it is still
/// locked here, which is how an opponent's equipped mat appears in a match.
({List<String> backgrounds, int index}) playmatShowing(String asset) {
  if (GameVisuals.playmats.contains(asset)) {
    final list = List<String>.of(GameVisuals.playmats);
    return (backgrounds: list, index: list.indexOf(asset));
  }
  if (GameVisuals.playmatRecolors.contains(asset)) {
    final list = [...GameVisuals.playmats, asset];
    return (backgrounds: list, index: list.length - 1);
  }
  final list = List<String>.of(GameVisuals.playmats);
  return (backgrounds: list, index: 0);
}
