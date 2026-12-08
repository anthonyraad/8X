import 'dart:math';

import 'package:flutter/material.dart';

/// Motion for the Tactile board, ported from the demo (script2.js):
/// the opening deal from a deck at the centre of the board, and cards landing
/// on a slightly uneven pile. Everything here is purely visual.

/// Demo timings, in milliseconds.
class TactileDealTiming {
  TactileDealTiming._();

  /// Each deck card scales in over 300 ms (back easing), staggered by 14 ms.
  static const int deckAppearMs = 300;
  static const int deckStaggerMs = 14;

  /// The first card leaves the deck at 380 ms; one more every 88 ms. The demo
  /// deals 10 cards (a 792 ms span); a full game has more, so the stagger
  /// tightens to keep the whole deal no longer than the demo's.
  static const int firstTakeoffMs = 380;
  static const int stepMs = 88;
  static const int spanMs = 9 * stepMs;

  /// Prize and opponent cards fly 440 ms (back easing); hand cards 560 ms (out
  /// easing) and flip face-up on the way.
  static const int backFlightMs = 440;
  static const int handFlightMs = 560;

  /// cubic-bezier(.34,1.56,.64,1) and cubic-bezier(.22,1,.36,1).
  static const Curve back = Cubic(.34, 1.56, .64, 1);
  static const Curve out = Cubic(.22, 1, .36, 1);

  static int stepFor(int count) => count <= 10 ? stepMs : max(1, spanMs ~/ (count - 1));

  static int takeoffMs(int order, int count) => firstTakeoffMs + order * stepFor(count);

  /// When the last of [count] cards has landed.
  static int totalMs(int count, {int lastFlightMs = handFlightMs}) =>
      takeoffMs(max(0, count - 1), count) + lastFlightMs;

  /// How many of [count] cards have left the deck [ms] into the deal.
  static int departed(int count, double ms) {
    if (ms < firstTakeoffMs) return 0;
    return min(count, ((ms - firstTakeoffMs) ~/ stepFor(count)) + 1);
  }
}

enum TactileDealKind { faceDown, hand }

/// Wraps one board card so it flies out from the deck at the centre of the
/// board to where the layout put it. The child is always in the tree (no
/// remount, no layout change); only a transform is applied. Once the deal is
/// over the transform is the identity.
class TactileDealIn extends StatefulWidget {
  const TactileDealIn({
    super.key,
    required this.order,
    required this.count,
    required this.kind,
    required this.cardWidth,
    required this.deckWidth,
    required this.deckKey,
    required this.startElapsedMs,
    required this.child,
    this.tiltDegrees = 0,
    this.back,
  });

  /// 0-based position in the deal (prizes first, hand last, as in the demo).
  final int order;

  /// Cards dealt in this game.
  final int count;
  final TactileDealKind kind;
  final double cardWidth;
  final double deckWidth;
  final GlobalKey deckKey;

  /// How far into the deal this widget is first built, so a remount partway
  /// through resumes where the others are (and one after the deal does nothing).
  final int startElapsedMs;
  final double tiltDegrees;

  /// Face-down art shown for the first half of a hand card's flight.
  final Widget? back;
  final Widget child;

  @override
  State<TactileDealIn> createState() => TactileDealInState();
}

class TactileDealInState extends State<TactileDealIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  final GlobalKey _anchor = GlobalKey();
  late final int _takeoff;
  late final int _flight;
  late final int _total;

  /// Test hook: 0 before take-off, 1 once landed.
  double get flightProgress {
    final ms = _c.value * _total;
    return ((ms - _takeoff) / _flight).clamp(0.0, 1.0);
  }

  @override
  void initState() {
    super.initState();
    _takeoff = TactileDealTiming.takeoffMs(widget.order, widget.count);
    _flight = widget.kind == TactileDealKind.hand
        ? TactileDealTiming.handFlightMs
        : TactileDealTiming.backFlightMs;
    _total = _takeoff + _flight;
    _c = AnimationController(vsync: this, duration: Duration(milliseconds: _total));
    final start = (widget.startElapsedMs / _total).clamp(0.0, 1.0);
    _c.value = start;
    if (start < 1) _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// Vector from this card's laid-out centre to the deck's centre.
  Offset _towardDeck() {
    final deck = widget.deckKey.currentContext?.findRenderObject();
    final me = _anchor.currentContext?.findRenderObject();
    if (deck is! RenderBox || me is! RenderBox) return Offset.zero;
    if (!deck.attached || !me.attached || !deck.hasSize || !me.hasSize) return Offset.zero;
    final d = deck.localToGlobal(deck.size.center(Offset.zero));
    final m = me.localToGlobal(me.size.center(Offset.zero));
    return d - m;
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      key: _anchor,
      padding: EdgeInsets.zero,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final ms = _c.value * _total;
          final flying = ms < _total;
          final waiting = ms < _takeoff;
          if (!flying) {
            // Landed: identity, same structure.
            return _compose(Offset.zero, 0, 1, 0, false);
          }
          final p = ((ms - _takeoff) / _flight).clamp(0.0, 1.0);
          final toDeck = _towardDeck();
          final s0 = widget.deckWidth / widget.cardWidth;
          final deckIdx = widget.count - 1 - widget.order;
          final stack = Offset(0, -deckIdx * 1.6);
          final tilt = widget.tiltDegrees * pi / 180;
          if (widget.kind == TactileDealKind.faceDown) {
            final q = TactileDealTiming.back.transform(p);
            const k = .7;
            final fromDeck = toDeck + stack;
            final pos = fromDeck * (1 - (q / k).clamp(0.0, 1.0));
            final rot = q < k ? tilt * q / k : tilt * (1 - (q - k) / (1 - k));
            final scale = q < k ? s0 + (1.08 - s0) * q / k : 1.08 - .08 * (q - k) / (1 - k);
            return _compose(pos, rot, scale, 0, waiting);
          }
          final q = TactileDealTiming.out.transform(p);
          const k = .55;
          final fromDeck = toDeck + stack;
          final mid = toDeck * .5 + const Offset(0, 14);
          final Offset pos;
          final double rot, scale, ry;
          if (q < k) {
            final f = q / k;
            pos = Offset.lerp(fromDeck, mid, f)!;
            rot = tilt * f;
            scale = s0 + (.85 - s0) * f;
            ry = pi + (2 * pi / 3 - pi) * f;
          } else {
            final f = (q - k) / (1 - k);
            pos = Offset.lerp(mid, Offset.zero, f)!;
            rot = tilt * (1 - f);
            scale = .85 + .15 * f;
            ry = 2 * pi / 3 * (1 - f);
          }
          return _compose(pos, rot, scale, ry, waiting);
        },
      ),
    );
  }

  Widget _compose(Offset pos, double rot, double scale, double ry, bool hidden) {
    final showBack = widget.back != null && ry > pi / 2;
    Widget face = widget.child;
    if (widget.back != null) {
      face = Stack(
        alignment: Alignment.center,
        children: [
          Opacity(opacity: showBack ? 0 : 1, child: widget.child),
          Positioned.fill(
            child: IgnorePointer(
              child: Opacity(
                opacity: showBack ? 1 : 0,
                child: Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.rotationY(pi), // un-mirror the back
                  child: Center(child: widget.back),
                ),
              ),
            ),
          ),
        ],
      );
    }
    final m = Matrix4.identity()
      ..setEntry(3, 2, 0.0012)
      ..rotateY(ry)
      ..rotateZ(rot)
      ..scaleByDouble(scale, scale, 1, 1);
    return IgnorePointer(
      ignoring: hidden,
      child: Opacity(
        opacity: hidden ? 0 : 1,
        child: Transform.translate(
          offset: pos,
          child: Transform(alignment: Alignment.center, transform: m, child: face),
        ),
      ),
    );
  }
}

/// The deck at the centre of the board: cards scale in, then leave one at a
/// time as the dealt cards take off.
class TactileDealDeck extends StatefulWidget {
  const TactileDealDeck({
    super.key,
    required this.count,
    required this.startElapsedMs,
    required this.deckWidth,
    required this.back,
  });

  final int count;
  final int startElapsedMs;
  final double deckWidth;
  final Widget back;

  @override
  State<TactileDealDeck> createState() => TactileDealDeckState();
}

class TactileDealDeckState extends State<TactileDealDeck> with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  late final int _total;

  /// Cards still in the deck now (test hook).
  int get remaining => widget.count - TactileDealTiming.departed(widget.count, _c.value * _total);

  @override
  void initState() {
    super.initState();
    _total = TactileDealTiming.takeoffMs(max(0, widget.count - 1), widget.count) + 40;
    _c = AnimationController(vsync: this, duration: Duration(milliseconds: _total));
    final start = (widget.startElapsedMs / _total).clamp(0.0, 1.0);
    _c.value = start;
    if (start < 1) _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.deckWidth;
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final ms = _c.value * _total;
          final left = widget.count - TactileDealTiming.departed(widget.count, ms);
          if (left <= 0) return SizedBox(width: w, height: w * 1.4);
          return SizedBox(
            width: w,
            height: w * 1.4,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                for (var k = 0; k < left; k++)
                  Transform.translate(
                    offset: Offset(0, -k * 1.6),
                    child: Transform.rotate(
                      angle: ((k % 3) - 1) * 2 * pi / 180,
                      child: Transform.scale(
                        scale: TactileDealTiming.back
                            .transform(((ms - k * TactileDealTiming.deckStaggerMs) / TactileDealTiming.deckAppearMs)
                                .clamp(0.0, 1.0))
                            .clamp(0.0, 1.2),
                        child: SizedBox(width: w, height: w * 1.4, child: widget.back),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// A fixed, per-card pose on the pile: a few degrees of tilt and a small
/// offset, derived only from the card's place in the pile and its value so
/// rebuilds never change it.
class TactilePilePose {
  const TactilePilePose({required this.angle, required this.offset});

  /// Radians.
  final double angle;
  final Offset offset;

  static const double minDegrees = 3.5;
  static const double maxDegrees = 7.5;

  double get degrees => angle * 180 / pi;

  static int _hash(String s) {
    var h = 0x811C9DC5;
    for (final u in s.codeUnits) {
      h ^= u;
      h = (h * 0x01000193) & 0xFFFFFFFF;
    }
    // Final avalanche so neighbouring indices don't correlate.
    h ^= h >> 15;
    h = (h * 0x2C1B3C6D) & 0xFFFFFFFF;
    h ^= h >> 12;
    h = (h * 0x297A2D39) & 0xFFFFFFFF;
    h ^= h >> 15;
    return h;
  }

  static TactilePilePose of(int index, String value, double cardWidth) {
    final h = _hash('$index:$value');
    final mag = minDegrees + ((h & 0xFFFF) / 0xFFFF) * (maxDegrees - minDegrees);
    final sign = ((h >> 16) & 1) == 0 ? -1.0 : 1.0;
    final dx = ((((h >> 8) & 0xFF) / 255) * 2 - 1) * cardWidth * 0.09;
    final dy = ((((h >> 20) & 0xFF) / 255) * 2 - 1) * cardWidth * 0.045;
    return TactilePilePose(angle: sign * mag * pi / 180, offset: Offset(dx, dy));
  }
}

/// A card already resting on the pile.
class TactilePileCard extends StatelessWidget {
  const TactilePileCard({super.key, required this.pose, required this.child});
  final TactilePilePose pose;
  final Widget child;

  @override
  Widget build(BuildContext context) => Transform.translate(
        offset: pose.offset,
        child: Transform.rotate(angle: pose.angle, child: child),
      );
}

/// The card just played: lowers onto the pile (420 ms, out easing) with a
/// slightly exaggerated tilt that settles into its pose. There is no second
/// pump after it lands; the placement motion is enough.
class TactileLandingCard extends StatefulWidget {
  const TactileLandingCard({super.key, required this.pose, required this.child, this.lift = 26});
  final TactilePilePose pose;
  final double lift;
  final Widget child;

  static const int flyMs = 420;
  static const int totalMs = flyMs;

  @override
  State<TactileLandingCard> createState() => _TactileLandingCardState();
}

class _TactileLandingCardState extends State<TactileLandingCard> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: TactileLandingCard.totalMs))
        ..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final ms = _c.value * TactileLandingCard.totalMs;
        final p = (ms / TactileLandingCard.flyMs).clamp(0.0, 1.0);
        final q = TactileDealTiming.out.transform(p);
        final scale = 1 + .12 * (1 - q);
        final opacity = (ms / 90).clamp(0.0, 1.0);
        return Opacity(
          opacity: opacity,
          child: Transform.translate(
            offset: widget.pose.offset + Offset(0, -widget.lift * (1 - q)),
            child: Transform.rotate(
              angle: widget.pose.angle * (1 + 1.2 * (1 - q)),
              child: Transform.scale(scale: scale, child: child),
            ),
          ),
        );
      },
      child: widget.child,
    );
  }
}

/// Short horizontal jitter when a Binary hybrid swaps face each second.
class TactileBinaryShake extends StatefulWidget {
  const TactileBinaryShake({
    super.key,
    required this.face,
    required this.child,
    this.enabled = true,
  });

  final String face;
  final Widget child;
  final bool enabled;

  @override
  State<TactileBinaryShake> createState() => _TactileBinaryShakeState();
}

class _TactileBinaryShakeState extends State<TactileBinaryShake>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 110),
  );
  late final Animation<double> _dx = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 0, end: -5.5), weight: 1),
    TweenSequenceItem(tween: Tween(begin: -5.5, end: 5.0), weight: 1),
    TweenSequenceItem(tween: Tween(begin: 5.0, end: -3.0), weight: 1),
    TweenSequenceItem(tween: Tween(begin: -3.0, end: 0), weight: 1),
  ]).animate(CurvedAnimation(parent: _c, curve: Curves.easeOut));

  @override
  void didUpdateWidget(covariant TactileBinaryShake oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.enabled && oldWidget.face != widget.face) {
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _dx,
      builder: (context, child) => Transform.translate(
        offset: Offset(_dx.value, 0),
        child: child,
      ),
      child: widget.child,
    );
  }
}
