import 'package:flutter/material.dart';

import '../visual_theme.dart';
import '../trials.dart';
import 'glyph_text.dart';
import 'tactile_palette.dart';

/// Card art ratio shared with the classic PNGs (300 x 450).
const double kTactileCardAspect = 300 / 450;

/// Solid face fill for a 3X Arcade gimmick (Binary has no tint of its own).
Color arcadeGimmickFill(ArcadeGimmick gimmick) {
  switch (gimmick) {
    case ArcadeGimmick.charmed:
      return TactilePalette.charmedSeafoam;
    case ArcadeGimmick.hexed:
      return TactilePalette.hexedBlack;
    case ArcadeGimmick.rushed:
      return TactilePalette.rushedRed;
    case ArcadeGimmick.winged:
      return TactilePalette.wingedBlue;
    case ArcadeGimmick.chaotic:
      return TactilePalette.chaoticDarkGrey;
    case ArcadeGimmick.binary:
      return TactilePalette.cream;
  }
}

/// Unlocks playmat tiles: same width as a card, 20% shorter (10% cropped top
/// and bottom) so the 3×4 grid fits without scrolling.
const double kTactilePlaymatPreviewAspect = kTactileCardAspect / 0.8;

/// Numeric value of a card asset name ('2'..'14', 'j', 'q', 'k', 'a').
int? tactileCardNumber(String value) {
  switch (value.toLowerCase()) {
    case 'j':
      return 11;
    case 'q':
      return 12;
    case 'k':
      return 13;
    case 'a':
      return 14;
  }
  return int.tryParse(value);
}

/// Big numeral, corner index and optional caption for a card value.
///
/// Display only. The joker always reads "0.5" (its game value stays 0.5).
/// An unresolved ace (`'a'`) reads "1(4)"; once the player has chosen 1 or 14
/// (hand swipe or a card on the field) the face shows that chosen number.
({String big, String index, String? caption, Color color}) tactileCardLabel(
    String value, bool isJoker) {
  if (isJoker || value.toLowerCase() == 'jkr') {
    return (big: '0.5', index: 'J', caption: null, color: TactilePalette.coral);
  }
  final v = value.toLowerCase();
  if (v == 'a') {
    return (big: '1(4)', index: '1(4)', caption: null, color: TactilePalette.numeral(14));
  }
  final half = double.tryParse(v);
  if (half != null && half != half.roundToDouble()) {
    final text = half.toString();
    return (big: text, index: text, caption: null, color: TactilePalette.xlGrey);
  }
  final n = tactileCardNumber(v);
  if (n == null) {
    return (big: value.toUpperCase(), index: value.toUpperCase(), caption: null, color: TactilePalette.ink);
  }
  return (big: '$n', index: '$n', caption: null, color: TactilePalette.numeral(n));
}

/// A face-up Tactile card: cream slab, plum outline, hard shadow, cel bands
/// and a Balatro numeral in the value's colour.
class TactileCardFace extends StatelessWidget {
  const TactileCardFace({
    super.key,
    required this.value,
    this.isJoker = false,
    this.inverted = false,
    this.wearEquip = false,
    this.equippedId,
    this.forceChaotic = false,
    this.arcadeGimmicks = const {},
  });

  final String value;
  final bool isJoker;

  /// The numeral's colour fills the card, and the cream card fills the numeral.
  final bool inverted;

  /// Wear this device's equipped inversion.
  final bool wearEquip;

  /// Invert this face for a specific player's equipped card, even when this
  /// device has not unlocked it.
  final String? equippedId;

  /// Chaotic trial hand copies keep the cloudy mark while their face cycles.
  final bool forceChaotic;

  /// 3X Arcade per-card tags (up to two). Binary is face-only via [value].
  final Set<ArcadeGimmick> arcadeGimmicks;

  @override
  Widget build(BuildContext context) {
    final label = tactileCardLabel(value, isJoker);
    final arcadePaint = arcadeGimmicks
        .where((g) => g != ArcadeGimmick.binary)
        .toList(growable: false);
    // A hexed card (Hexed trial) wins over any equipped card variant.
    final hexedMatch = !inverted &&
        (arcadePaint.contains(ArcadeGimmick.hexed) ||
            HexedCard.matches(value, isJoker: isJoker));
    final charmedMatch = !inverted &&
        (arcadePaint.contains(ArcadeGimmick.charmed) ||
            CharmedCard.matches(value, isJoker: isJoker));
    final rushedMatch = !inverted &&
        (arcadePaint.contains(ArcadeGimmick.rushed) ||
            RushedCard.matches(value, isJoker: isJoker));
    final wingedMatch = !inverted &&
        (arcadePaint.contains(ArcadeGimmick.winged) ||
            WingedCard.matches(value, isJoker: isJoker));
    final chaoticMatch = !inverted &&
        (forceChaotic ||
            arcadePaint.contains(ArcadeGimmick.chaotic) ||
            ChaoticCard.matches(value, isJoker: isJoker));
    // Two arcade paints (or Lucky hexed+charmed): diagonal split.
    final arcadeSplit = arcadePaint.length >= 2;
    // Lucky Mode can curse and bless the same card: half black, half seafoam.
    final both = !arcadeSplit && hexedMatch && charmedMatch;
    final hexed = hexedMatch && !both && !arcadeSplit;
    final charmed = (!hexedMatch && charmedMatch || both) && !arcadeSplit;
    // Priority after hexed/charmed: rushed → winged → chaotic.
    final rushed = rushedMatch && !hexed && !charmed && !both && !arcadeSplit;
    final winged = wingedMatch && !hexed && !charmed && !both && !rushed && !arcadeSplit;
    final chaotic =
        chaoticMatch && !hexed && !charmed && !both && !rushed && !winged && !arcadeSplit;
    // XL cards are grey with cream type; they never take an equipped inversion.
    final xl =
        !arcadeSplit && !hexed && !charmed && !rushed && !winged && !chaotic && isXlCardRank(value);
    // Downscaled .5 ranks: cream face, XL grey numeral.
    final halfRank = !arcadeSplit &&
        !hexed &&
        !charmed &&
        !rushed &&
        !winged &&
        !chaotic &&
        !xl &&
        isHalfValueRank(value);
    final showInverted = !arcadeSplit &&
        !hexed &&
        !charmed &&
        !rushed &&
        !winged &&
        !chaotic &&
        !xl &&
        !halfRank &&
        (inverted ||
            (wearEquip && InversionEquip.matchesCard(value, isJoker: isJoker)) ||
            InversionEquip.cardMatches(equippedId, value, isJoker: isJoker));
    final specialFace = arcadeSplit || hexed || charmed || rushed || winged || chaotic || xl;
    final numberColor = showInverted || specialFace
        ? TactilePalette.cream
        : halfRank
            ? TactilePalette.xlGrey
            : label.color;
    final arcadePrimary =
        arcadeSplit ? arcadeGimmickFill(arcadePaint[0]) : null;
    final arcadeSecondary =
        arcadeSplit ? arcadeGimmickFill(arcadePaint[1]) : null;
    final fill = arcadePrimary ??
        (hexed
            ? TactilePalette.hexedBlack
            : charmed
                ? TactilePalette.charmedSeafoam
                : rushed
                    ? TactilePalette.rushedRed
                    : winged
                        ? TactilePalette.wingedBlue
                        : chaotic
                            ? TactilePalette.chaoticDarkGrey
                            : xl
                                ? TactilePalette.xlGrey
                                : (showInverted ? label.color : TactilePalette.cream));
    return Center(
      child: AspectRatio(
        aspectRatio: kTactileCardAspect,
        child: LayoutBuilder(builder: (context, c) {
          final w = c.maxWidth;
          final s = w / 88;
          final depth = (5 * s).clamp(2.0, 8.0);
          final bodyH = c.maxHeight - depth;
          final bigSize = (label.big.length >= 2 ? 40 : 54) * s;
          final shadows = <Shadow>[
            Shadow(color: TactilePalette.ink, offset: Offset(0, 3.5 * s)),
            Shadow(color: TactilePalette.ink, offset: Offset(2.5 * s, 3.5 * s)),
            Shadow(color: TactilePalette.ink, offset: Offset(-1 * s, 3.5 * s)),
          ];
          return CustomPaint(
            painter: _CardFacePainter(
              scale: s,
              depth: depth,
              fill: fill,
              hexed: hexed || arcadePaint.contains(ArcadeGimmick.hexed),
              charmed: charmed || arcadePaint.contains(ArcadeGimmick.charmed),
              rushed: rushed || arcadePaint.contains(ArcadeGimmick.rushed),
              winged: winged || arcadePaint.contains(ArcadeGimmick.winged),
              chaotic: chaotic || arcadePaint.contains(ArcadeGimmick.chaotic),
              xl: xl,
              split: both || arcadeSplit,
              splitFill: arcadeSecondary ??
                  (both ? TactilePalette.hexedBlack : null),
            ),
            child: SizedBox(
              width: w,
              height: c.maxHeight,
              child: Stack(children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: bodyH,
                  child: Center(
                    child: Padding(
                      padding: EdgeInsets.only(top: 4 * s),
                      child: _CondensedNumeral(
                        label.big,
                        color: numberColor,
                        fontSize: bigSize,
                        cardWidth: w,
                        shadows: shadows,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 8 * s,
                  top: 6 * s,
                  child: _Index(label.index, numberColor, s),
                ),
                Positioned(
                  right: 8 * s,
                  bottom: depth + 6 * s,
                  child: RotatedBox(quarterTurns: 2, child: _Index(label.index, numberColor, s)),
                ),
                if (label.caption != null)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: depth + 10 * s,
                    child: Text(
                      label.caption!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: GameVisuals.fontFamily,
                        fontSize: 10 * s,
                        height: 1,
                        color: TactilePalette.ink.withValues(alpha: 0.55),
                      ),
                    ),
                  ),
              ]),
            ),
          );
        }),
      ),
    );
  }
}

/// Big card numeral, squeezed horizontally so longer labels ("0.5", "1(4)")
/// share the width and height of a 2-digit face like "10".
class _CondensedNumeral extends StatelessWidget {
  const _CondensedNumeral(
    this.text, {
    required this.color,
    required this.fontSize,
    required this.cardWidth,
    required this.shadows,
  });

  final String text;
  final Color color;
  final double fontSize;
  final double cardWidth;
  final List<Shadow> shadows;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontFamily: GameVisuals.fontFamily,
      fontSize: fontSize,
      height: 1,
      color: color,
      shadows: shadows,
    );
    final ref = TextPainter(
      text: TextSpan(text: '10', style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final self = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final child = Text(text, maxLines: 1, style: style);
    // Fit inside the card face, leaving room for the corner indices, without
    // ever shrinking a 2-digit numeral. "1(4)" is allowed to run a little
    // wider than "10" so the parentheses stay readable.
    final maxWidth = ref.width > cardWidth * 0.78 ? ref.width : cardWidth * 0.78;
    if (self.width <= maxWidth + 0.5) return child;
    return SizedBox(
      width: maxWidth,
      height: self.height,
      child: FittedBox(fit: BoxFit.fill, child: child),
    );
  }
}

class _Index extends StatelessWidget {
  const _Index(this.text, this.color, this.s);
  final String text;
  final Color color;
  final double s;

  @override
  Widget build(BuildContext context) => Text(
        text,
        style: TextStyle(
          fontFamily: GameVisuals.fontFamily,
          fontSize: (text.length > 2 ? 8.5 : 13) * s,
          height: 1,
          color: color,
        ),
      );
}

class _CardFacePainter extends CustomPainter {
  _CardFacePainter({
    required this.scale,
    required this.depth,
    required this.fill,
    this.hexed = false,
    this.charmed = false,
    this.rushed = false,
    this.winged = false,
    this.chaotic = false,
    this.xl = false,
    this.split = false,
    this.splitFill,
  });
  final double scale;
  final double depth;
  final Color fill;
  final bool hexed;
  final bool charmed;
  final bool rushed;
  final bool winged;
  final bool chaotic;
  final bool xl;
  final bool split;
  final Color? splitFill;

  @override
  void paint(Canvas canvas, Size size) {
    final s = scale;
    final radius = 12 * s;
    final bodyH = size.height - depth;
    final body = RRect.fromLTRBR(0, 0, size.width, bodyH, Radius.circular(radius));
    final special = hexed || charmed || rushed || winged || chaotic || xl || split;
    TactilePalette.paintSlab(
      canvas,
      size,
      fill: fill,
      radius: radius,
      outline: (3.2 * s).clamp(1.5, 4.0),
      depth: depth,
      // A black hexed face gets only a faint sheen so it stays black.
      highlight: hexed
          ? const Color(0x1FFFFFFF)
          : charmed || rushed || winged || split
              ? const Color(0x59FFFFFF)
              : chaotic
                  ? const Color(0x33FFFFFF)
                  : xl
                      ? const Color(0x40FFFFFF)
                      : const Color(0xCCFFFFFF),
      shade: special ? const Color(0x00000000) : const Color(0x38B2803C),
      splitFill: split ? (splitFill ?? TactilePalette.hexedBlack) : null,
    );
    if (winged) _paintWingedGradient(canvas, body);
    if (chaotic) _paintChaoticClouds(canvas, body);
    // Inner keyline.
    final inner = RRect.fromLTRBR(6 * s, 6 * s, size.width - 6 * s, size.height - depth - 6 * s,
        Radius.circular(8 * s));
    canvas.drawRRect(
      inner,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6 * s
        ..color = hexed
            ? TactilePalette.cream.withValues(alpha: 0.18)
            : (charmed || rushed || winged || chaotic)
                ? TactilePalette.cream.withValues(alpha: 0.35)
                : xl
                    ? TactilePalette.cream.withValues(alpha: 0.28)
                    : TactilePalette.ink.withValues(alpha: 0.12),
    );
  }

  /// Top-left → bottom-right light blue → blue → lavender wash.
  void _paintWingedGradient(Canvas canvas, RRect body) {
    canvas.save();
    canvas.clipRRect(body);
    final rect = body.outerRect;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            TactilePalette.wingedLightBlue,
            TactilePalette.wingedBlue,
            TactilePalette.wingedLavender,
          ],
        ).createShader(rect),
    );
    canvas.restore();
  }

  /// Soft overlapping blobs: purple, dark grey, light grey, light blue.
  void _paintChaoticClouds(Canvas canvas, RRect body) {
    canvas.save();
    canvas.clipRRect(body);
    final w = body.width;
    final h = body.height;
    const blobs = <(double, double, double, Color)>[
      // cx, cy, radius scale, color
      (0.18, 0.22, 0.55, TactilePalette.chaoticPurple),
      (0.72, 0.18, 0.48, TactilePalette.chaoticLightBlue),
      (0.55, 0.42, 0.62, TactilePalette.chaoticDarkGrey),
      (0.28, 0.58, 0.50, TactilePalette.chaoticLightGrey),
      (0.78, 0.62, 0.58, TactilePalette.chaoticPurple),
      (0.12, 0.78, 0.45, TactilePalette.chaoticLightBlue),
      (0.48, 0.82, 0.52, TactilePalette.chaoticDarkGrey),
      (0.88, 0.38, 0.40, TactilePalette.chaoticLightGrey),
      (0.40, 0.28, 0.38, TactilePalette.chaoticLightBlue),
      (0.62, 0.72, 0.44, TactilePalette.chaoticPurple),
    ];
    for (final (cx, cy, rScale, color) in blobs) {
      final center = Offset(body.left + w * cx, body.top + h * cy);
      final radius = (w < h ? w : h) * rScale;
      final paint = Paint()
        ..shader = RadialGradient(
          colors: [
            color.withValues(alpha: 0.85),
            color.withValues(alpha: 0.35),
            color.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(Rect.fromCircle(center: center, radius: radius));
      canvas.drawCircle(center, radius, paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CardFacePainter old) =>
      old.scale != scale ||
      old.depth != depth ||
      old.fill != fill ||
      old.hexed != hexed ||
      old.charmed != charmed ||
      old.rushed != rushed ||
      old.winged != winged ||
      old.chaotic != chaotic ||
      old.xl != xl ||
      old.split != split ||
      old.splitFill != splitFill;
}

/// A locked slot in the Unlocks gallery: the plain cream slab and a lock.
class TactileLockedFace extends StatelessWidget {
  const TactileLockedFace({super.key, this.aspect = kTactileCardAspect});

  final double aspect;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: aspect,
      child: LayoutBuilder(builder: (context, c) {
        final s = c.maxWidth / 88;
        final depth = (5 * s).clamp(2.0, 8.0);
        return CustomPaint(
          painter: _CardFacePainter(scale: s, depth: depth, fill: TactilePalette.cream),
          child: Padding(
            padding: EdgeInsets.only(bottom: depth),
            child: Center(
              child: Icon(Icons.lock_rounded, color: TactilePalette.ink, size: 22 * s),
            ),
          ),
        );
      }),
    );
  }
}

/// Card back variants. Each one is the same slab, brackets and pixel gem.
/// Sapphire, Emerald, Ruby and Ametrine reuse that gem with their own gradient.
enum TactileBack { diamond, onyx, amber, amethyst, opal, sapphire, emerald, ruby, ametrine }

class CardbackOption {
  const CardbackOption({
    required this.name,
    required this.asset,
    required this.back,
    this.sharpStreak,
    this.trialStreak,
  });

  final String name;
  final String asset;
  final TactileBack back;

  /// Sharp high-score streak that unlocks this back. Null when it is not a Sharp back.
  final int? sharpStreak;

  /// Trials win streak that unlocks this back. Null when it is not a Trials back.
  final int? trialStreak;
}

const List<CardbackOption> kCardbackOptions = [
  CardbackOption(name: 'Diamond', asset: 'assets/images/cardback.png', back: TactileBack.diamond),
  CardbackOption(name: 'Onyx', asset: 'assets/images/cardback2.png', back: TactileBack.onyx, sharpStreak: 3),
  CardbackOption(name: 'Amber', asset: 'assets/images/cardback3.png', back: TactileBack.amber, sharpStreak: 5),
  CardbackOption(name: 'Amethyst', asset: 'assets/images/cardback4.png', back: TactileBack.amethyst, sharpStreak: 7),
  CardbackOption(name: 'Opal', asset: 'assets/images/cardback5.png', back: TactileBack.opal, sharpStreak: 10),
  CardbackOption(name: 'Emerald', asset: 'assets/images/cardback-emerald.png', back: TactileBack.emerald, trialStreak: 3),
  CardbackOption(name: 'Sapphire', asset: 'assets/images/cardback-sapphire.png', back: TactileBack.sapphire, trialStreak: 5),
  CardbackOption(name: 'Ruby', asset: 'assets/images/cardback-ruby.png', back: TactileBack.ruby, trialStreak: 7),
  CardbackOption(name: 'Ametrine', asset: 'assets/images/cardback-ametrine.png', back: TactileBack.ametrine, trialStreak: 10),
];

/// Asset of the cardback unlocked by reaching Trials round [round] (a streak of
/// that many wins), or null when no cardback is tied to that round.
String? trialRoundCardbackAsset(int round) {
  for (final option in kCardbackOptions) {
    if (option.trialStreak == round) return option.asset;
  }
  return null;
}

/// Trial streak backs (Emerald / Sapphire / Ruby / Ametrine) only ship as
/// tactile gems — there is no classic `cardback-*.png` raster. Loading those
/// paths with [Image.asset] shows Flutter's debug red X.
bool cardbackHasClassicPng(String? asset) =>
    cardbackForAsset(asset).trialStreak == null;

CardbackOption cardbackForName(String? name) {
  for (final option in kCardbackOptions) {
    if (option.name == name) return option;
  }
  return kCardbackOptions.first;
}

CardbackOption cardbackForAsset(String? asset) {
  final a = asset ?? '';
  for (final option in kCardbackOptions) {
    final file = option.asset.split('/').last;
    if (file == 'cardback.png') {
      if (a.endsWith('/cardback.png') || a == 'cardback.png') return option;
    } else if (a.endsWith(file)) {
      return option;
    }
  }
  return kCardbackOptions.first;
}

TactileBack tactileBackForAsset(String? asset) => cardbackForAsset(asset).back;

String tactileGemAsset(TactileBack b) => 'assets/images/tactile/gem_${b.name}.png';

/// A playmat recolor preview for the Unlocks grid. Tiles use
/// [kTactilePlaymatPreviewAspect] (20% shorter than a card); [BoxFit.cover]
/// center-crops the playmat so 10% is trimmed from the top and bottom.
class TactilePlaymatPreview extends StatelessWidget {
  const TactilePlaymatPreview({super.key, required this.asset});

  final String asset;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final s = constraints.maxWidth / 88;
      final radius = 12 * s;
      final outline = (3.2 * s).clamp(1.5, 4.0);
      return DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: TactilePalette.ink, width: outline),
          image: DecorationImage(
            image: AssetImage(asset),
            fit: BoxFit.cover,
            alignment: Alignment.center,
          ),
        ),
      );
    });
  }
}

/// A face-down Tactile card: near-white card, black corner brackets, the pixel
/// gem from the matching real card back, cel shade and a hard shadow.
class TactileCardBack extends StatelessWidget {
  const TactileCardBack({super.key, this.asset});

  /// The classic card back asset this back stands in for (keeps unlock logic).
  final String? asset;

  @override
  Widget build(BuildContext context) {
    final variant = tactileBackForAsset(asset);
    return Center(
      child: AspectRatio(
        aspectRatio: kTactileCardAspect,
        child: LayoutBuilder(builder: (context, c) {
          final w = c.maxWidth;
          final s = w / 88;
          final depth = (5 * s).clamp(2.0, 8.0);
          final bodyH = c.maxHeight - depth;
          final gemW = w * 0.56;
          return CustomPaint(
            painter: _CardBackPainter(variant: variant, scale: s, depth: depth),
            child: SizedBox(
              width: w,
              height: c.maxHeight,
              child: Stack(children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: bodyH,
                  child: Center(
                    child: SizedBox(
                      width: gemW,
                      height: gemW * 218 / 204,
                      child: Stack(children: [
                        Positioned.fill(
                          top: 3 * s,
                          bottom: -3 * s,
                          child: Image.asset(
                            tactileGemAsset(variant),
                            color: TactilePalette.ink.withValues(alpha: 0.28),
                            colorBlendMode: BlendMode.srcIn,
                            filterQuality: FilterQuality.none,
                            fit: BoxFit.contain,
                          ),
                        ),
                        Positioned.fill(
                          child: Image.asset(
                            tactileGemAsset(variant),
                            filterQuality: FilterQuality.none,
                            fit: BoxFit.contain,
                          ),
                        ),
                      ]),
                    ),
                  ),
                ),
              ]),
            ),
          );
        }),
      ),
    );
  }
}

class _CardBackPainter extends CustomPainter {
  _CardBackPainter({required this.variant, required this.scale, required this.depth});
  final TactileBack variant;
  final double scale;
  final double depth;

  static const _fill = {
    TactileBack.diamond: Color(0xFFEAFBFF),
    TactileBack.onyx: Color(0xFFE9E8F0),
    TactileBack.amber: Color(0xFFFFF1DC),
    TactileBack.amethyst: Color(0xFFF2E8FF),
    TactileBack.opal: Color(0xFFF6F0FF),
    TactileBack.sapphire: Color(0xFFFFF0F6),
    TactileBack.emerald: Color(0xFFEEFFF2),
    TactileBack.ruby: Color(0xFFFFF0F1),
    TactileBack.ametrine: Color(0xFFFFF6EC),
  };
  static const _band = {
    TactileBack.diamond: Color(0x3828AAC8),
    TactileBack.onyx: Color(0x383C3750),
    TactileBack.amber: Color(0x42F09628),
    TactileBack.amethyst: Color(0x3D8250E6),
    TactileBack.opal: Color(0x387878C8),
    TactileBack.sapphire: Color(0x38FF4FA8),
    TactileBack.emerald: Color(0x382EE86A),
    TactileBack.ruby: Color(0x38B0102A),
    TactileBack.ametrine: Color(0x38FF8A1F),
  };

  @override
  void paint(Canvas canvas, Size size) {
    final s = scale;
    final radius = 12 * s;
    final outline = (3.2 * s).clamp(1.5, 4.0);
    TactilePalette.paintSlab(
      canvas,
      size,
      fill: _fill[variant]!,
      radius: radius,
      outline: outline,
      depth: depth,
      highlight: const Color(0xE6FFFFFF),
      shade: _band[variant]!,
      // highlight 0-21%, tinted band from 79%
    );
    final body = RRect.fromLTRBR(0, 0, size.width, size.height - depth, Radius.circular(radius));
    if (variant == TactileBack.opal) {
      // Pearly iridescent wash, as on the real Opal back.
      canvas.save();
      canvas.clipRRect(body.deflate(outline));
      canvas.drawRect(
        body.outerRect,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0x55FFC0E0), Color(0x55BFE3FF), Color(0x55C6FFD5), Color(0x55FFE59F)],
            stops: [0, 0.36, 0.64, 1],
          ).createShader(body.outerRect),
      );
      canvas.restore();
    }
    if (variant == TactileBack.ametrine) {
      canvas.save();
      canvas.clipRRect(body.deflate(outline));
      canvas.drawRect(
        body.outerRect,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0x55FFE14A), Color(0x55FF8A1F), Color(0x557424B8)],
            stops: [0, 0.48, 1],
          ).createShader(body.outerRect),
      );
      canvas.restore();
    }
    // Black corner brackets, like the real card backs.
    final inset = 8 * s;
    final len = 13 * s;
    final t = (3.2 * s).clamp(1.5, 4.0);
    final p = Paint()..color = TactilePalette.bracket;
    final l = inset, r = size.width - inset, top = inset, b = size.height - depth - inset;
    for (final corner in [
      (l, top, 1.0, 1.0),
      (r, top, -1.0, 1.0),
      (l, b, 1.0, -1.0),
      (r, b, -1.0, -1.0),
    ]) {
      final (x, y, dx, dy) = corner;
      canvas.drawRect(Rect.fromPoints(Offset(x, y), Offset(x + dx * len, y + dy * t)), p);
      canvas.drawRect(Rect.fromPoints(Offset(x, y), Offset(x + dx * t, y + dy * len)), p);
    }
  }

  @override
  bool shouldRepaint(_CardBackPainter old) =>
      old.variant != variant || old.scale != scale || old.depth != depth;
}

/// Label, caption and colour for each modifier.
({String label, String caption, Color color}) tactileModifierStyle(String type) {
  switch (type) {
    case '2x':
      return (label: '2×', caption: 'DOUBLE', color: TactilePalette.orange);
    case 'rewind':
      return (label: 'R', caption: 'REWIND', color: TactilePalette.sky);
    case 'mulligan':
      return (label: 'M', caption: 'MULLIGAN', color: TactilePalette.coral);
    case 'draw1':
      return (label: 'D', caption: 'DRAW 1', color: TactilePalette.sun);
    case '-0.5':
      return (label: '−½', caption: 'MINUS ½', color: TactilePalette.lavender);
    case '+1.5':
      return (label: '+1.5', caption: 'PLUS 1.5', color: TactilePalette.mint);
    case 'copycat':
      return (label: 'C', caption: 'COPYCAT', color: TactilePalette.sky);
    case 'downscale':
      return (label: '↓', caption: 'DOWNSCALE', color: TactilePalette.lavender);
    case 'upscale':
      return (label: '↑', caption: 'UPSCALE', color: TactilePalette.mint);
    case '±0.5':
      return (label: '±0.5', caption: 'PLUS/MINUS', color: TactilePalette.orange);
    case '±1':
      return (label: '±1', caption: 'PLUS/MINUS', color: TactilePalette.orange);
    case '±2':
      return (label: '±2', caption: 'PLUS/MINUS', color: TactilePalette.orange);
    case '±4':
      return (label: '±4', caption: 'PLUS/MINUS', color: TactilePalette.orange);
    case 'shield':
      return (label: 'S', caption: 'SHIELD', color: TactilePalette.mint);
  }
  if (type.startsWith('-')) {
    return (label: '−${type.substring(1)}', caption: 'MINUS ${type.substring(1)}', color: TactilePalette.lavender);
  }
  if (type.startsWith('+')) {
    return (label: type, caption: 'PLUS ${type.substring(1)}', color: TactilePalette.mint);
  }
  return (label: type.toUpperCase(), caption: '', color: TactilePalette.sky);
}

bool tactileUsesSizeModIcon(String type) => type == 'upscale' || type == 'downscale';

/// Pixel circle+chevron (no asset load) for Upscale / Downscale tiles.
Widget tactileSizeModIcon({
  required String type,
  required Color color,
  required double size,
  double opacity = 1,
}) {
  return Opacity(
    opacity: opacity,
    child: CustomPaint(
      size: Size.square(size),
      painter: _SizeModIconPainter(
        color: color,
        pointUp: type != 'downscale',
      ),
    ),
  );
}

/// 32×32 ink mask sampled from the size-mod reference (up chevron in a ring).
const List<int> _kSizeModIconRows = <int>[
  0x00000000,
  0x003FFC00,
  0x003FFC00,
  0x01FFFF80,
  0x03F00FC0,
  0x03F00FC0,
  0x0F8001F0,
  0x1E000078,
  0x1E000078,
  0x1C000038,
  0x7C01803E,
  0x7C01803E,
  0x7007E00E,
  0x700FF00E,
  0x700FF00E,
  0x703E7C0E,
  0x70781E0E,
  0x70700E0E,
  0x70700E0E,
  0x7000000E,
  0x7C00003E,
  0x7C00003E,
  0x1C000038,
  0x1E000078,
  0x1E000078,
  0x0F8001F0,
  0x03F00FC0,
  0x03F00FC0,
  0x01FFFF80,
  0x003FFC00,
  0x003FFC00,
  0x00000000,
];

class _SizeModIconPainter extends CustomPainter {
  _SizeModIconPainter({required this.color, required this.pointUp});

  final Color color;
  final bool pointUp;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..isAntiAlias = false
      ..filterQuality = FilterQuality.none;
    final cell = size.shortestSide / 32;
    final ox = (size.width - cell * 32) / 2;
    final oy = (size.height - cell * 32) / 2;
    for (var y = 0; y < 32; y++) {
      final srcY = pointUp ? y : 31 - y;
      final row = _kSizeModIconRows[srcY];
      for (var x = 0; x < 32; x++) {
        if ((row & (1 << (31 - x))) == 0) continue;
        canvas.drawRect(
          Rect.fromLTWH(ox + x * cell, oy + y * cell, cell + 0.2, cell + 0.2),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SizeModIconPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.pointUp != pointUp;
}

/// Small coloured chip used for the opponent's modifiers. Same fill as the
/// player's [TactileModifierFace] for that operation.
class TactileModChip extends StatelessWidget {
  const TactileModChip({super.key, required this.type, this.used = false});

  final String type;
  final bool used;

  static const Color usedFill = Color(0xFFB9B3C6);

  String get label => tactileModifierStyle(type).label;

  Color get fill {
    if (InversionEquip.matchesMod(type)) return TactilePalette.ink;
    return used ? usedFill : tactileModifierStyle(type).color;
  }

  Color get ink => InversionEquip.matchesMod(type) ? tactileModifierStyle(type).color : TactilePalette.ink;

  @override
  Widget build(BuildContext context) {
    final long = label.length > 3;
    final chipInk = ink.withValues(alpha: used && !InversionEquip.matchesMod(type) ? 0.5 : 1);
    return Container(
      width: 30,
      height: 24,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: TactilePalette.ink, width: 2),
        boxShadow: const [BoxShadow(color: TactilePalette.ink, offset: Offset(0, 3))],
      ),
      child: Center(
        child: tactileUsesSizeModIcon(type)
            ? tactileSizeModIcon(type: type, color: chipInk, size: 16)
            : GlyphText(
                label,
                style: TextStyle(
                  fontFamily: GameVisuals.fontFamily,
                  color: chipInk,
                  fontSize: long ? 9 : 12,
                  height: 1,
                ),
              ),
      ),
    );
  }
}

/// A Tactile modifier tile: coloured slab with a big label and a caption.
class TactileModifierFace extends StatelessWidget {
  const TactileModifierFace({super.key, required this.type, this.used = false, this.inverted = false});

  final String type;
  final bool used;

  /// The label's ink fills the tile, and the tile colour fills the label.
  final bool inverted;

  @override
  Widget build(BuildContext context) {
    final st = tactileModifierStyle(type);
    final showInverted = inverted || InversionEquip.matchesMod(type);
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth.isFinite ? c.maxWidth : 50.0;
      final h = c.maxHeight.isFinite ? c.maxHeight : 70.0;
      final s = w / 60;
      final depth = (5 * s).clamp(2.0, 7.0);
      final labelSize = (st.label.length > 3 ? 17 : 24) * s;
      return CustomPaint(
        painter: _SlabPainter(
          fill: showInverted ? TactilePalette.ink : (used ? const Color(0xFFB9B3C6) : st.color),
          radius: 12 * s,
          outline: (3 * s).clamp(1.5, 3.5),
          depth: depth,
        ),
        child: SizedBox(
          width: w,
          height: h,
          child: Padding(
            padding: EdgeInsets.only(bottom: depth, left: 2 * s, right: 2 * s),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (tactileUsesSizeModIcon(type))
                  tactileSizeModIcon(
                    type: type,
                    color: showInverted ? st.color : TactilePalette.ink,
                    size: (30 * s).clamp(18.0, 36.0),
                  )
                else
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: GlyphText(
                      st.label,
                      style: TextStyle(
                        fontFamily: GameVisuals.fontFamily,
                        fontSize: labelSize,
                        height: 1,
                        color: showInverted ? st.color : TactilePalette.ink,
                      ),
                    ),
                  ),
                if (st.caption.isNotEmpty) SizedBox(height: 3 * s),
                if (st.caption.isNotEmpty)
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: GlyphText(
                      st.caption,
                      style: TextStyle(
                        fontFamily: GameVisuals.fontFamily,
                        fontSize: 8.5 * s,
                        height: 1,
                        color: (showInverted ? st.color : TactilePalette.ink).withValues(alpha: showInverted ? 1 : 0.75),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    });
  }
}

class _SlabPainter extends CustomPainter {
  _SlabPainter({
    required this.fill,
    required this.radius,
    required this.outline,
    required this.depth,
  });
  final Color fill;
  final double radius;
  final double outline;
  final double depth;

  @override
  void paint(Canvas canvas, Size size) {
    TactilePalette.paintSlab(canvas, size,
        fill: fill, radius: radius, outline: outline, depth: depth);
  }

  @override
  bool shouldRepaint(_SlabPainter old) =>
      old.fill != fill || old.radius != radius || old.depth != depth;
}

/// The +, - and = tiles in the selection row, drawn as pressable slabs with
/// pixel symbols (Balatro's own + and = shapes, scaled up).
class TactileSymbolTile extends StatelessWidget {
  const TactileSymbolTile({super.key, required this.symbol, required this.size, this.press = 0});

  /// '+', '-' or '='.
  final String symbol;
  final double size;

  /// 0 = resting on its shadow, 1 = pushed all the way down.
  final double press;

  static Color colorFor(String symbol) {
    switch (symbol) {
      case '+':
        return TactilePalette.sky;
      case '-':
        return TactilePalette.lavender;
      default:
        return TactilePalette.coral;
    }
  }

  @override
  Widget build(BuildContext context) {
    final depth = size * 0.1;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _SymbolPainter(symbol: symbol, depth: depth, press: press),
      ),
    );
  }
}

class _SymbolPainter extends CustomPainter {
  _SymbolPainter({required this.symbol, required this.depth, required this.press});
  final String symbol;
  final double depth;
  final double press;

  @override
  void paint(Canvas canvas, Size size) {
    TactilePalette.paintSlab(
      canvas,
      size,
      fill: TactileSymbolTile.colorFor(symbol),
      radius: size.width * 0.24,
      outline: (size.width * 0.06).clamp(1.5, 3.5),
      depth: depth,
      press: press,
    );
    // Pixel symbol on an 8x8 grid centred in the body, cream with ink edge.
    final bodyH = size.height - depth;
    final drop = depth * press;
    final g = size.width * 0.075; // one grid pixel
    final cx = size.width / 2;
    final cy = bodyH / 2 + drop;
    final rects = <Rect>[];
    switch (symbol) {
      case '+':
        rects.add(Rect.fromCenter(center: Offset(cx, cy), width: 6 * g, height: 2 * g));
        rects.add(Rect.fromCenter(center: Offset(cx, cy), width: 2 * g, height: 6 * g));
        break;
      case '-':
        rects.add(Rect.fromCenter(center: Offset(cx, cy), width: 6 * g, height: 2 * g));
        break;
      default:
        rects.add(Rect.fromCenter(center: Offset(cx, cy - 1.5 * g), width: 6 * g, height: 2 * g));
        rects.add(Rect.fromCenter(center: Offset(cx, cy + 1.5 * g), width: 6 * g, height: 2 * g));
    }
    final edge = Paint()..color = TactilePalette.ink;
    for (final r in rects) {
      canvas.drawRect(r.inflate(g * 0.55).shift(Offset(0, g * 0.5)), edge);
    }
    for (final r in rects) {
      canvas.drawRect(r.inflate(g * 0.55), edge);
    }
    final fill = Paint()..color = TactilePalette.cream;
    for (final r in rects) {
      canvas.drawRect(r, fill);
    }
  }

  @override
  bool shouldRepaint(_SymbolPainter old) =>
      old.symbol != symbol || old.depth != depth || old.press != press;
}
