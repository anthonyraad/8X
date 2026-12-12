// ignore_for_file: deprecated_member_use
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scssrs/main.dart';
import 'package:scssrs/ui/card_widget.dart';
import 'package:scssrs/ui/tactile/glyph_text.dart';
import 'package:scssrs/ui/tactile/tactile_cards.dart';
import 'package:scssrs/ui/tactile/tactile_palette.dart';
import 'package:scssrs/ui/tactile/tactile_widgets.dart';
import 'package:scssrs/ui/visual_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _host(Widget child) => MaterialApp(
      home: Scaffold(body: Center(child: SizedBox(width: 100, height: 150, child: child))),
    );

void main() {
  setUpAll(() async {
    final file = File('assets/fonts/balatro.ttf');
    if (file.existsSync()) {
      final loader = FontLoader('Balatro')
        ..addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
      await loader.load();
    }
  });
  setUp(() {
    GameVisuals.ambientMotion = false;
  });
  tearDown(() {
    GameVisuals.current = kVisualTheme;
    TactileHomeHero.debugInitialValues = null;
  });

  group('the switch', () {
    test('ships Tactile, and classic is one value away', () {
      expect(kVisualTheme, VisualTheme.tactile);
      expect(VisualTheme.values, [VisualTheme.classic, VisualTheme.tactile]);
    });
  });

  group('classic is unchanged from 1.0.2', () {
    setUp(() => GameVisuals.current = VisualTheme.classic);

    test('tokens return the original values', () {
      expect(GameVisuals.isTactile, isFalse);
      expect(GameVisuals.appFontFamily, isNull);
      expect(GameVisuals.fontFamily, 'Balatro');
      expect(GameVisuals.playmats, [
        for (var i = 1; i <= 6; i++) 'assets/images/playmat$i.webp',
      ]);
      expect(GameVisuals.playmatScale, 4.25);
      expect(GameVisuals.tableBackdrop, Colors.black);
      expect(GameVisuals.cardShadow, [
        BoxShadow(
          color: Colors.black.withOpacity(0.4),
          blurRadius: 8,
          offset: const Offset(2, 4),
          spreadRadius: 1,
        ),
      ]);
      expect(GameVisuals.selectedCardBorder, const Color.fromARGB(200, 100, 180, 255));
      expect(GameVisuals.selectedCardGlow, const Color.fromARGB(60, 100, 180, 255));
      expect(GameVisuals.selectionRowBorder, const Color.fromARGB(227, 103, 164, 255));
      expect(GameVisuals.modifierBorder, const Color.fromARGB(255, 134, 158, 255));
      expect(GameVisuals.modifierSelectedBorder, const Color.fromARGB(247, 0, 255, 229));
      expect(GameVisuals.homeScrim, Colors.black.withOpacity(0.7));
      expect(GameVisuals.homePlayButton, const Color.fromARGB(255, 95, 77, 255));
      expect(GameVisuals.primaryButton, const Color.fromARGB(255, 77, 104, 255));
      expect(GameVisuals.victoryAccent, Colors.greenAccent);
      expect(GameVisuals.defeatAccent, Colors.redAccent);
      expect(GameVisuals.resultsBackdropOpacity, 0.5);
      expect(GameVisuals.tutorialBubbleFill, const Color(0xFF141414));
      expect(GameVisuals.logText(Colors.redAccent), Colors.redAccent);
    });

    testWidgets('cards are the original PNGs', (tester) async {
      await tester.pumpWidget(_host(const CardWidget(value: '5')));
      final img = tester.widget<Image>(find.byType(Image));
      expect((img.image as AssetImage).assetName, 'assets/images/5.png');
      expect(find.byType(TactileCardFace), findsNothing);

      await tester.pumpWidget(_host(const CardWidget(isCardBack: true, cardBackAsset: 'assets/images/cardback3.png')));
      final back = tester.widget<Image>(find.byType(Image));
      expect((back.image as AssetImage).assetName, 'assets/images/cardback3.png');
      expect(find.byType(TactileCardBack), findsNothing);
    });

    testWidgets('GlyphText is a plain Text', (tester) async {
      await tester.pumpWidget(_host(const GlyphText('2×')));
      expect(find.text('2×'), findsOneWidget);
      expect(find.byType(PixelGlyph), findsNothing);
    });

    testWidgets('home screen is the classic one', (tester) async {
      SharedPreferences.setMockInitialValues({'hasCompletedTutorial': true});
      await tester.pumpWidget(const MyApp());
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Play'), findsOneWidget);
      expect(find.byType(ElevatedButton), findsWidgets);
      expect(find.text('8X'), findsNothing);
      expect(find.text('Vs'), findsOneWidget); // classic top-left chip stays
      expect(find.byKey(const ValueKey('tactile-home-gem')), findsNothing);
      expect(find.byKey(const ValueKey('tactile-home-versus')), findsNothing);
      expect(find.byKey(const ValueKey('tactile-home-arcade')), findsNothing);
      expect(find.byType(TactileSlabButton), findsNothing);
      expect(find.byKey(const ValueKey('tactile-home-settings')), findsNothing);
      expect(find.byKey(const ValueKey('tactile-home-best')), findsNothing);
      expect(find.byKey(const ValueKey('tactile-home-difficulty')), findsNothing);
      expect(find.byKey(const ValueKey('tactile-home-howto')), findsNothing);
      expect(find.byTooltip('Settings'), findsOneWidget); // classic gear stays
      final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app.theme!.textTheme.bodyMedium!.fontFamily, isNot('Balatro'));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    });
  });

  group('Tactile', () {
    setUp(() => GameVisuals.current = VisualTheme.tactile);

    test('uses Balatro for all app text', () {
      expect(GameVisuals.appFontFamily, 'Balatro');
      final theme = ThemeData(fontFamily: GameVisuals.appFontFamily);
      expect(theme.textTheme.bodyMedium!.fontFamily, 'Balatro');
      expect(theme.textTheme.titleLarge!.fontFamily, 'Balatro');
      expect(theme.textTheme.labelLarge!.fontFamily, 'Balatro');
    });

    testWidgets('cards are painted, with numerals in Balatro', (tester) async {
      await tester.pumpWidget(_host(const CardWidget(value: 'q')));
      expect(find.byType(TactileCardFace), findsOneWidget);
      final big = tester.widget<Text>(find.byWidgetPredicate(
        (w) => w is Text && w.data == '12' && (w.style?.fontSize ?? 0) > 20,
      ));
      expect(big.style!.fontFamily, 'Balatro');
      expect(big.style!.color, TactilePalette.numeral(12));
    });

    testWidgets('card backs keep their variant gem', (tester) async {
      const cases = {
        'assets/images/cardback.png': 'diamond',
        'assets/images/cardback2.png': 'onyx',
        'assets/images/cardback3.png': 'amber',
        'assets/images/cardback4.png': 'amethyst',
        'assets/images/cardback5.png': 'opal',
      };
      for (final e in cases.entries) {
        await tester.pumpWidget(_host(CardWidget(isCardBack: true, cardBackAsset: e.key)));
        final gems = tester
            .widgetList<Image>(find.byType(Image))
            .map((i) => (i.image as AssetImage).assetName)
            .toSet();
        expect(gems, {'assets/images/tactile/gem_${e.value}.png'}, reason: e.key);
      }
    });

    testWidgets('×, − and ½ are painted, never left to a fallback font', (tester) async {
      await tester.pumpWidget(_host(const GlyphText('2× −1 −½',
          style: TextStyle(fontFamily: 'Balatro', fontSize: 28, color: Colors.black))));
      expect(find.byType(PixelGlyph), findsNWidgets(4));
      final rich = tester.widget<RichText>(find.byType(RichText).first);
      final plain = rich.text.toPlainText(includePlaceholders: false);
      for (final c in GlyphText.paintedGlyphs.runes) {
        expect(plain.runes.contains(c), isFalse, reason: String.fromCharCode(c));
      }
    });

    test('painted glyphs sit on Balatro\'s pixel grid', () {
      // Balatro's hyphen is 6 px wide and 2 px tall, 6 px above the baseline.
      expect(PixelGlyphPainter.cells('−'), [const Rect.fromLTWH(0, 6, 6, 2)]);
      // The × spans the same band as '+' (3..10 px up) with 2 px strokes.
      final x = PixelGlyphPainter.cells('×');
      final top = x.map((r) => r.bottom).reduce((a, b) => a > b ? a : b);
      final bottom = x.map((r) => r.top).reduce((a, b) => a < b ? a : b);
      expect(bottom, 3);
      expect(top, 10);
      expect(x.every((r) => r.width == 2 && r.height == 2), isTrue);
      expect(PixelGlyphPainter.cells('½'), isNotEmpty);
    });

    test('modifier labels use the painted glyphs and give no hints', () {
      expect(tactileModifierStyle('2x').label, '2×');
      expect(tactileModifierStyle('-0.5').label, '−½');
      expect(tactileModifierStyle('-1').label, '−1');
      for (final m in ['2x', '-1', '-3', '-0.5', '+1', '+1.5', '+3', '+5', '+11', 'rewind', 'mulligan', 'draw1']) {
        final st = tactileModifierStyle(m);
        expect(st.caption.contains('HALF OF'), isFalse);
        expect(st.label.contains('='), isFalse);
      }
    });

    test('joker reads 0.5 and an unresolved ace reads 1(4); resolved aces keep 1 or 14', () {
      expect(tactileCardLabel('jkr', true).big, '0.5');
      expect(tactileCardLabel('jkr', true).index, 'J');
      expect(tactileCardLabel('jkr', false).big, '0.5');
      expect(tactileCardLabel('a', false).big, '1(4)');
      expect(tactileCardLabel('a', false).index, '1(4)');
      expect(tactileCardLabel('j', false).index, '11');
      expect(tactileCardLabel('q', false).index, '12');
      expect(tactileCardLabel('k', false).index, '13');
      expect(tactileCardLabel('1', false).big, '1');
      expect(tactileCardLabel('1', false).index, '1');
      expect(tactileCardLabel('14', false).big, '14');
      expect(tactileCardLabel('14', false).index, '14');
      expect(tactileCardLabel('10', false).big, '10');
    });

    testWidgets('0.5 and 1(4) match a 2-digit card\'s width and stay inside the card', (tester) async {
      Widget cell(String key, Widget child) => SizedBox(
            key: ValueKey(key),
            width: 100,
            height: 150,
            child: child,
          );
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Row(children: [
            cell('j', const CardWidget(value: 'jkr', isJoker: true)),
            cell('a', const CardWidget(value: 'a')),
            cell('ten', const CardWidget(value: '10')),
            cell('seven', const CardWidget(value: '7')),
          ]),
        ),
      ));
      await tester.pump();
      bool inside(Rect inner, Rect outer) =>
          outer.inflate(0.5).contains(inner.topLeft) && outer.inflate(0.5).contains(inner.bottomRight - const Offset(0.01, 0.01));
      for (final key in ['j', 'a', 'ten', 'seven']) {
        final card = tester.getRect(find.byKey(ValueKey(key)));
        for (final el in find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(Text)).evaluate()) {
          final r = tester.getRect(find.byElementPredicate((e) => e == el));
          expect(inside(r, card), isTrue, reason: '${(el.widget as Text).data} $r outside $card');
        }
      }
      Finder big(String key, String label) => find.descendant(
            of: find.byKey(ValueKey(key)),
            matching: find.byWidgetPredicate((w) => w is Text && w.data == label && (w.style?.fontSize ?? 0) > 20),
          );
      final ten = tester.getRect(big('ten', '10'));
      final joker = tester.getRect(big('j', '0.5'));
      final ace = tester.getRect(big('a', '1(4)'));
      // Longer labels stay the same height as a 2-digit face and no wider than
      // the card-face budget (~64% of the card, a little over "10").
      expect(joker.height, closeTo(ten.height, 1.5));
      expect(ace.height, closeTo(ten.height, 1.5));
      expect(joker.width, lessThanOrEqualTo(100 * 0.80));
      expect(ace.width, lessThanOrEqualTo(100 * 0.80));
      expect(joker.width, greaterThanOrEqualTo(ten.width - 0.5));
      expect(ace.width, greaterThanOrEqualTo(ten.width - 0.5));
    });

    testWidgets('victory plaque is seafoam with outlined ink letters', (tester) async {
      expect(GameVisuals.victoryAccent, TactilePalette.playSeafoam);
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: Center(child: TactileResultBanner(isWin: true, fontSize: 40))),
      ));
      final fill = tester
          .widgetList<Container>(find.descendant(of: find.byType(TactileResultBanner), matching: find.byType(Container)))
          .map((c) => c.decoration)
          .whereType<BoxDecoration>()
          .first
          .color;
      expect(fill, TactilePalette.playSeafoam);
      expect(fill, const Color(0xFF74F2D2));
      final title = tester.widget<TactileOutlinedText>(find.byType(TactileOutlinedText));
      expect(title.text, 'VICTORY!');
      expect(title.color, TactilePalette.ink);
      expect(title.outline, 0);
      expect(title.drop, 4);
      final la = title.color.computeLuminance(), lb = fill!.computeLuminance();
      expect((max(la, lb) + 0.05) / (min(la, lb) + 0.05), greaterThan(7.0));
    });

    testWidgets('selection works exactly like classic: lift, glow, +/- and Play, no hints',
        (tester) async {
      SharedPreferences.setMockInitialValues({'hasCompletedTutorial': true});
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(const MyApp());
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byKey(const ValueKey('tactile-home-gem')), findsOneWidget); // Tactile home
      await tester.tap(find.text('Play'));
      await tester.pump(const Duration(milliseconds: 200)); // action fires at ~140 ms
      await tester.pump(const Duration(seconds: 3)); // the opening deal (<2 s) has landed
      expect(find.byKey(const ValueKey('tactile-home-gem')), findsNothing);

      final faces = find.byType(TactileCardFace);
      final handB = faces.last;
      Iterable<T> above<T extends Widget>(Finder f) =>
          tester.widgetList<T>(find.ancestor(of: f, matching: find.byType(T)));
      expect(above<AnimatedScale>(handB).map((w) => w.scale), contains(1.0));

      await tester.tap(handB);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final picked = find.byType(TactileCardFace).last;
      // Same lift (12 px), scale (1.05) and glowing border as classic, in Sun.
      expect(
        above<AnimatedContainer>(picked).where((c) => c.transform != null).map((c) => c.transform!.getTranslation().y),
        contains(-12.0),
      );
      expect(above<AnimatedScale>(picked).map((w) => w.scale), contains(1.05));
      final ring = above<AnimatedContainer>(picked)
          .map((c) => c.decoration)
          .whereType<BoxDecoration>()
          .where((d) => d.border != null)
          .first;
      expect((ring.border! as Border).top.color, TactilePalette.sun);
      expect(ring.boxShadow!.single.color, GameVisuals.selectedCardGlow);
      // Play (=) shows for one card; no operator yet.
      expect(find.byWidgetPredicate((w) => w is TactileSymbolTile && w.symbol == '='), findsOneWidget);
      expect(find.byWidgetPredicate((w) => w is TactileSymbolTile && w.symbol == '+'), findsNothing);

      final now = find.byType(TactileCardFace);
      final handA = now.at(now.evaluate().length - 2); // the other hand card
      await tester.tap(handA);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final plus = find.byWidgetPredicate((w) => w is TactileSymbolTile && w.symbol == '+');
      expect(plus, findsOneWidget);
      await tester.tap(plus);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byWidgetPredicate((w) => w is TactileSymbolTile && w.symbol == '-'), findsOneWidget);

      // No equation preview, halve/double hint or merged result card.
      // (Modifier cards may be dealt with their own DOUBLE caption; those are not hints.)
      final modifierTexts = find
          .descendant(of: find.byType(TactileModifierFace), matching: find.byType(Text))
          .evaluate()
          .map((e) => e.widget)
          .toSet();
      for (final t in tester.widgetList<Text>(find.byType(Text))) {
        if (modifierTexts.contains(t)) continue;
        final s = (t.data ?? t.textSpan?.toPlainText() ?? '').toUpperCase();
        expect(s.contains('HALF'), isFalse, reason: s);
        expect(s.contains('DOUBLE'), isFalse, reason: s);
        expect(RegExp(r'\d\s*[+-]\s*\d\s*=').hasMatch(s), isFalse, reason: s);
      }

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    });
  });

  group('Tactile home v2', () {
    setUp(() => GameVisuals.current = VisualTheme.tactile);

    double contrast(Color a, Color b) {
      final la = a.computeLuminance(), lb = b.computeLuminance();
      return (max(la, lb) + 0.05) / (min(la, lb) + 0.05);
    }

    Future<void> pumpHome(WidgetTester tester, {int bestStreak = 0}) async {
      SharedPreferences.setMockInitialValues(
          {'hasCompletedTutorial': true, 'winStreakHighScore': bestStreak});
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MyApp());
      await tester.pump(const Duration(milliseconds: 500));
    }

    Future<void> tearDownApp(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    }

    final arcadeDisplay =
        find.byWidgetPredicate((w) => w.runtimeType.toString() == '_ArcadeScoreDisplay');

    testWidgets('title is the outlined Diamond gem, with no 8X wordmark or tagline', (tester) async {
      await pumpHome(tester);
      expect(tester.widget(find.byKey(const ValueKey('tactile-home-gem'))), isA<TactilePixelGem>());
      expect(find.text('8X'), findsNothing);
      expect(find.textContaining('Double it'), findsNothing);
      expect(find.textContaining('Win three'), findsNothing);
      await tearDownApp(tester);
    });

    testWidgets('Play is a seafoam slab with a readable ink label', (tester) async {
      await pumpHome(tester);
      final play = tester.widget<TactileSlabButton>(
          find.byWidgetPredicate((w) => w is TactileSlabButton && w.label == 'Play'));
      expect(play.color, const Color(0xFF74F2D2));
      expect(play.color, TactilePalette.playSeafoam);
      expect(play.textColor, TactilePalette.ink);
      expect(contrast(play.color, play.textColor), greaterThan(7.0));
      await tearDownApp(tester);
    });

    testWidgets('Versus button opens the existing Vs flow and replaces the Vs chip', (tester) async {
      await pumpHome(tester);
      expect(find.text('Vs'), findsNothing);
      final versus = tester.widget<TactileSlabButton>(find.byKey(const ValueKey('tactile-home-versus')));
      expect(versus.label, 'Versus');
      expect(versus.leading, isNull);
      expect(versus.color, TactilePalette.playLavender);
      expect(versus.textColor, TactilePalette.ink);
      expect(contrast(versus.color, versus.textColor), greaterThan(7.0));
      expect(find.text('Versus Mode'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('tactile-home-versus')));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Versus Mode'), findsOneWidget);
      expect(arcadeDisplay, findsNothing);
      await tearDownApp(tester);
    });

    testWidgets('Arcade button starts Arcade mode', (tester) async {
      await pumpHome(tester);
      final arcade = tester.widget<TactileSlabButton>(find.byKey(const ValueKey('tactile-home-arcade')));
      expect(arcade.label, 'Arcade');
      expect(arcade.leading, isNull);
      expect(arcade.color, TactilePalette.sky);
      expect(arcade.textColor, TactilePalette.ink);
      expect(arcadeDisplay, findsNothing);
      await tester.tap(find.byKey(const ValueKey('tactile-home-arcade')));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 500));
      expect(arcadeDisplay, findsOneWidget);
      expect(find.byKey(const ValueKey('tactile-home-gem')), findsNothing);
      expect(find.text('Versus Mode'), findsNothing);
      await tearDownApp(tester);
    });

    testWidgets('Trials and Unlocks sit under Versus and Arcade', (tester) async {
      await pumpHome(tester);
      final trials = tester.widget<TactileSlabButton>(find.byKey(const ValueKey('tactile-home-trials')));
      final unlocks = tester.widget<TactileSlabButton>(find.byKey(const ValueKey('tactile-home-unlocks')));
      expect(trials.label, 'Trials');
      expect(unlocks.label, 'Unlocks');
      expect(trials.leading, isNull);
      expect(unlocks.leading, isNull);
      expect(trials.color, TactilePalette.trialsViolet);
      expect(unlocks.color, TactilePalette.unlocksBlue);
      expect(trials.textColor, TactilePalette.ink);
      expect(unlocks.textColor, TactilePalette.ink);
      expect(contrast(trials.color, trials.textColor), greaterThan(4.5));
      expect(contrast(unlocks.color, unlocks.textColor), greaterThan(4.5));
      expect(trials.color.computeLuminance(), lessThan(TactilePalette.playLavender.computeLuminance()));
      expect(unlocks.color.computeLuminance(), lessThan(TactilePalette.sky.computeLuminance()));
      await tester.tap(find.byKey(const ValueKey('tactile-home-unlocks')));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byKey(const ValueKey('tactile-unlocks-page')), findsOneWidget);
      expect(find.text('Versus Mode'), findsNothing);
      expect(arcadeDisplay, findsNothing);
      expect(find.byKey(const ValueKey('tactile-home-play')), findsOneWidget);
      await tearDownApp(tester);
    });

    testWidgets('Play, Versus and Arcade use the mock .btn geometry', (tester) async {
      await pumpHome(tester);
      final playF = find.byKey(const ValueKey('tactile-home-play'));
      final vsF = find.byKey(const ValueKey('tactile-home-versus'));
      final arcF = find.byKey(const ValueKey('tactile-home-arcade'));
      final play = tester.getRect(playF), vs = tester.getRect(vsF), arc = tester.getRect(arcF);
      final screenW = tester.view.physicalSize.width / tester.view.devicePixelRatio;
      // Play spans the screen minus the mock's 28 px margins; 76 px body + 8 px drop.
      expect(play.width, closeTo(screenW - 56, 0.5));
      expect(play.height, closeTo(84, 0.5));
      // Versus + Arcade together span exactly Play's width, 16 px apart, 54 + 6 px tall.
      expect(vs.left, closeTo(play.left, 0.5));
      expect(arc.right, closeTo(play.right, 0.5));
      expect(arc.left - vs.right, closeTo(16, 0.5));
      expect(vs.width, closeTo(arc.width, 0.5));
      expect(vs.height, closeTo(60, 0.5));
      expect(arc.height, closeTo(60, 0.5));
      expect(vs.top - play.bottom, closeTo(12, 0.5));
      expect(vs.top, closeTo(arc.top, 0.5));
      for (final f in [playF, vsF, arcF]) {
        final b = tester.widget<TactileSlabButton>(f);
        expect(b.radius, 20);
        expect(b.outline, 4);
        expect(b.cssShine, isTrue);
      }
      final p = tester.widget<TactileSlabButton>(playF);
      expect(p.fontSize, 34);
      expect(p.depth, 8);
      final v = tester.widget<TactileSlabButton>(vsF);
      expect(v.fontSize, 21);
      expect(v.depth, 6);
      expect(v.leading, isNull);
      final trials = tester.getRect(find.byKey(const ValueKey('tactile-home-trials')));
      final unlocks = tester.getRect(find.byKey(const ValueKey('tactile-home-unlocks')));
      expect(trials.left, closeTo(vs.left, 0.5));
      expect(unlocks.right, closeTo(arc.right, 0.5));
      expect(trials.top, closeTo(unlocks.top, 0.5));
      expect(trials.top - vs.bottom, closeTo(12, 0.5));
      expect(trials.width, closeTo(vs.width, 0.5));
      expect(unlocks.width, closeTo(arc.width, 0.5));
      expect(trials.height, closeTo(vs.height, 0.5));
      // (Label fit is checked in the Balatro captures; widget tests render the Ahem font.)
      await tearDownApp(tester);
    });

    testWidgets('corners: Settings top-left, difficulty slab top-right, How to Play at the bottom',
        (tester) async {
      await pumpHome(tester, bestStreak: 6);
      await tester.pump(const Duration(milliseconds: 500));
      final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
      final gear = tester.getRect(find.byKey(const ValueKey('tactile-home-settings')));
      final diff = tester.getRect(find.byKey(const ValueKey('tactile-home-difficulty')));
      final howto = tester.getRect(find.text('How to Play'));
      final play = tester.getRect(find.byKey(const ValueKey('tactile-home-play')));
      expect(gear.left, lessThan(40));
      expect(gear.top, lessThan(60));
      expect(gear.size, const Size(46, 51)); // 46 px square + 5 px drop
      expect(find.descendant(of: find.byKey(const ValueKey('tactile-home-settings')), matching: find.text('&')),
          findsOneWidget);
      // Difficulty slab mirrors the settings slab: same height, same top, same side inset.
      expect(diff.height, gear.height);
      expect(diff.top, closeTo(gear.top, 0.5));
      expect(diff.right, closeTo(screen.width - gear.left, 0.5));
      expect(diff.width, greaterThan(gear.width)); // label + caret, not a square
      expect(find.text('Dull'), findsOneWidget);
      expect(find.byKey(const ValueKey('tactile-home-best')), findsNothing);
      expect(howto.bottom, greaterThan(screen.height - 60));
      expect(howto.top, greaterThan(play.bottom));
      expect(find.text(': 6'), findsNothing);
      // Opening the slab offers Dull / Keen / Sharp and keeps the same value set.
      await tester.tap(find.byKey(const ValueKey('tactile-home-difficulty')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Keen'), findsOneWidget);
      expect(find.text('Sharp'), findsOneWidget);
      await tester.tap(find.text('Sharp'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.widget<TactileDifficultySlab>(find.byKey(const ValueKey('tactile-home-difficulty'))).value, 3);
      // Same taps as before: gear opens Settings, link toggles the rules.
      expect(find.text('Take turns playing card(s)'), findsNothing);
      await tester.tap(find.text('How to Play'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Take turns playing card(s)'), findsOneWidget);
      await tester.tap(find.text('How to Play'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Take turns playing card(s)'), findsNothing);
      expect(find.text('Sharp Wins'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('tactile-home-settings')));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Stats'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('tactile-settings-stats')));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Sharp Wins'), findsOneWidget);
      await tearDownApp(tester);
    });

    testWidgets('difficulty slab shrinks into the corner when a match starts', (tester) async {
      await pumpHome(tester);
      final before = tester.getRect(find.byKey(const ValueKey('tactile-home-difficulty')));
      await tester.tap(find.byKey(const ValueKey('tactile-home-play')));
      // The slab button waits 140 ms before firing Play.
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump(const Duration(milliseconds: 40));
      final mid = tester.getRect(find.byKey(const ValueKey('tactile-home-difficulty')));
      expect(mid.height, lessThan(before.height - 4));
      expect(mid.height, greaterThan(before.height * 0.7));
      expect(mid.right, closeTo(before.right, 0.5));
      expect(mid.top, closeTo(before.top, 0.5));
      await tester.pump(const Duration(milliseconds: 300));
      final after = tester.getRect(find.byKey(const ValueKey('tactile-home-difficulty')));
      expect(after.height, closeTo(before.height * 0.7, 0.8));
      expect(after.right, closeTo(before.right, 0.5));
      await tearDownApp(tester);
    });

    for (final dpr in [2.625, 2.75, 3.0]) {
    for (final bodyH in [176.0, 137.0]) {
      testWidgets('home gem at $bodyH dp, dpr $dpr: thick rounded outline outside the facets, solid ink drop', (tester) async {
        final o = TactilePixelGemPainter.outlineFor(bodyH, dpr);
        final depth = TactilePixelGemPainter.depthFor(bodyH, dpr);
        expect(o, inInclusiveRange(4.5, 6.5), reason: 'outline is ~6 dp at 176, ~4.7+ at 137');
        expect(depth, inInclusiveRange(5.0, 8.0), reason: 'drop is ~7 dp, in the buttons\' 6–8 px range');
        final w = bodyH * kTactilePixelGemAspect, h = bodyH + depth;
        final pw = (w * dpr).round(), ph = (h * dpr).round();
        final data = (await tester.runAsync(() async {
          final rec = ui.PictureRecorder();
          final canvas = Canvas(rec)..scale(dpr);
          TactilePixelGemPainter(dpr: dpr).paint(canvas, Size(w, h));
          final img = await rec.endRecording().toImage(pw, ph);
          return img.toByteData(format: ui.ImageByteFormat.rawRgba);
        }))!;
        Color px(int x, int y) {
          final i = (y * pw + x) * 4;
          return Color.fromARGB(data.getUint8(i + 3), data.getUint8(i), data.getUint8(i + 1), data.getUint8(i + 2));
        }
        bool isFacet(Color c) {
          if (c.alpha != 255) return false;
          for (final col in kTactileGemFacetColors) {
            if (c.value == col.value) return true;
          }
          return false;
        }
        bool isInk(Color c) => c.alpha == 255 && c.value == kTactileGemOutlineColor.value;
        final opx = (o * dpr).round();
        final dpx = (depth * dpr).round();
        final bodyBottom = (bodyH * dpr).round();
        // Facet centres keep their exact colours — the outline and slash never cover them.
        Color atGrid(double c, double r) {
          final x = ((o + (w - 2 * o) * c / 19) * dpr).floor();
          final y = ((o + (bodyH - 2 * o) * r / 13) * dpr).floor();
          return px(x, y);
        }
        expect(atGrid(12.5, 1.2).value, kTactileGemTable.value, reason: 'table');
        expect(atGrid(4.5, 3.7).value, kTactileGemLeftCrown.value, reason: 'left crown');
        expect(atGrid(14.5, 3.7).value, kTactileGemRightCrown.value, reason: 'right crown');
        expect(atGrid(9.5, 9.0).value, kTactileGemPavilion.value, reason: 'pavilion');
        expect(atGrid(5.5, 1.0).value, kTactileGemGlint.value, reason: 'glint');
        // No light pixels on the ink outline or drop: every solid pixel that is
        // not a facet is the ink colour (no white rim along the facet edge).
        var lightPx = 0;
        for (var y = 0; y < ph; y++) {
          for (var x = 0; x < pw; x++) {
            final c = px(x, y);
            if (c.alpha < 128 || isFacet(c)) continue;
            // (Anti-aliased lip pixels are premultiplied, so only brighter-than-ink counts.)
            if (c.red > 0x2A + 10 || c.green > 0x1B + 10 || c.blue > 0x4D + 10) lightPx++;
          }
        }
        expect(lightPx, 0, reason: 'outline boundary has no light pixels');
        // Nearest-facet distance map (Euclidean) over the body, for width checks.
        const inf = 1e9;
        final dist = List<double>.filled(pw * ph, inf);
        final q = <int>[];
        for (var y = 0; y < bodyBottom && y < ph; y++) {
          for (var x = 0; x < pw; x++) {
            if (!isFacet(px(x, y))) continue;
            dist[y * pw + x] = 0;
            q.add(y * pw + x);
          }
        }
        void consider(int x, int y, double nd) {
          if (x < 0 || x >= pw || y < 0 || y >= ph) return;
          final k = y * pw + x;
          if (nd < dist[k]) {
            dist[k] = nd;
            q.add(k);
          }
        }
        for (var i = 0; i < q.length; i++) {
          final k = q[i], x0 = k % pw, y0 = k ~/ pw, d0 = dist[k];
          consider(x0 - 1, y0, d0 + 1);
          consider(x0 + 1, y0, d0 + 1);
          consider(x0, y0 - 1, d0 + 1);
          consider(x0, y0 + 1, d0 + 1);
          consider(x0 - 1, y0 - 1, d0 + 1.41421356);
          consider(x0 + 1, y0 - 1, d0 + 1.41421356);
          consider(x0 - 1, y0 + 1, d0 + 1.41421356);
          consider(x0 + 1, y0 + 1, d0 + 1.41421356);
        }
        // The hard drop is the silhouette shifted down, so it peeks out along
        // the tapering sides even above bodyBottom. Those pixels are the
        // shadow, not a too-thick outline.
        bool visibleShadow(int x, int y) {
          if (y < dpx) return false;
          final c = px(x, y);
          if (isFacet(c) || c.alpha <= 32) return false;
          return px(x, y - dpx).alpha > 32;
        }
        var ring = 0, tooFar = 0, holes = 0;
        for (var y = 0; y < bodyBottom && y < ph; y++) {
          for (var x = 0; x < pw; x++) {
            final c = px(x, y);
            if (isFacet(c) || visibleShadow(x, y)) continue;
            final d = dist[y * pw + x];
            if (c.alpha > 32) {
              ring++;
              // Only solid pixels; AA at the rounded lip can sit 1 px past the radius.
              if (c.alpha > 200 && d > opx + 2) tooFar++;
            } else if (d < opx - 2) {
              holes++;
            }
          }
        }
        expect(ring, greaterThan(1000));
        expect(tooFar, 0, reason: 'outline stays within ${o.toStringAsFixed(2)} dp of the facets');
        expect(holes, 0, reason: 'outline has no gaps; facets never touch the background');
        // Solid offset drop: a slice halfway down the lip is opaque ink (no blur),
        // and the last opaque row sits at body + depth.
        final midY = min(ph - 1, bodyBottom + dpx ~/ 2);
        var inkRun = 0, fuzzy = 0;
        for (var x = 0; x < pw; x++) {
          final c = px(x, midY);
          if (isInk(c)) {
            inkRun++;
          } else if (c.alpha > 0 && !isFacet(c)) {
            fuzzy++;
          }
        }
        expect(inkRun, greaterThan(20), reason: 'solid ink drop at mid-lip');
        expect(fuzzy, lessThan(inkRun ~/ 4), reason: 'drop is a hard offset, not a soft halo');
        var lastRow = -1, lastSolid = -1;
        for (var y = ph - 1; y >= 0; y--) {
          for (var x = 0; x < pw; x++) {
            final a = px(x, y).alpha;
            if (a > 0 && lastRow < 0) lastRow = y;
            if (a > 200 && lastSolid < 0) lastSolid = y;
          }
          if (lastRow >= 0 && lastSolid >= 0) break;
        }
        expect(lastRow, closeTo(ph - 1, 2));
        expect(lastSolid, closeTo(ph - 1, 2), reason: 'hard drop reaches the bottom, minus the AA lip');
        var bottomInk = 0;
        for (var x = 0; x < pw; x++) {
          final c = px(x, lastSolid);
          if (c.alpha > 200) {
            expect(isInk(c) || (c.red < 50 && c.blue < 90), isTrue);
            bottomInk++;
          }
        }
        expect(bottomInk, greaterThan(0));
      });
    }
    }

    for (final phone in [
      (name: 'narrow phone 320x640', size: const Size(320, 640), dpr: 2.0, top: 24.0, bottom: 0.0),
      (name: 'small phone 360x640', size: const Size(360, 640), dpr: 3.0, top: 24.0, bottom: 0.0),
      (name: 'Pixel 10 411x923', size: const Size(411.4, 923.4), dpr: 2.625, top: 48.0, bottom: 24.0),
    ]) {
      testWidgets('gem is wordmark-sized and the home fits without overlap on ${phone.name}', (tester) async {
        SharedPreferences.setMockInitialValues({'hasCompletedTutorial': true, 'winStreakHighScore': 12});
        tester.view.physicalSize = phone.size * phone.dpr;
        tester.view.devicePixelRatio = phone.dpr;
        tester.view.padding = FakeViewPadding(top: phone.top * phone.dpr, bottom: phone.bottom * phone.dpr);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(const MyApp());
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump(const Duration(milliseconds: 500));
        expect(tester.takeException(), isNull);
        Rect r(Finder f) => tester.getRect(f);
        final gem = r(find.byKey(const ValueKey('tactile-home-gem')));
        final rects = <String, Rect>{
          'gear': r(find.byKey(const ValueKey('tactile-home-settings'))),
          'difficulty': r(find.byKey(const ValueKey('tactile-home-difficulty'))),
          'gem': gem,
          'scissors': r(find.byWidgetPredicate((w) => w.runtimeType.toString() == '_LongPressGlowIcon').first),
          'play': r(find.byKey(const ValueKey('tactile-home-play'))),
          'versus': r(find.byKey(const ValueKey('tactile-home-versus'))),
          'arcade': r(find.byKey(const ValueKey('tactile-home-arcade'))),
          'trials': r(find.byKey(const ValueKey('tactile-home-trials'))),
          'unlocks': r(find.byKey(const ValueKey('tactile-home-unlocks'))),
          'howto': r(find.text('How to Play')),
          'card0': r(find.byKey(const ValueKey('tactile-home-card-0'))),
          'card1': r(find.byKey(const ValueKey('tactile-home-card-1'))),
          'card2': r(find.byKey(const ValueKey('tactile-home-card-2'))),
        };
        final screen = Offset.zero & phone.size;
        final keys = rects.keys.toList();
        for (var i = 0; i < keys.length; i++) {
          expect(screen.contains(rects[keys[i]]!.topLeft) && screen.contains(rects[keys[i]]!.bottomRight - const Offset(0.01, 0.01)),
              isTrue, reason: '${keys[i]} on screen');
          for (var j = i + 1; j < keys.length; j++) {
            // The fan is rotated, so the three cards may overlap each other slightly.
            if (keys[i].startsWith('card') && keys[j].startsWith('card')) continue;
            expect(rects[keys[i]]!.overlaps(rects[keys[j]]!), isFalse,
                reason: '${keys[i]} ${rects[keys[i]]} overlaps ${keys[j]} ${rects[keys[j]]}');
          }
        }
        // Buttons keep the mock sizes; only the gem/spacing give way.
        expect(rects['play']!.height, closeTo(84, 0.5));
        expect(rects['versus']!.height, closeTo(60, 0.5));
        expect(rects['difficulty']!.height, rects['gear']!.height);
        expect(rects['difficulty']!.top, closeTo(rects['gear']!.top, 0.5));
        // Gem keeps its aspect (228 x 242 art) and is wordmark-sized when there is room.
        expect(gem.width / gem.height, closeTo(kTactileGemWidgetAspect, 0.01));
        if (phone.size.height > 800) {
          expect(gem.height, closeTo(kTactileHomeGemMaxHeight + kTactileGemDepthAt176, 0.5));
        } else {
          // The Trials/Unlocks row takes a button of height on short phones.
          // The gem gives up that space; the rect still includes its drop.
          expect(gem.height, greaterThanOrEqualTo(96));
        }
        // ignore: avoid_print
        print('${phone.name}: gem ${gem.size}');
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 2));
      });
    }

    final homeHeroKey = GlobalKey<TactileHomeHeroState>();

    Future<void> pumpHero(WidgetTester tester, {List<String>? values, Size size = const Size(400, 700)}) async {
      TactileHomeHero.debugInitialValues = values;
      tester.view.physicalSize = size * 2;
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: size.width,
            height: size.height,
            child: Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: (e) => homeHeroKey.currentState?.onFanPointerDown(e),
              onPointerMove: (e) => homeHeroKey.currentState?.onFanPointerMove(e),
              onPointerUp: (e) => homeHeroKey.currentState?.onFanPointerEnd(e),
              onPointerCancel: (e) => homeHeroKey.currentState?.onFanPointerEnd(e),
              child: Column(
                children: [
                  Expanded(child: TactileHomeHero(key: homeHeroKey, isMobile: true)),
                ],
              ),
            ),
          ),
        ),
      ));
      await tester.pump();
    }

    test('pickTactileHomeValues and nextTactileHomeValue stay unique', () {
      for (var seed = 0; seed < 40; seed++) {
        final rng = Random(seed);
        final trip = pickTactileHomeValues(rng);
        expect(trip.toSet().length, 3, reason: 'seed $seed $trip');
        expect(trip.every(kTactileHomeDeck.contains), isTrue);
        final next = nextTactileHomeValue(rng, previous: trip[0], taken: {trip[1], trip[2]});
        expect({trip[1], trip[2]}.contains(next), isFalse);
        expect(next, isNot(trip[0]));
      }
    });

    testWidgets('home shows 3 distinct cards; tap flips to the back, then a new unique face', (tester) async {
      await pumpHero(tester, values: ['7', '10', 'a']);
      final faces = tester.widgetList<TactileCardFace>(find.byType(TactileCardFace)).map((f) => f.value).toList();
      expect(faces, ['7', '10', 'a']);
      expect(faces.toSet().length, 3);
      expect(find.byType(TactileCardBack), findsNothing);

      Future<void> flip() async {
        await tester.tap(find.byKey(const ValueKey('tactile-home-card-0')));
        await tester.pump();
        await tester.pump(kTactileHomeFlipDuration);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pump();
      }

      await flip();
      expect(find.descendant(of: find.byKey(const ValueKey('tactile-home-card-0')), matching: find.byType(TactileCardBack)),
          findsOneWidget);
      expect(find.descendant(of: find.byKey(const ValueKey('tactile-home-card-0')), matching: find.byType(TactileCardFace)),
          findsNothing);
      final still = tester.widgetList<TactileCardFace>(find.byType(TactileCardFace)).map((f) => f.value).toSet();
      expect(still, {'10', 'a'});

      await flip();
      expect(find.byType(TactileCardBack), findsNothing);
      final after = tester.widgetList<TactileCardFace>(find.byType(TactileCardFace)).map((f) => f.value).toList();
      expect(after.length, 3);
      expect(after.toSet().length, 3);
      expect(after[0], isNot('7'));
      expect(after[0], isNot('10'));
      expect(after[0], isNot('a'));
      expect(after.sublist(1), ['10', 'a']);
    });

    testWidgets('swiping across the home fan flips every card the finger crosses', (tester) async {
      await pumpHero(tester, values: ['7', '10', 'a']);
      final left = tester.getCenter(find.byKey(const ValueKey('tactile-home-card-0')));
      final right = tester.getCenter(find.byKey(const ValueKey('tactile-home-card-2')));
      // Begin well left of the fan — swipe does not need to start on a card.
      final start = Offset(left.dx - 80, left.dy);
      final gesture = await tester.startGesture(start);
      for (final t in [0.15, 0.35, 0.55, 0.75, 1.0]) {
        await gesture.moveTo(Offset.lerp(start, Offset(right.dx + 40, right.dy), t)!);
        await tester.pump();
      }
      await gesture.up();
      await tester.pump();
      await tester.pump(kTactileHomeFlipDuration);
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(TactileCardBack), findsNWidgets(3));
      expect(find.byType(TactileCardFace), findsNothing);
    });

    testWidgets('swiping back across the home fan flips cards again without lifting', (tester) async {
      await pumpHero(tester, values: ['7', '10', 'a']);
      final left = tester.getCenter(find.byKey(const ValueKey('tactile-home-card-0')));
      final mid = tester.getCenter(find.byKey(const ValueKey('tactile-home-card-1')));
      final right = tester.getCenter(find.byKey(const ValueKey('tactile-home-card-2')));
      final start = Offset(left.dx - 40, left.dy);
      final gesture = await tester.startGesture(start);
      for (final t in [0.2, 0.4, 0.6, 0.8, 1.0]) {
        await gesture.moveTo(Offset.lerp(start, Offset(right.dx + 20, right.dy), t)!);
        await tester.pump();
      }
      await tester.pump(kTactileHomeFlipDuration);
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(TactileCardBack), findsNWidgets(3));

      // Same gesture, reverse across the fan: faces come back.
      for (final t in [0.25, 0.5, 0.75, 1.0]) {
        await gesture.moveTo(Offset.lerp(Offset(right.dx + 20, right.dy), left, t)!);
        await tester.pump();
        await tester.pump(kTactileHomeFlipDuration);
      }
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(TactileCardFace), findsWidgets);
      expect(
        find.descendant(of: find.byKey(const ValueKey('tactile-home-card-0')), matching: find.byType(TactileCardFace)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: find.byKey(const ValueKey('tactile-home-card-1')), matching: find.byType(TactileCardFace)),
        findsOneWidget,
      );
      // Mid used only to keep positions stable if layout shifts.
      expect(mid.dx, greaterThan(left.dx));
    });
    testWidgets('crossing one card mid-swipe flips that card only', (tester) async {
      await pumpHero(tester, values: ['7', '10', 'a']);
      final mid = tester.getCenter(find.byKey(const ValueKey('tactile-home-card-1')));
      final gesture = await tester.startGesture(Offset(mid.dx, mid.dy - 120));
      await gesture.moveBy(const Offset(0, kTactileHomeSwipeSlop + 1));
      await tester.pump();
      await gesture.moveTo(mid);
      await tester.pump();
      await gesture.up();
      await tester.pump();
      await tester.pump(kTactileHomeFlipDuration);
      await tester.pump(const Duration(milliseconds: 50));
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('tactile-home-card-1')),
          matching: find.byType(TactileCardBack),
        ),
        findsOneWidget,
      );
      expect(find.byType(TactileCardBack), findsOneWidget);
      expect(
        tester.widgetList<TactileCardFace>(find.byType(TactileCardFace)).map((f) => f.value).toSet(),
        {'7', 'a'},
      );
    });

    testWidgets('long-press on the scissors still starts Arcade', (tester) async {
      await pumpHome(tester);
      await tester.longPress(find
          .byWidgetPredicate((w) => w.runtimeType.toString() == '_LongPressGlowIcon')
          .first);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 500));
      expect(arcadeDisplay, findsOneWidget);
      await tearDownApp(tester);
    });

    test('tutorial step-4 hint colours are readable on the cream bubble', () {
      expect(contrast(TactilePalette.ink, TactilePalette.cream), greaterThan(7.0));
      expect(contrast(TactilePalette.hintBlue, TactilePalette.cream), greaterThan(4.5));
      // The old white pulse was invisible on cream.
      expect(contrast(Colors.white, TactilePalette.cream), lessThan(1.5));
    });
  });
}
