import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:convert';
import 'dart:math';
import 'dart:async';
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'card_widget.dart';
import 'visual_theme.dart';
import 'tactile/tactile_cards.dart';
import 'tactile/tactile_motion.dart';
import 'tactile/tactile_palette.dart';
import 'tactile/tactile_sky.dart';
import 'tactile/tactile_widgets.dart';
import 'trials.dart';
import 'menu_sound.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../firebase_options.dart';
import '../multiplayer/quick_match.dart';
import '../tutorial/tutorial_data.dart';

enum _SettingsPane { main, stats, gallery }

class GameScreen extends StatefulWidget {
  const GameScreen({super.key});

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> with TickerProviderStateMixin {
  late List<String> fullDeck;
  late List<String> playerDeck;
  late List<String> opponentDeck;
  late List<String> playerHand;
  late List<String> opponentHand;
  late List<String> opponentActualHand; // Store real opponent cards locally
  late List<String> playerPrizeCards;
  late List<String> opponentPrizeCards;
  late List<String> playerDrawPile;
  late List<String> opponentDrawPile;
  late List<String>
      opponentActualDrawPile; // Store real opponent draw pile locally
  List<String> field = [];
  List<String> activityLog = [];
  Set<String> processedTimeoutPenalties = <String>{};

String selectedCardback = 'cardback'; // Current cardback asset name
List<String> availableCardbacks = ['cardback']; // List of unlocked cardbacks
  String cardbackChoice = 'Diamond'; // UI choice for dropdown (Diamond|Opal)

// Firebase multiplayer variables
  String gameMode = 'ai'; // 'ai', 'human', 'arcade', 'trials', or 'tutorial'
  TrialSpec? _trial;
  /// Second simultaneous trial (dedicated 2X mode, or every 5th streak round).
  TrialSpec? _trialB;
  /// Third simultaneous trial (2X mode every-5th milestone: three at once).
  TrialSpec? _trialC;
  /// Home Trials button is in 2X mode (swipe right to enable).
  bool _doubledTrialsMode = force2xTrialTriplePlaytest;
  late final AnimationController _trials2xShakeController;
  /// Home Arcade button is in 3X mode (swipe right to enable).
  bool _tripledArcadeMode = false;
  late final AnimationController _arcade3xShakeController;
  /// Per-card 3X Arcade tags, parallel to [playerHand] / [opponentActualHand].
  List<Set<ArcadeGimmick>> playerArcadeGimmicks = [];
  List<Set<ArcadeGimmick>> opponentArcadeGimmicks = [];
  int trialsStreak = 0;
  int trialWins = 0;
  int trialBestStreak = 0;
  bool showUnlocks = false;
  /// Versus Mode's Lucky Mode checkbox. Off by default; does nothing yet.
  bool luckyMode = false;

  /// The room being played is in Lucky Mode (decided by whoever created it).
  bool roomLucky = false;

  /// Lucky Mode's two effects for the current game (distinct kinds).
  List<LuckyEffect> luckyEffects = const [];

  String? get luckyCharmed => luckyCardOf(luckyEffects, LuckyEffectKind.charmed);
  String? get luckyHexed => luckyCardOf(luckyEffects, LuckyEffectKind.hexed);
  String? get luckyChaotic => luckyCardOf(luckyEffects, LuckyEffectKind.chaotic);
  String? get luckyBinary => luckyCardOf(luckyEffects, LuckyEffectKind.binary);
  String? get luckyRushed => luckyCardOf(luckyEffects, LuckyEffectKind.rushed);
  String? get luckyWinged => luckyCardOf(luckyEffects, LuckyEffectKind.winged);

  /// Tag appended to the next move sent to Firebase ("Hexed!" or "Charmed!").
  String? _luckyTag;

  /// Prize cards to take off the opponent with the next move sent (Hexed).
  int _pendingOpponentPrizePenalty = 0;

  /// Activity-log length already checked for an opponent Hexed play.
  int _luckyAckedLogLength = -1;

  /// Prize cards each side starts with in a multiplayer game.
  int get _multiplayerStocks => roomLucky ? kLuckyStocks : 3;

  List<TrialSpec> get _activeTrials => [
        if (_trial != null) _trial!,
        if (_trialB != null) _trialB!,
        if (_trialC != null) _trialC!,
      ];

  TrialSpec? _trialWhere(bool Function(TrialSpec) test) {
    for (final spec in _activeTrials) {
      if (test(spec)) return spec;
    }
    return null;
  }

  /// The cursed card right now: the Hexed trial's card, or Lucky Mode's.
  String? get _activeHexedRank {
    if (gameMode == 'trials') {
      for (final spec in _activeTrials) {
        final rank = hexedRank(spec);
        if (rank != null) return rank;
      }
      return null;
    }
    return gameMode == 'human' && roomLucky ? luckyHexed : null;
  }

  /// The blessed card right now: the Charmed trial's card, or Lucky Mode's.
  String? get _activeCharmedRank {
    if (gameMode == 'trials') {
      for (final spec in _activeTrials) {
        final rank = charmedRank(spec);
        if (rank != null) return rank;
      }
      return null;
    }
    return gameMode == 'human' && roomLucky ? luckyCharmed : null;
  }

  /// The oscillating card right now: Chaotic trial, or Lucky Mode's chaotic.
  String? get _activeChaoticRank {
    if (gameMode == 'trials') {
      for (final spec in _activeTrials) {
        final rank = chaoticRank(spec);
        if (rank != null) return rank;
      }
      return null;
    }
    return gameMode == 'human' && roomLucky ? luckyChaotic : null;
  }

  /// The rushed card right now: single-card Rushed trial, or Lucky Mode's.
  String? get _activeRushedRank {
    if (gameMode == 'trials') {
      for (final spec in _activeTrials) {
        final rank = rushedRank(spec);
        if (rank != null) return rank;
      }
      return null;
    }
    return gameMode == 'human' && roomLucky ? luckyRushed : null;
  }

  /// True when Rushed Odds is the active trial (every odd card is rushed).
  bool get _rushedOddsActive =>
      gameMode == 'trials' && _activeTrials.any(isRushedOddsTrial);

  /// The winged card right now: single-card Winged trial, or Lucky Mode's.
  String? get _activeWingedRank {
    if (gameMode == 'trials') {
      for (final spec in _activeTrials) {
        final rank = wingedRank(spec);
        if (rank != null) return rank;
      }
      return null;
    }
    return gameMode == 'human' && roomLucky ? luckyWinged : null;
  }

  /// True when Winged Evens is the active trial (every even card is winged).
  bool get _wingedEvensActive =>
      gameMode == 'trials' && _activeTrials.any(isWingedEvensTrial);

  bool _cardIsRushed(String card) {
    if (_rushedOddsActive) return cardMatchesOddParity(card);
    return cardMatchesTrialRank(card, _activeRushedRank);
  }

  bool _cardIsWinged(String card) {
    if (_wingedEvensActive) return cardMatchesEvenParity(card);
    return cardMatchesTrialRank(card, _activeWingedRank);
  }

  bool _handIndexIsWinged(int index, {required bool forPlayer}) {
    if (_tripledArcadeMode && gameMode == 'arcade') {
      final tags =
          forPlayer ? _playerArcadeTagsAt(index) : _opponentArcadeTagsAt(index);
      if (tags.contains(ArcadeGimmick.winged)) return true;
    }
    final hand = forPlayer ? playerHand : opponentActualHand;
    if (index < 0 || index >= hand.length) return false;
    return _cardIsWinged(hand[index]);
  }

  bool _handHasRushed(List<String> hand) => hand.any(_cardIsRushed);

  Color get _playSelectionBorder => GameVisuals.selectedCardBorder;

  Color get _playSelectionGlow => GameVisuals.selectedCardGlow;

  Color get _playSelectionRowBorder => GameVisuals.selectionRowBorder;

  Color get _playModifierSelectedBorder => GameVisuals.modifierSelectedBorder;

  void _clearActiveModifierSelection() {
    activePlayerModifier = null;
    activePlayerModifierIndex = null;
    activePlayerModifiers = [];
    activePlayerModifierIndices = [];
    showModifierSelection = false;
  }

  List<String> _selectedPlayModifiers() {
    if (activePlayerModifier != null) return [activePlayerModifier!];
    return const [];
  }

  String? _selectedPlayModifierLabel() {
    final mods = _selectedPlayModifiers();
    if (mods.isEmpty) return null;
    return mods.join('+');
  }

  void _markModifierSlotUsed(int index) {
    if (index < 0 || index >= playerAvailableModifiers.length) return;
    final modifier = playerAvailableModifiers[index];
    if (_isChargedTrialMod(modifier)) {
      if (_trialModRemaining > 0) {
        _trialModRemaining--;
        _trialModUsedThisTurn = true;
      }
      playerModifiers[modifier] = _trialModRemaining <= 0;
    } else {
      playerModifiers[modifier] = true;
    }
  }

  void _markAppliedPlayModifiers() {
    if (activePlayerModifier != null) {
      _markModifierUsed(activePlayerModifier!);
    }
  }

  bool _modifierSlotSelected(int index) =>
      activePlayerModifierIndex == index;

  /// If the player just gained a rushed card mid-turn, snap the clock to 2s.
  void _clampTimerForRushedHand() {
    if (!isPlayerTurn || _trialsUseSharedClock || gameOver) return;
    if (!_handHasRushed(playerHand)) return;
    if (timerSeconds > 2) {
      setState(() => timerSeconds = 2);
    }
  }
  String unlocksTab = 'cardbacks';
  Set<String> unlockedInversions = {};
  String? equippedCard;
  String? equippedMod;
  bool _trialsBriefing = false;
  bool _trialScoredWithMod = false;
  bool _trialFinalPlayOk = false;
  bool _trialModUsedThisTurn = false;
  /// Copycat may fire only once per player turn.
  bool _copycatUsedThisTurn = false;
  /// Shield may attach to a play only once per player turn.
  bool _shieldUsedThisTurn = false;
  /// After a Shield play, the opponent's next point is blocked once.
  bool _shieldBlocksOpponentPoint = false;
  int _trialModRemaining = 0;
  bool _trialEquipPending = false;
  /// Latched when [loadTrial] runs: this run started a previously completed trial.
  bool _trialWasCompleted = false;
  /// First-clear Victory: pill snaps to seafoam and gets a tiny shake.
  bool _trialFirstClearFill = false;
  late final AnimationController _trialFirstClearShakeController;
  bool get _againstAi => gameMode == 'ai' || gameMode == 'trials';
  bool showRoomSelection = false;
  bool showCreateRoom = false;
  bool showJoinRoom = false;
  bool isSearchingForGame = false; // Quick match state
  int _quickMatchEpoch = 0; // Bumps on each search or cancel so a stale attempt cannot start a match
  String? roomCode;
  String? playerId;
  String? opponentId;
  List<String> playedCards = [];
  bool isHost = false;
  bool waitingForOpponent = false;
  bool _isUpdatingFirebase = false;
  String connectionStatus = '';
  StreamSubscription<DatabaseEvent>? gameSubscription;
  StreamSubscription<DatabaseEvent>? quickMatchSubscription; // For monitoring quick match
  final TextEditingController roomCodeController = TextEditingController();
  int? lastKnownOpponentHandSize;
  int? lastKnownOpponentDrawPileSize;
  List<String> backgrounds = List<String>.of(GameVisuals.playmats);
  int currentBackgroundIndex = GameVisuals.debugInitialPlaymatIndex ?? 0;
  Set<String> enabledPlaymats = {};
  Set<String> unlockedPlaymats = {};
  bool _playmatProgressReady = false;
  int perfectSharpStreak = 0;
  int multiplayerWins = 0;
  int multiplayerLosses = 0;
  Set<String> completedTrials = {};
  Map<String, int> trialWinCounts = {};
  bool isTransitioning = false;

  int aiDifficulty = 1; // 1 = Easy, 2 = Medium, 3 = Hard
  int defaultAiDifficulty = 1; // Default difficulty preference (1 = Dull, 2 = Keen, 3 = Sharp)
  int winStreak = 0;
  int highScore = 0;
  int totalWins = 0;
  bool unlockedOpal = false;
  bool unlockedOnyx = false;
  bool unlockedAmber = false;
  bool unlockedAmethyst = false;
  bool unlockedSapphire = false;
  bool unlockedEmerald = false;
  bool unlockedRuby = false;
  bool unlockedAmetrine = false;

  bool cardbackUnlocked(String name) {
    switch (name) {
      case 'Onyx':
        return unlockedOnyx;
      case 'Amber':
        return unlockedAmber;
      case 'Amethyst':
        return unlockedAmethyst;
      case 'Opal':
        return unlockedOpal;
      case 'Sapphire':
        return unlockedSapphire;
      case 'Emerald':
        return unlockedEmerald;
      case 'Ruby':
        return unlockedRuby;
      case 'Ametrine':
        return unlockedAmetrine;
      default:
        return true;
    }
  }

  // Map of playerId -> cardback asset (for multiplayer to show opponent's selection)
  Map<String, String> playerCardbackAssets = {};
  // Map of playerId -> display name (for multiplayer to show opponent's name)
  Map<String, String> playerNames = {};
  // Map of playerId -> equipped card inversion (for example 'card:q').
  Map<String, String> playerEquippedCards = {};
  String aiOpponentCardbackAsset = CardWidget.defaultCardBackAsset;


  bool isPlayerTurn = true;
  bool gameOver = false;
  bool _showInitialOverlay = true;
  bool get showInitialOverlay => _showInitialOverlay;
  set showInitialOverlay(bool value) {
    _showInitialOverlay = value;
    // Going back to the menu must never leave the deal sound playing.
    if (value) _stopDealSound();
  }
  int _gameSessionId = 0; // Increments when a new game starts, used for prize card animations
  bool _showPrizeWinShine = false; // Triggers shine animation when player wins prize
  bool _showOpponentWinShine = false; // Triggers dark shine when opponent wins prize
  bool _showCardSplash = false;
  bool showRules = false;
  bool _waitingForRematch = false;
  bool _aceDialogOpen = false;
  bool _isOpponentTurnRunning = false;
  /// Bumped whenever a match is dealt so delayed AI turns from the prior game no-op.
  int _opponentTurnEpoch = 0;
  bool showSettings = false;
  /// Which Settings sub-page is open. Reset whenever Settings closes.
  _SettingsPane _settingsPane = _SettingsPane.main;
  bool volumeEnabled = true;
  bool _hasEverConnected = false; // True once game has started with 2 players
  bool _isIntentionallyLeaving = false; // True when user deliberately cancels/leaves
  bool _isCreatingQuickMatchRoom = false; // True while host is writing room so listener ignores initial null
  bool _isInitializingRematch = false; // True while host is initializing rematch to prevent double-processing
  bool _isInitializingNewGame = false; // True while host is starting game when second player joins (prevents double-call)

  // Multiplayer win streaks - tracks consecutive wins per player for timer reduction
  Map<String, int> multiplayerWinStreaks = {};
  // Games won in this room during the session (rematches included); room `matchWins` in Firebase
  Map<String, int> multiplayerMatchWins = {};

  // Arcade Mode state variables
  int arcadeScore = 0; // Current score in points
  int arcadeHighScore = 0; // Highest score achieved (persisted)
  String? arcadePlayerNickname; // Saved nickname for leaderboard
  bool _showNicknameDialogForHighScore = false; // Delay game over until nickname submitted
  bool showLeaderboard = false;
  List<Map<String, dynamic>>? _leaderboardEntries;
  int arcadeHighestStreak = 0; // Highest streak in current run
  int arcadeValidPlaysCount = 0; // Total valid plays made in current run
  int arcadeSurvivalTime = 0; // Seconds survived (wall-clock, not rushed ticks)
  int _arcadeSurvivalMs = 0;
  int consecutivePlayerWins = 0; // Streak for player valid plays
  int consecutiveOpponentWins = 0; // Streak for opponent valid plays
  bool hasShuffledThisTurn = false; // One shuffle allowed per turn
  int arcadeStartingTime = 20; // Starting timer for arcade mode
  /// Non-scoring plays made while the clock was stuck at 1s. Three ends the run.
  int _arcadeOneSecondMissStreak = 0;

  // Track valid plays by player in current match
  int playerValidPlaysCount = 0;

  // Floating text animation for timer changes
  late AnimationController _floatingTextController;
  late Animation<double> _floatingTextScale;
  late Animation<double> _floatingTextOpacity;
  String _floatingTextValue = '';
  bool _showFloatingText = false;

  // Score shake animation for arcade mode
  late AnimationController _scoreShakeController;
  late Animation<double> _scoreShakeAnimation;

  // Mulligan shake animation
  late AnimationController _mulliganShakeController;
  late Animation<double> _mulliganShakeAnimation;
  bool _isMulliganAnimating = false;
  int? _shufflingCardIndex; // Track which card is being shuffled in arcade mode
  /// Bumps on each winged mulligan so a stale shake callback cannot latch state.
  int _wingedMulliganEpoch = 0;

  /// Slots that have already deal-flipped; remounts must not flip again.
  final Set<int> _modifierSlotsRevealed = {};

  String message = '';
  List<int> selectedIndices = [];
  List<String> selectedOps = [];
  int playerMaxHandSize = 2;
  Timer? turnTimer;
  Timer? _openingDealGate;
  int timerSeconds = 8;
  /// Last player-turn seconds used for Binary faces (frozen on opponent turn).
  int _binaryFaceSeconds = 8;
  /// Player-turn clock length when the turn started (climb offset baseline).
  int _playerTurnStartSeconds = 8;
  /// Chaotic trial: advances one face every 200ms during the player's turn.
  Timer? _chaoticTimer;
  int _chaoticTick = 0;
  int currentHandSize = 2;
  Map<String, int> playedCardCounts = {}; // Track all cards played
  List<String> gameHistory = []; // Complete sequence of plays
  Map<String, int> playerPlayPatterns =
      {}; // Track player's card usage patterns
  int totalCardsPlayed = 0;
  List<int?> fieldAceValueHistory = []; // Track ace values as cards are played
  List<bool> fieldPlayedByPlayer = []; // Parallel to [field]; opponent cards stay regular

  String? winner; // 'player', 'opponent', or null

  Map<String, bool> playerModifiers = {
    'mulligan': false,
    '2x': false,
    '+3': false,
    '-3': false,
    '-1': false,
    '+1': false,
    '+11': false,
    'draw1': false,
    '-0.5': false,
    'rewind': false,
  };

  Map<String, bool> opponentModifiers = {
    'mulligan': false,
    '2x': false,
    '+3': false,
    '-3': false,
    '-1': false,
    '+1': false,
    '+11': false,
    'draw1': false,
    '-0.5': false,
    'rewind': false,
  };

  String? activePlayerModifier; // Currently selected modifier for this turn
  /// Which slot is selected when several copies share a name (Shield, Score-with).
  int? activePlayerModifierIndex;
  /// Legacy multi-mod lists (kept cleared; unused by current Winged).
  List<String> activePlayerModifiers = [];
  List<int> activePlayerModifierIndices = [];
  bool showModifierSelection = false;

  List<String> playerAvailableModifiers = [];
  List<String> opponentAvailableModifiers = [];

// All possible modifiers (regular game mode - no +5)
  static const List<String> allModifiers = [
    'mulligan',
    '2x',
    '+3',
    '-3',
    '-1',
    '+1',
    '+11',
    'draw1',
    '-0.5',
    'rewind'
  ];

  // Arcade pool: regular mods plus +5/+1.5 and the exclusive Score-with mods.
  static const List<String> arcadeModifiers = [
    'mulligan',
    '2x',
    '+3',
    '+5',
    '+1.5',
    '-3',
    '-1',
    '+1',
    '+11',
    'draw1',
    '-0.5',
    'rewind',
    'copycat',
    'downscale',
    'upscale',
    '±4',
  ];

  String? appliedModifier;

  // Tutorial state (from 8xtutorial reference)
  bool isTutorialActive = false;
  int currentTutorialStep = 0;
  bool hasCompletedTutorial = false;
  bool _tutorialShowSkipButton = false;
  bool _tutorialStepTransitioning = false;
  int _tutorialTapSequence = 0;
  final GlobalKey _playerHandKey = GlobalKey();
  final GlobalKey _playerPrizeCardsKey = GlobalKey();
  final GlobalKey _operatorKey = GlobalKey();
  final GlobalKey<TactileHomeHeroState> _tactileHomeHeroKey = GlobalKey<TactileHomeHeroState>();
  final List<GlobalKey> _playerCardKeys = [];
  int? _swipingCardIndex;
  int? _swipingModifierIndex;
  int? _swipingOperatorIndex;
  double _swipeTiltAmount = 0.0;
  int _swipeDirection = 1; // 1 = up, -1 = down (for operator swipe-down)
  String? _swipeOperatorStartValue; // operator value when swipe started (for transition display)
  int? _swipingAceIndex; // index of ace being horizontally swiped
  double _swipeAceAmount = 0.0; // 0..1 for ace horizontal swipe animation
  int _swipeAceDirection = -1; // -1 = left (1), 1 = right (14)
  final Map<int, int> _aceValueFromHandSwipe = {}; // index -> 1 or 14 when player swiped ace in hand

  // Sanitize modifier keys for Firebase
  Map<String, String> _sanitizeModifierKey(String modifier) {
    final keyMapping = {
      '2x': 'twoTimes',
      '+3': 'plusThree',
      '+5': 'plusFive',
      '+1.5': 'plusOneHalf', // CRITICAL: Must sanitize - Firebase doesn't allow '.' in keys
      '-3': 'minusThree',
      '+1': 'plusOne',
      '-1': 'minusOne',
      '+11': 'plusEleven',
      '-0.5': 'minusHalf', // CRITICAL: Must sanitize - Firebase doesn't allow '.' in keys
      'draw1': 'drawOne',
      'rewind': 'rewind',
      'mulligan': 'mulligan',
      'copycat': 'copycat',
      'downscale': 'downscale',
      'upscale': 'upscale',
      '±4': 'plusMinusFour',
      '±0.5': 'plusMinusHalf',
      '±1': 'plusMinusOne',
      '±2': 'plusMinusTwo',
      'shield': 'shield',
    };

    return keyMapping;
  }

  String _sanitizeModifierForFirebase(String modifier) {
    final mapping = _sanitizeModifierKey(modifier);
    return mapping[modifier] ?? modifier;
  }

  String _unsanitizeModifierFromFirebase(String sanitizedModifier) {
    final mapping = _sanitizeModifierKey('');
    for (String key in mapping.keys) {
      if (mapping[key] == sanitizedModifier) {
        return key;
      }
    }
    return sanitizedModifier;
  }

  late final AudioPlayer _audioPlayer;
  late final AudioPlayer _tapAudioPlayer;
  late final AudioPlayer _gameOverAudioPlayer;
  late final AudioPlayer _oppWinAudioPlayer;

  // Initialize audio context and players so they inherit the configured audio context
  Future<void> _initAudioPlayers() async {
    await _configureAudioSession();

    // Create players after audio context is set so they don't request audio focus
    _audioPlayer = AudioPlayer();
    _tapAudioPlayer = AudioPlayer();
    _gameOverAudioPlayer = AudioPlayer();
    _oppWinAudioPlayer = AudioPlayer();

    try {
      // Prefer low-latency for tap sounds
      await _tapAudioPlayer.setPlayerMode(PlayerMode.lowLatency);
    } catch (e) {}

    try {
      // Avoid forcing a specific player mode for the main players to keep
      // compatibility with the installed audioplayers version.
      // The tap player uses low-latency mode above.
    } catch (e) {}

    // Apply current volume setting to newly created players
    _applyVolumeSetting();

    // Preload tap sound
    await _preloadTapSound();
  }

  /// Point-win, game-win/loss and opponent-point sounds play a touch quieter.
  static const double _resultSoundGain = 0.5;
  final Map<AudioPlayer, double> _playerGains = {};

  /// Plays [asset] on [player] at [gain] (still muted when volume is off).
  /// Players are shared between sounds, so the gain is set on every play.
  Future<void> _playScaled(AudioPlayer player, String asset, double gain) async {
    final target = volumeEnabled ? gain : 0.0;
    if (_playerGains[player] != target) {
      _playerGains[player] = target;
      await player.setVolume(target);
    }
    await player.play(AssetSource(asset));
  }

  void _applyVolumeSetting() {
    try {
      final vol = volumeEnabled ? 1.0 : 0.0;
      _playerGains.clear(); // the baseline below resets every player      _audioPlayer.setVolume(vol);
      _tapAudioPlayer.setVolume(vol);
      _gameOverAudioPlayer.setVolume(vol);
      _oppWinAudioPlayer.setVolume(vol);
      _dealPlayer?.setVolume(volumeEnabled ? _dealGain : 0.0);
      MenuSound.setEnabled(volumeEnabled);
    } catch (e) {}
  }

  Future<void> _loadVolumeSetting() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getBool('volumeEnabled');
      if (saved != null) {
        setState(() {
          volumeEnabled = saved;
        });
        _applyVolumeSetting();
      }
    } catch (e) {}
  }

  Future<void> _saveVolumeSetting() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('volumeEnabled', volumeEnabled);
    } catch (e) {}
  }

  Future<void> _loadLuckyMode() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getBool('luckyMode');
      if (saved != null && mounted) setState(() => luckyMode = saved);
    } catch (e) {}
  }

  Future<void> _saveLuckyMode() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('luckyMode', luckyMode);
    } catch (e) {}
  }

  Future<void> _loadDefaultDifficulty() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getInt('defaultAiDifficulty');
      if (saved != null) {
        setState(() {
          defaultAiDifficulty = saved;
        });
      }
    } catch (e) {}
  }

  Future<void> _saveDefaultDifficulty() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('defaultAiDifficulty', defaultAiDifficulty);
    } catch (e) {}
  }

  

  int? fieldAceValue;

  Color activityLogColor = const Color.fromARGB(245, 255, 255, 255);

Future<void> _loadUnlockedInversions() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList('unlockedInversions') ?? const <String>[];
    final owned = saved.toSet();
    final legacy = prefs.getString('equippedInversion');
    var card = prefs.getString('equippedCard') ?? (legacy != null && legacy.startsWith('card:') ? legacy : null);
    var mod = prefs.getString('equippedMod') ?? (legacy != null && legacy.startsWith('mod:') ? legacy : null);
    if (!owned.contains(card)) card = null;
    if (!owned.contains(mod)) mod = null;
    if (!mounted) return;
    setState(() {
      unlockedInversions = owned;
      equippedCard = card;
      equippedMod = mod;
      _syncInversionEquip();
    });
    _publishEquippedCard();
    _applyPlaytestUnlocksIfNeeded();
    _unlockPlaymatsIfNeeded();
  } catch (_) {}
}

/// TEMP: grant every unlockable while [kUnlockAllForPlaytest] is on.
void _applyPlaytestUnlocksIfNeeded() {
  if (!unlockAllForPlaytest || !mounted) return;
  setState(() {
    for (final rank in TrialSpec.uniqueCardRanks) {
      unlockedInversions.add('card:$rank');
    }
    for (final modifier in TrialSpec.unlockModifiers) {
      unlockedInversions.add('mod:$modifier');
    }
    unlockedOpal = true;
    unlockedOnyx = true;
    unlockedAmber = true;
    unlockedAmethyst = true;
    unlockedSapphire = true;
    unlockedEmerald = true;
    unlockedRuby = true;
    unlockedAmetrine = true;
    unlockedPlaymats.addAll(GameVisuals.playmatRecolors);
    enabledPlaymats.addAll(GameVisuals.playmatRecolors);
    completedTrials.addAll(kTrialCompletionIds);
  });
}

Future<void> _saveUnlockedInversions() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('unlockedInversions', unlockedInversions.toList());
  } catch (_) {}
}

void _syncInversionEquip() {
  InversionEquip.card = equippedCard;
  InversionEquip.mod = equippedMod;
}

void _toggleEquipped(String id) {
  if (!unlockedInversions.contains(id)) return;
  setState(() {
    if (id.startsWith('card:')) {
      equippedCard = equippedCard == id ? null : id;
    } else if (id.startsWith('mod:')) {
      equippedMod = equippedMod == id ? null : id;
    }
    _syncInversionEquip();
  });
  _saveEquippedInversion();
  if (id.startsWith('card:')) _publishEquippedCard();
}

Future<void> _saveEquippedInversion() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('equippedInversion');
    final card = equippedCard;
    final mod = equippedMod;
    if (card == null) {
      await prefs.remove('equippedCard');
    } else {
      await prefs.setString('equippedCard', card);
    }
    if (mod == null) {
      await prefs.remove('equippedMod');
    } else {
      await prefs.setString('equippedMod', mod);
    }
  } catch (_) {}
}

String? get _publishedEquippedCard {
  final id = equippedCard;
  if (id == null || !id.startsWith('card:')) return null;
  return id;
}

void _stampEquippedCard(Map<String, dynamic> pub) {
  pub['equippedCard'] = _publishedEquippedCard;
}

List<String> get _publishedEnabledPlaymats {
  final list = enabledPlaymats
      .where((asset) => unlockedPlaymats.contains(asset) && GameVisuals.playmatRecolors.contains(asset))
      .toList();
  list.sort();
  return list;
}

void _stampEnabledPlaymats(Map<String, dynamic> pub) {
  final list = _publishedEnabledPlaymats;
  // An empty list is dropped by the database, so clear the key instead.
  pub['enabledPlaymats'] = list.isEmpty ? null : list;
}

Future<void> _publishEnabledPlaymats() async {
  if (gameMode != 'human' || roomCode == null || playerId == null) return;
  try {
    final ref = FirebaseDatabase.instance.ref('rooms/$roomCode/playerSettings/$playerId');
    final pub = <String, dynamic>{};
    _stampEnabledPlaymats(pub);
    await ref.update(pub);
  } catch (_) {}
}

void _applySharedPlaymat(String? asset) {
  if (asset == null || asset.isEmpty) return;
  final current = (currentBackgroundIndex >= 0 && currentBackgroundIndex < backgrounds.length)
      ? backgrounds[currentBackgroundIndex]
      : null;
  if (current == asset) return;
  final shown = playmatShowing(asset);
  if (shown.backgrounds[shown.index] != asset && !GameVisuals.playmats.contains(asset)) return;
  backgrounds = shown.backgrounds;
  currentBackgroundIndex = shown.index;
}

Set<String> _recolorsFromSettings(dynamic settings) {
  if (settings is! Map) return {};
  final raw = settings['enabledPlaymats'];
  final values = raw is List ? raw : (raw is Map ? raw.values : const []);
  return {
    for (final item in values)
      if (item is String && GameVisuals.playmatRecolors.contains(item)) item,
  };
}

/// Originals plus every recolor either seated player has turned on. A missing
/// list means that player has none on. Someone who already left the room is
/// not included.
Future<Set<String>> _sharedMatchRecolors(DatabaseReference roomRef) async {
  final mine = _publishedEnabledPlaymats.toSet();
  final opponent = opponentId;
  if (opponent == null) return mine;
  final theirs = <String>{};
  for (var attempt = 0; attempt < 4; attempt++) {
    theirs.clear();
    var published = false;
    try {
      final snap = await roomRef.child('playerSettings').child(opponent).get();
      if (snap.exists && snap.value is Map) {
        published = true;
        theirs.addAll(_recolorsFromSettings(snap.value));
      }
    } catch (_) {}
    if (published || attempt == 3) break;
    await Future.delayed(const Duration(milliseconds: 120));
  }
  return {...mine, ...theirs};
}

Future<void> _publishEquippedCard() async {
  if (gameMode != 'human' || roomCode == null || playerId == null) return;
  try {
    final ref = FirebaseDatabase.instance.ref('rooms/$roomCode/playerSettings/$playerId');
    await ref.update({'equippedCard': _publishedEquippedCard});
  } catch (_) {}
}

String? _remoteEquippedCard(int index) {
  if (_playerPlayedFieldCard(index) || opponentId == null) return null;
  final id = playerEquippedCards[opponentId];
  if (id == null || !id.startsWith('card:')) return null;
  return id;
}

void _rememberTrialUnlock() {
  for (final spec in _activeTrials) {
    _rememberOneTrialUnlock(spec);
  }
}

void _rememberOneTrialUnlock(TrialSpec spec) {
  final completion = trialCompletionId(spec);
  if (completion != null) {
    completedTrials.add(completion);
    trialWinCounts[completion] = (trialWinCounts[completion] ?? 0) + 1;
  }
  final id = inversionIdForCompletedTrial(spec);
  if (id != null && !unlockedInversions.contains(id)) {
    unlockedInversions.add(id);
    _saveUnlockedInversions();
  }
}

Future<void> _loadHighScore() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      highScore = prefs.getInt('winStreakHighScore') ?? 0;
    });
  } catch (e) {
    highScore = 0;
  }
}

// Save high score to persistent storage
Future<void> _saveHighScore(int score) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('winStreakHighScore', score);
  } catch (e) {
  }
}

// Load total wins from persistent storage
Future<void> _loadTotalWins() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      totalWins = prefs.getInt('totalWinsSharp') ?? 0;
    });
    _unlockPlaymatsIfNeeded();
  } catch (e) {
    totalWins = 0;
  }
}

// Save total wins to persistent storage
Future<void> _saveTotalWins(int wins) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('totalWinsSharp', wins);
  } catch (e) {
  }
}

Future<void> _loadTrialStats() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      trialWins = prefs.getInt('trialWins') ?? 0;
      trialBestStreak = prefs.getInt('trialBestStreak') ?? 0;
    });
  } catch (e) {
    trialWins = 0;
    trialBestStreak = 0;
  }
}

Future<void> _saveTrialWins(int wins) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('trialWins', wins);
  } catch (e) {
  }
}

Future<void> _saveTrialBestStreak(int streak) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('trialBestStreak', streak);
  } catch (e) {
  }
}

// Load saved cardback choice from persistent storage
Future<void> _loadCardbackChoice() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final choice = prefs.getString('cardbackChoice') ?? 'Diamond';
    // Prefer a directly saved asset name if present so the exact asset is applied
    final savedAsset = prefs.getString('selectedCardbackAsset');
    setState(() {
      cardbackChoice = choice;
      final option = (savedAsset != null && savedAsset.isNotEmpty) ? cardbackForAsset(savedAsset) : cardbackForName(choice);
      cardbackChoice = option.name;
      selectedCardback = option.asset;
      CardWidget.defaultCardBackAsset = option.asset;
    });
  } catch (e) {
    // default stays as Diamond
    cardbackChoice = 'Diamond';
  }
}

// Ensure loaded cardback is allowed; fallback to Diamond if locked
void _ensureCardbackUnlocked() async {
  if (!cardbackUnlocked(cardbackChoice)) {
    setState(() {
      cardbackChoice = 'Diamond';
      selectedCardback = kCardbackOptions.first.asset;
      CardWidget.defaultCardBackAsset = kCardbackOptions.first.asset;
    });
    await _saveCardbackChoice();
  }
}

void _advancePlaymat() {
  final next = advancePlaymat(
    backgrounds: backgrounds,
    currentIndex: currentBackgroundIndex,
    enabledRecolors: enabledPlaymats.where(unlockedPlaymats.contains).toSet(),
    random: Random(),
  );
  backgrounds = next.backgrounds;
  currentBackgroundIndex = next.index;
}

void _togglePlaymat(String asset) {
  if (!unlockedPlaymats.contains(asset)) return;
  setState(() {
    if (!enabledPlaymats.add(asset)) enabledPlaymats.remove(asset);
  });
  _savePlaymatProgress();
  _publishEnabledPlaymats();
}

Future<void> _loadEnabledPlaymats() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList('enabledPlaymats') ?? const <String>[];
    final earned = prefs.getStringList('unlockedPlaymats') ?? const <String>[];
    if (!mounted) return;
    setState(() {
      enabledPlaymats = saved.where(GameVisuals.playmatRecolors.contains).toSet();
      unlockedPlaymats.addAll(earned.where(GameVisuals.playmatRecolors.contains));
      perfectSharpStreak = prefs.getInt('perfectSharpStreak') ?? perfectSharpStreak;
      multiplayerWins = prefs.getInt('multiplayerWins') ?? multiplayerWins;
      multiplayerLosses = prefs.getInt('multiplayerLosses') ?? multiplayerLosses;
      completedTrials.addAll(
        (prefs.getStringList('completedTrials') ?? const <String>[])
            .map(migrateTrialCompletionId),
      );
      final countsRaw = prefs.getString('trialWinCounts');
      if (countsRaw != null && countsRaw.isNotEmpty) {
        final decoded = jsonDecode(countsRaw);
        if (decoded is Map) {
          trialWinCounts = {
            for (final e in decoded.entries)
              migrateTrialCompletionId(e.key.toString()): (e.value as num).toInt(),
          };
        }
      }
      // Older installs only stored completion, not counts — treat as 1 win.
      for (final id in completedTrials) {
        trialWinCounts.putIfAbsent(id, () => 1);
      }
    });
  } catch (_) {
  } finally {
    _playmatProgressReady = true;
    if (mounted) {
      _applyPlaytestUnlocksIfNeeded();
      _unlockPlaymatsIfNeeded();
    }
  }
}

Future<void> _savePlaymatProgress() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('enabledPlaymats', enabledPlaymats.toList());
    await prefs.setStringList('unlockedPlaymats', unlockedPlaymats.toList());
    await prefs.setInt('perfectSharpStreak', perfectSharpStreak);
    await prefs.setInt('multiplayerWins', multiplayerWins);
    await prefs.setInt('multiplayerLosses', multiplayerLosses);
    await prefs.setStringList('completedTrials', completedTrials.toList());
    await prefs.setString('trialWinCounts', jsonEncode(trialWinCounts));
  } catch (_) {}
}

/// Playmats after the six gimmick-set unlocks (harder progression mats).
static const int kHardPlaymatOffset = 6;

/// How many of the unlocks required by the final playmat the player already owns.
int get _everyOtherUnlockProgress {
  var n = 0;
  if (unlockedOnyx) n++;
  if (unlockedAmber) n++;
  if (unlockedAmethyst) n++;
  if (unlockedOpal) n++;
  if (unlockedEmerald) n++;
  if (unlockedSapphire) n++;
  if (unlockedRuby) n++;
  if (unlockedAmetrine) n++;
  for (final rank in TrialSpec.uniqueCardRanks) {
    if (unlockedInversions.contains('card:$rank')) n++;
  }
  for (final modifier in TrialSpec.unlockModifiers) {
    if (unlockedInversions.contains('mod:$modifier')) n++;
  }
  // Every unlockable playmat except the final "every unlock" mat itself.
  for (var i = 0; i < GameVisuals.playmatRecolors.length - 1; i++) {
    if (unlockedPlaymats.contains(GameVisuals.playmatRecolors[i])) n++;
  }
  return n;
}

int get _everyOtherUnlockTotal =>
    8 +
    TrialSpec.uniqueCardRanks.length +
    TrialSpec.unlockModifiers.length +
    (GameVisuals.playmatRecolors.length - 1);

(String message, String emphasis) _gimmickPlaymatToast(String label, TrialKind kind) {
  final ids = gimmickTrialCompletionIds(kind);
  final n = completedTrials.intersection(ids).length.clamp(0, ids.length);
  final emphasis = 'every $label trial';
  return ('Complete $emphasis to unlock. ($n/${ids.length})', emphasis);
}

/// Locked-playmat toast copy, with live progress where it applies.
(String message, String emphasis) _playmatLockToast(int index) {
  switch (index) {
    case 0:
      return _gimmickPlaymatToast('Charmed', TrialKind.charmed);
    case 1:
      return _gimmickPlaymatToast('Hexed', TrialKind.hexed);
    case 2:
      return _gimmickPlaymatToast('Binary', TrialKind.binary);
    case 3:
      return _gimmickPlaymatToast('Chaotic', TrialKind.chaotic);
    case 4:
      return _gimmickPlaymatToast('Winged', TrialKind.winged);
    case 5:
      return _gimmickPlaymatToast('Rushed', TrialKind.rushed);
    case 6:
      const emphasis = '3 consecutive perfect Sharp games';
      return ('Win $emphasis to unlock.', emphasis);
    case 7:
      final n = totalWins.clamp(0, 100);
      const emphasis = '100 Sharp games';
      return ('Win $emphasis to unlock. ($n/100)', emphasis);
    case 8:
      final n = multiplayerWins.clamp(0, 100);
      const emphasis = '100 multiplayer games';
      return ('Win $emphasis to unlock. ($n/100)', emphasis);
    case 9:
      final total = kTrialCompletionIds.length;
      final n = completedTrials.intersection(kTrialCompletionIds).length.clamp(0, total);
      const emphasis = 'every trial';
      return ('Complete $emphasis to unlock. ($n/$total)', emphasis);
    case 10:
      final score = arcadeScore > arcadeHighScore ? arcadeScore : arcadeHighScore;
      final n = score.clamp(0, 5000);
      const emphasis = '5000';
      return ('Reach an Arcade score of $emphasis to unlock. ($n/5000)', emphasis);
    case 11:
      final n = _everyOtherUnlockProgress.clamp(0, _everyOtherUnlockTotal);
      const emphasis = 'every unlock';
      return ('Get $emphasis. ($n/$_everyOtherUnlockTotal)', emphasis);
    default:
      return ('Locked.', 'Locked');
  }
}

bool get _ownsEveryOtherUnlock {
  if (!unlockedOnyx ||
      !unlockedAmber ||
      !unlockedAmethyst ||
      !unlockedOpal ||
      !unlockedEmerald ||
      !unlockedSapphire ||
      !unlockedRuby ||
      !unlockedAmetrine) {
    return false;
  }
  for (final rank in TrialSpec.uniqueCardRanks) {
    if (!unlockedInversions.contains('card:$rank')) return false;
  }
  for (final modifier in TrialSpec.unlockModifiers) {
    if (!unlockedInversions.contains('mod:$modifier')) return false;
  }
  for (var i = 0; i < GameVisuals.playmatRecolors.length - 1; i++) {
    if (!unlockedPlaymats.contains(GameVisuals.playmatRecolors[i])) return false;
  }
  return true;
}

void _unlockPlaymatsIfNeeded() {
  // Other saves load in parallel. Wait until the earned mats are in memory
  // so a met condition does not toast an unlock the player already has.
  if (!_playmatProgressReady) return;
  final earned = <int>[];
  void earn(int index) {
    if (unlockedPlaymats.add(GameVisuals.playmatRecolors[index])) earned.add(index);
  }

  // Easier set: finish every trial in a card-gimmick family.
  if (completedEveryGimmickTrial(completedTrials, TrialKind.charmed)) earn(0);
  if (completedEveryGimmickTrial(completedTrials, TrialKind.hexed)) earn(1);
  if (completedEveryGimmickTrial(completedTrials, TrialKind.binary)) earn(2);
  if (completedEveryGimmickTrial(completedTrials, TrialKind.chaotic)) earn(3);
  if (completedEveryGimmickTrial(completedTrials, TrialKind.winged)) earn(4);
  if (completedEveryGimmickTrial(completedTrials, TrialKind.rushed)) earn(5);

  // Harder progression set (same conditions as before, shifted by 6).
  // A perfect Sharp win leaves the opponent on all 3 prizes.
  if (perfectSharpStreak >= 3) earn(kHardPlaymatOffset + 0);
  if (totalWins >= 100) earn(kHardPlaymatOffset + 1);
  if (multiplayerWins >= 100) earn(kHardPlaymatOffset + 2);
  if (completedTrials.containsAll(kTrialCompletionIds)) earn(kHardPlaymatOffset + 3);
  if (arcadeHighScore >= 5000 || arcadeScore >= 5000) earn(kHardPlaymatOffset + 4);
  if (_ownsEveryOtherUnlock) earn(kHardPlaymatOffset + 5);
  if (earned.isEmpty) return;
  _savePlaymatProgress();
  if (!mounted) return;
  setState(() {});
  _showUnlockToast('Unlocked playmat ${earned.last + 1}!');
}

void _showPlaymatLocked(int index) {
  if (!mounted) return;
  final copy = _playmatLockToast(index);
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(gameSnackBar(copy.$1, emphasis: copy.$2));
}

// Load unlocked cardbacks flags
Future<void> _loadUnlockedCardbacks() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      unlockedOpal = prefs.getBool('unlockedOpal') ?? false;
      unlockedOnyx = prefs.getBool('unlockedOnyx') ?? false;
      unlockedAmber = prefs.getBool('unlockedAmber') ?? false;
      unlockedAmethyst = prefs.getBool('unlockedAmethyst') ?? false;
      unlockedSapphire = prefs.getBool('unlockedSapphire') ?? false;
      unlockedEmerald = prefs.getBool('unlockedEmerald') ?? false;
      unlockedRuby = prefs.getBool('unlockedRuby') ?? false;
      unlockedAmetrine = prefs.getBool('unlockedAmetrine') ?? false;
    });
    _applyPlaytestUnlocksIfNeeded();
    _unlockPlaymatsIfNeeded();
  } catch (e) {
    unlockedOpal = false;
    unlockedOnyx = false;
    unlockedAmber = false;
    unlockedAmethyst = false;
    unlockedSapphire = false;
    unlockedEmerald = false;
    unlockedRuby = false;
    unlockedAmetrine = false;
    _applyPlaytestUnlocksIfNeeded();
  }
}

// Save unlocked cardbacks flags
Future<void> _saveUnlockedCardbacks() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('unlockedOpal', unlockedOpal);
    await prefs.setBool('unlockedOnyx', unlockedOnyx);
    await prefs.setBool('unlockedAmber', unlockedAmber);
    await prefs.setBool('unlockedAmethyst', unlockedAmethyst);
    await prefs.setBool('unlockedSapphire', unlockedSapphire);
    await prefs.setBool('unlockedEmerald', unlockedEmerald);
    await prefs.setBool('unlockedRuby', unlockedRuby);
    await prefs.setBool('unlockedAmetrine', unlockedAmetrine);
  } catch (e) {}
}

// Check and unlock cardbacks based on high score thresholds
void _unlockCardbacksIfNeeded() {
  // Remember previous unlock state so we can detect newly unlocked items
  final wasOpal = unlockedOpal;
  final wasAmethyst = unlockedAmethyst;
  final wasAmber = unlockedAmber;
  final wasOnyx = unlockedOnyx;

  bool changed = false;
  // Update flags inside setState so the UI reflects unlocks immediately
  setState(() {
    if (!unlockedAmethyst && highScore >= 7) {
      unlockedAmethyst = true;
      changed = true;
    }
    if (!unlockedAmber && highScore >= 5) {
      unlockedAmber = true;
      changed = true;
    }
    if (!unlockedOnyx && highScore >= 3) {
      unlockedOnyx = true;
      changed = true;
    }
    if (!unlockedOpal && highScore >= 10) {
      unlockedOpal = true;
      changed = true;
    }
  });

  if (changed) {
    _saveUnlockedCardbacks();
    if (mounted) {
      // Show only the highest-priority newly unlocked cardback's snackbar.
      // Priority: Opal (10) > Amethyst (7) > Amber (5) > Onyx (3)
      String? name;
      if (!wasOpal && unlockedOpal) {
        name = 'Opal';
      } else if (!wasAmethyst && unlockedAmethyst) {
        name = 'Amethyst';
      } else if (!wasAmber && unlockedAmber) {
        name = 'Amber';
      } else if (!wasOnyx && unlockedOnyx) {
        name = 'Onyx';
      }
      if (name != null) _showUnlockToast('Unlocked $name cardback!');
    }
  }
  _unlockPlaymatsIfNeeded();
}

/// Unlocks the Trials cardbacks once the live Trials streak reaches them.
/// The streak itself is not saved. The unlock flags are.
void _unlockTrialCardbacks() {
  final wasAmetrine = unlockedAmetrine;
  final wasRuby = unlockedRuby;
  final wasEmerald = unlockedEmerald;
  final wasSapphire = unlockedSapphire;

  var changed = false;
  setState(() {
    if (!unlockedAmetrine && trialsStreak >= 10) {
      unlockedAmetrine = true;
      changed = true;
    }
    if (!unlockedRuby && trialsStreak >= 7) {
      unlockedRuby = true;
      changed = true;
    }
    if (!unlockedSapphire && trialsStreak >= 5) {
      unlockedSapphire = true;
      changed = true;
    }
    if (!unlockedEmerald && trialsStreak >= 3) {
      unlockedEmerald = true;
      changed = true;
    }
  });

  if (!changed) return;
  _saveUnlockedCardbacks();
  if (!mounted) return;
  String? name;
  if (!wasAmetrine && unlockedAmetrine) {
    name = 'Ametrine';
  } else if (!wasRuby && unlockedRuby) {
    name = 'Ruby';
  } else if (!wasSapphire && unlockedSapphire) {
    name = 'Sapphire';
  } else if (!wasEmerald && unlockedEmerald) {
    name = 'Emerald';
  }
  if (name != null) _showUnlockToast('Unlocked $name cardback!');
  _unlockPlaymatsIfNeeded();
}

void _showUnlockToast(String message) {
  if (!mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    gameSnackBar(
      message,
      leading: GameVisuals.isTactile
          ? const SizedBox(
              height: 26,
              child: AspectRatio(
                aspectRatio: kTactileGemWidgetAspect,
                child: TactilePixelGem(),
              ),
            )
          : null,
    ),
  );
}

// Save cardback choice to persistent storage
Future<void> _saveCardbackChoice() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('cardbackChoice', cardbackChoice);
    // Also persist the selected asset so the exact cardback is applied on load
    await prefs.setString('selectedCardbackAsset', CardWidget.defaultCardBackAsset);
    // If in human multiplayer, publish our selected cardback asset so opponents can see it
    if (gameMode == 'human' && roomCode != null && playerId != null) {
      try {
        final ref = FirebaseDatabase.instance.ref('rooms/$roomCode/playerSettings/$playerId');
        print('DEBUG: Writing cardback to Firebase -> room: $roomCode player: $playerId asset: ${CardWidget.defaultCardBackAsset} choice: $cardbackChoice');
        final updates = <String, dynamic>{
          'cardbackAsset': CardWidget.defaultCardBackAsset,
          'choice': cardbackChoice,
        };
        _stampEquippedCard(updates);
        _stampEnabledPlaymats(updates);
        final nick = arcadePlayerNickname?.trim() ?? '';
        if (nick.isNotEmpty) {
          updates['playerName'] = nick.substring(0, nick.length.clamp(0, 6));
        }
        await ref.update(updates);
      } catch (e) {
        print('DEBUG: Failed writing cardback to Firebase: $e');
      }
    }

    // Immediately update local AI/opponent visuals so overlays reflect the
    // newly selected cardback without requiring a restart or game reset.
    try {
      if (mounted) {
        setState(() {
          if (_againstAi && aiDifficulty == 3) {
            // For Sharp AI, match the player's cardback until 2 consecutive wins.
            if (winStreak < 2) {
              aiOpponentCardbackAsset = CardWidget.defaultCardBackAsset;
            } else {
              final projected = winStreak + 1;
              if (projected >= 10) {
                aiOpponentCardbackAsset = 'assets/images/cardback5.png';
              } else if (projected >= 7) {
                aiOpponentCardbackAsset = 'assets/images/cardback4.png';
              } else if (projected >= 5) {
                aiOpponentCardbackAsset = 'assets/images/cardback3.png';
              } else if (projected >= 3) {
                aiOpponentCardbackAsset = 'assets/images/cardback2.png';
              } else {
                aiOpponentCardbackAsset = CardWidget.defaultCardBackAsset;
              }
            }
          } else {
            // In other modes, reflect the player's current selection locally.
            aiOpponentCardbackAsset = CardWidget.defaultCardBackAsset;
          }
        });
      }
    } catch (e) {
      print('DEBUG: Failed to update local opponent cardback: $e');
    }
  } catch (e) {
    print('DEBUG: _saveCardbackChoice error: $e');
  }
}

// Check and update high score if current streak is higher
void _checkAndUpdateHighScore() {
  if (winStreak > highScore) {
    setState(() {
      highScore = winStreak;
    });
    _saveHighScore(highScore);
    _unlockCardbacksIfNeeded();
  }
}

// Firebase methods
  void _generatePlayerId() {
    playerId =
        'player_${DateTime.now().millisecondsSinceEpoch}_${Random().nextInt(1000)}';
  }

  String _generateRoomCode() {
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    return String.fromCharCodes(Iterable.generate(
        3, (_) => chars.codeUnitAt(Random().nextInt(chars.length))));
  }

  void _prepareForMultiplayer() {

    // Cancel any active AI timers
    turnTimer?.cancel();

    // Cancel any existing Firebase subscriptions
    gameSubscription?.cancel();
    gameSubscription = null;
    quickMatchSubscription?.cancel();
    quickMatchSubscription = null;

    // Reset all game state
    _resetGameState();
    _resetMultiplayerState();

    // Clear any pending AI operations
    // (In case opponentTurn was scheduled)

    setState(() {
      // Ensure we're in a clean state
      gameOver = false;
      isPlayerTurn = false;
      showInitialOverlay = true;
      waitingForOpponent = false;
      message = '';
      _waitingForRematch = false;
      _hasEverConnected = false;
      _isIntentionallyLeaving = false;
      _isCreatingQuickMatchRoom = false;
      _isInitializingNewGame = false;

      // Clear selections
      clearSelections();
    });

  }

  static const Duration _quickMatchNetTimeout = Duration(seconds: 8);
  int _serverTimeOffsetMs = 0;

  int _qpNowMs() => QuickMatchRules.nowMs(_serverTimeOffsetMs);

  /// Bring Firebase online and sync RTDB server time (Irodoku Hyperchroma pattern).
  Future<bool> _ensureQuickMatchReady() async {
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform)
            .timeout(_quickMatchNetTimeout);
      }
      FirebaseDatabase.instance.goOnline();
      try {
        // .get() on a .info path throws "Invalid token in path" on web, so
        // read the first value from a listener instead (works everywhere).
        final offsetEvent = await FirebaseDatabase.instance
            .ref('.info/serverTimeOffset')
            .onValue
            .first
            .timeout(const Duration(seconds: 5));
        _serverTimeOffsetMs = (offsetEvent.snapshot.value as num?)?.toInt() ?? 0;
        print('QP: SERVER_OFFSET_MS=$_serverTimeOffsetMs');
      } catch (e) {
        print('QP: SERVER_OFFSET_FAIL error=$e');
      }
      if (FirebaseAuth.instance.currentUser == null) {
        try {
          await FirebaseAuth.instance.signInAnonymously().timeout(const Duration(seconds: 5));
        } catch (e) {
          // RTDB rules allow unauthenticated play; auth is best-effort.
          print('QP: AUTH_OPTIONAL_FAIL error=$e');
        }
      }
      return true;
    } catch (e) {
      print('QP: ENSURE_READY_FAIL error=$e');
      return false;
    }
  }

  /// Newest waiting quick-match room with exactly one other player.
  ///
  /// One server-filtered query (lobbies created in the last few minutes),
  /// then the open lobbies are picked out of that snapshot in memory and
  /// only those few are re-read, so a stale list cannot seat us in a full
  /// room. Re-reading every scanned room one by one (120 sequential reads,
  /// about 9 seconds per pass) is what kept quick play from ever hosting in
  /// time for two players to meet.
  Future<String?> _findOpenQuickMatchRoom({bool oldest = false}) async {
    final roomsRef = FirebaseDatabase.instance.ref('rooms');
    final now = _qpNowMs();
    Map<dynamic, dynamic> rooms = <dynamic, dynamic>{};
    DataSnapshot? snapshot;
    try {
      snapshot = await roomsRef
          .orderByChild('createdAt')
          .startAt(QuickMatchRules.recentWindowStart(now))
          .get()
          .timeout(_quickMatchNetTimeout);
      print('QP: QUERY_USED createdAt>=recent');
    } on TimeoutException {
      rethrow;
    } catch (e) {
      print('QP: QUERY_recent_FAILED error=$e');
      try {
        snapshot = await roomsRef
            .orderByChild('isQuickMatch')
            .equalTo(true)
            .limitToLast(QuickMatchRules.scanLimit)
            .get()
            .timeout(_quickMatchNetTimeout);
        print('QP: QUERY_USED isQuickMatch limitToLast(${QuickMatchRules.scanLimit})');
      } on TimeoutException {
        rethrow;
      } catch (e2) {
        print('QP: QUERY_FAILED error=$e2');
        return null;
      }
    }
    if (snapshot.exists && snapshot.value is Map) {
      rooms = Map<dynamic, dynamic>.from(snapshot.value as Map);
    }
    final candidates = QuickMatchRules.openLobbyCodes(
      rooms,
      now: now,
      selfPlayerId: playerId,
      excludeCode: roomCode,
      oldestFirst: oldest,
    );
    print('QP: QUERY_DONE roomCount=${rooms.length} open=${candidates.length} oldest=$oldest');
    for (final code in candidates) {
      if (await _isJoinableQuickRoom(code)) {
        print('QP: JOINABLE room=$code');
        return code;
      }
    }
    if (candidates.isNotEmpty) print('QP: NO_JOINABLE checked=${candidates.length}');
    return null;
  }

  Future<bool> _isJoinableQuickRoom(String code) async {
    final snap = await FirebaseDatabase.instance
        .ref('rooms/$code')
        .get()
        .timeout(_quickMatchNetTimeout);
    if (!snap.exists) return false;
    // Age is measured with the RTDB server offset so device clocks cannot
    // hide a live lobby from each other (the bug that broke phone↔emulator).
    return QuickMatchRules.isOpenLobby(snap.value, now: _qpNowMs(), selfPlayerId: playerId);
  }

  /// The newer lobby leaves and sits in the older one, so two simultaneous
  /// searches end up in a single room instead of waiting on each other.
  Future<void> _yieldLobbyIfEarlierExists(int epoch, String mine, int myCreatedAt) async {
    for (var i = 0; i < QuickMatchRules.mergePolls; i++) {
      await Future.delayed(QuickMatchRules.mergePollInterval);
      if (!mounted || epoch != _quickMatchEpoch || !isSearchingForGame || !isHost || roomCode != mine) {
        return;
      }
      final minePlayers = await FirebaseDatabase.instance.ref('rooms/$mine/players').get();
      if (!mounted || epoch != _quickMatchEpoch || roomCode != mine || !isHost) return;
      if (minePlayers.value is Map && (minePlayers.value as Map).length >= 2) return;

      final open = await _findOpenQuickMatchRoom(oldest: true);
      if (open == null || open == mine) continue;
      final theirAtSnap = await FirebaseDatabase.instance.ref('rooms/$open/createdAt').get();
      final theirAt = theirAtSnap.value is num ? (theirAtSnap.value as num).toInt() : myCreatedAt;
      if (!QuickMatchRules.shouldYieldTo(
        mine: mine,
        myCreatedAt: myCreatedAt,
        theirs: open,
        theirCreatedAt: theirAt,
      )) {
        continue;
      }
      if (!mounted || epoch != _quickMatchEpoch || !isSearchingForGame || roomCode != mine) return;

      print('QP: YIELD mine=$mine -> $open');
      _isIntentionallyLeaving = true;
      gameSubscription?.cancel();
      gameSubscription = null;
      try {
        final ref = FirebaseDatabase.instance.ref('rooms/$mine');
        await ref.onDisconnect().cancel();
        await ref.remove();
      } catch (e) {
        print('QP: YIELD_REMOVE_FAIL room=$mine error=$e');
      }
      _isIntentionallyLeaving = false;
      roomCode = null;
      isHost = false;
      if (!mounted || epoch != _quickMatchEpoch || !isSearchingForGame) return;
      if (await _joinQuickMatchRoom(open, epoch)) return;
      if (mounted && epoch == _quickMatchEpoch && isSearchingForGame) {
        await _createQuickMatchRoom(epoch);
      }
      return;
    }
  }

  Future<void> _publishQuickMatchPresence(String code) async {
    final ref = FirebaseDatabase.instance.ref('rooms/$code/playerSettings/$playerId');
    final pub = <String, dynamic>{
      'cardbackAsset': CardWidget.defaultCardBackAsset,
      'choice': cardbackChoice,
    };
    _stampEquippedCard(pub);
    _stampEnabledPlaymats(pub);
    final nick = arcadePlayerNickname?.trim() ?? '';
    if (nick.isNotEmpty) {
      pub['playerName'] = nick.substring(0, nick.length.clamp(0, 6));
    }
    await ref.update(pub);
  }

// Quick Match - Search for an open game or create one
  Future<void> _searchForGame() async {
    // Reset quickplay flags so this search is independent of any previous run (e.g. after arcade)
    _isInitializingNewGame = false;
    _isCreatingQuickMatchRoom = false;
    final epoch = ++_quickMatchEpoch;

    // Light preparation - don't use _prepareForMultiplayer() as it resets too much
    turnTimer?.cancel();
    gameSubscription?.cancel();
    gameSubscription = null;
    quickMatchSubscription?.cancel();
    quickMatchSubscription = null;

    setState(() {
      // Stay on the home screen. The match starts only when Firebase says it is playing.
      isSearchingForGame = true;
      waitingForOpponent = false;
      showRoomSelection = false;
      showCreateRoom = false;
      showJoinRoom = false;
      connectionStatus = 'Searching for opponent...';
      gameOver = false;
      _hasEverConnected = false;
      _isIntentionallyLeaving = false;
    });

    try {
      if (!await _ensureQuickMatchReady()) {
        if (mounted && epoch == _quickMatchEpoch) {
          _resetToAIMode(
            showError: true,
            errorMessage: 'Could not reach the server. Check your connection.',
          );
        }
        return;
      }
      if (!mounted || epoch != _quickMatchEpoch || !isSearchingForGame) return;

      _generatePlayerId();
      print('QP: SEARCH_START playerId=$playerId epoch=$epoch');

      // Irodoku pattern: try open seats several times before hosting a lobby.
      for (var attempt = 0; attempt < QuickMatchRules.searchAttempts; attempt++) {
        if (!mounted || epoch != _quickMatchEpoch || !isSearchingForGame) {
          print('QP: SEARCH_ABORTED');
          return;
        }
        final open = await _findOpenQuickMatchRoom();
        if (!mounted || epoch != _quickMatchEpoch || !isSearchingForGame) return;
        if (open != null) {
          print('QP: SEARCH_JOIN attempt=${attempt + 1} room=$open');
          if (await _joinQuickMatchRoom(open, epoch)) return;
        }
        await Future.delayed(Duration(milliseconds: 120 + attempt * 80));
      }

      if (!mounted || epoch != _quickMatchEpoch || !isSearchingForGame) return;
      print('QP: SEARCH_END action=CREATE');
      await _createQuickMatchRoom(epoch);
    } catch (e) {
      print('QP: SEARCH_ERROR error=$e');
      if (mounted && epoch == _quickMatchEpoch) {
        _resetToAIMode(showError: true, errorMessage: 'Connection error. Please try again.');
      }
    }
  }

  Future<void> _createQuickMatchRoom(int epoch) async {
    if (!mounted || epoch != _quickMatchEpoch || !isSearchingForGame) return;
    try {
      String? code;
      for (var i = 0; i < 5; i++) {
        final candidate = _generateRoomCode();
        final existing = await FirebaseDatabase.instance.ref('rooms/$candidate').get();
        if (!mounted || epoch != _quickMatchEpoch || !isSearchingForGame) return;
        if (!existing.exists) {
          code = candidate;
          break;
        }
      }
      if (code == null) {
        _resetToAIMode(showError: true, errorMessage: 'Error creating game. Please try again.');
        return;
      }

      roomCode = code;
      isHost = true;
      roomLucky = luckyMode;
      final roomRef = FirebaseDatabase.instance.ref('rooms/$code');
      print('QP: CREATE_START room=$code playerId=$playerId');

      setState(() {
        waitingForOpponent = true;
        isSearchingForGame = true; // Keep this true while waiting
        connectionStatus = 'Waiting for opponent...';
      });

      // Start listener BEFORE writing so we don't miss the opponent's join event.
      // onDisconnect removes the lobby if this device drops before the match starts.
      _isCreatingQuickMatchRoom = true;
      print('QP: CREATE_LISTENER_ATTACH room=$code (before set)');
      _listenToRoom();
      try {
        await roomRef.onDisconnect().remove();
      } catch (e) {
        print('QP: CREATE_ON_DISCONNECT_FAIL room=$code error=$e');
      }

      // Server-offset time so peers with skewed device clocks still see this lobby.
      final now = _qpNowMs();
      await roomRef.set({
        'host': playerId,
        'players': {playerId!: true},
        'gameState': 'waiting',
        'isQuickMatch': true, // Mark as quick match room
        'luckyMode': luckyMode,
        'createdAt': now,
        'turn': playerId,
        'field': [],
        'activityLog': [],
        'fieldAceValue': null,
        'fieldAceValueHistory': [],
        'gameData': {'playerDecks': {}},
        'playerHands': {},
        'playerPrizeCards': {},
        'playerDrawPiles': {},
        'handSizes': {},
        'prizeCardCounts': {},
        'drawPileSizes': {},
        'modifierAssignments': {},
      }).timeout(_quickMatchNetTimeout);
      _isCreatingQuickMatchRoom = false;
      print('QP: CREATE_SET_DONE room=$code createdAt=$now (waiting for opponent)');

      if (!mounted || epoch != _quickMatchEpoch || !isSearchingForGame || roomCode != code) {
        _isIntentionallyLeaving = true;
        gameSubscription?.cancel();
        gameSubscription = null;
        try {
          await roomRef.onDisconnect().cancel();
          await roomRef.remove();
        } catch (_) {}
        _isIntentionallyLeaving = false;
        return;
      }

      try {
        await _publishQuickMatchPresence(code);
        print('QP: CREATE_CARDBACK_OK room=$code');
      } catch (e) {
        print('QP: CREATE_CARDBACK_FAIL room=$code error=$e');
      }

      unawaited(_yieldLobbyIfEarlierExists(epoch, code, now));
    } catch (e) {
      _isCreatingQuickMatchRoom = false;
      print('QP: CREATE_ERROR error=$e');
      final orphan = roomCode;
      if (isHost && orphan != null) {
        try {
          final ref = FirebaseDatabase.instance.ref('rooms/$orphan');
          await ref.onDisconnect().cancel();
          await ref.remove();
        } catch (_) {}
      }
      if (mounted && epoch == _quickMatchEpoch) {
        _resetToAIMode(showError: true, errorMessage: 'Error creating game. Please try again.');
      }
    }
  }

  /// Seats this player with a direct write, then re-reads the seat list.
  /// A whole-room transaction reports committed: false on joinable rooms, so it is not used.
  Future<bool> _joinQuickMatchRoom(String code, int epoch) async {
    if (!mounted || epoch != _quickMatchEpoch || !isSearchingForGame || playerId == null) {
      return false;
    }
    final roomRef = FirebaseDatabase.instance.ref('rooms/$code');
    print('QP: JOIN_START room=$code playerId=$playerId');
    try {
      final before = await roomRef.get();
      if (!mounted || epoch != _quickMatchEpoch || !isSearchingForGame) return false;
      if (!before.exists || before.value is! Map) return false;
      final room = Map<dynamic, dynamic>.from(before.value as Map);
      if (room['isQuickMatch'] != true || room['gameState']?.toString() != 'waiting') {
        return false;
      }
      final existing = room['players'] is Map
          ? Map<dynamic, dynamic>.from(room['players'] as Map)
          : <dynamic, dynamic>{};
      if (existing.length >= 2) return false;

      try {
        await _publishQuickMatchPresence(code);
      } catch (e) {
        print('QP: JOIN_SETTINGS_EARLY_FAIL room=$code error=$e');
      }

      if (!existing.containsKey(playerId)) {
        await roomRef.child('players').child(playerId!).set(true);
      }

      final after = await roomRef.child('players').get();
      if (!mounted || epoch != _quickMatchEpoch || !isSearchingForGame) {
        try {
          await roomRef.child('players').child(playerId!).remove();
          await roomRef.child('playerSettings').child(playerId!).remove();
        } catch (_) {}
        return false;
      }
      if (after.value is! Map) return false;
      final seated = Map<dynamic, dynamic>.from(after.value as Map);
      if (!seated.containsKey(playerId) || seated.length > 2) {
        print('QP: JOIN_RETRACT room=$code seated=${seated.length}');
        try {
          await roomRef.child('players').child(playerId!).remove();
          await roomRef.child('playerSettings').child(playerId!).remove();
        } catch (_) {}
        return false;
      }

      roomCode = code;
      isHost = false;
      roomLucky = room['luckyMode'] == true;
      final hostId = room['host']?.toString();
      if (hostId != null && hostId != playerId) opponentId = hostId;

      if (mounted) {
        setState(() {
          waitingForOpponent = true;
          isSearchingForGame = true;
          connectionStatus = 'Waiting for opponent...';
        });
      }

      print('QP: JOIN_LISTENER_ATTACH room=$code');
      _listenToRoom();
      try {
        await roomRef.child('players').child(playerId!).onDisconnect().remove();
      } catch (e) {
        print('QP: JOIN_ON_DISCONNECT_FAIL room=$code error=$e');
      }
      try {
        await _publishQuickMatchPresence(code);
        print('QP: JOIN_DONE room=$code (waiting for host to start)');
      } catch (e) {
        print('QP: JOIN_CARDBACK_FAIL room=$code error=$e');
      }
      return true;
    } catch (e) {
      print('QP: JOIN_ERROR room=$code error=$e');
      return false;
    }
  }

  void _cancelQuickMatch() {
    _quickMatchEpoch++;
    // Set flag to prevent listener from firing disconnect events
    _isIntentionallyLeaving = true;

    quickMatchSubscription?.cancel();
    quickMatchSubscription = null;
    gameSubscription?.cancel();
    gameSubscription = null;

    // If we created a room, delete it and drop the waiting-lobby disconnect hook
    final roomToDelete = roomCode;
    if (isHost && roomToDelete != null) {
      final ref = FirebaseDatabase.instance.ref('rooms/$roomToDelete');
      ref.onDisconnect().cancel();
      ref.remove();
    }
    
    setState(() {
      isSearchingForGame = false;
      waitingForOpponent = false;
      connectionStatus = '';
      roomCode = null;
      opponentId = null;
      _hasEverConnected = false;
      _isIntentionallyLeaving = false;
      _isCreatingQuickMatchRoom = false;
      _isInitializingNewGame = false;
      // Go back to initial overlay (Play button screen)
      showRoomSelection = false;
      showInitialOverlay = true;
      gameMode = 'ai';
    });
  }

// Update your _createRoom method
  Future<void> _createRoom() async {
    _prepareForMultiplayer();

    try {
      // Ensure Firebase connection is active
      FirebaseDatabase.instance.goOnline();
      
      _generatePlayerId();
      roomCode = _generateRoomCode();
      isHost = true;
      roomLucky = luckyMode;
      gameMode = 'human';

      final DatabaseReference roomRef =
          FirebaseDatabase.instance.ref('rooms/$roomCode');

      // Initialize basic room structure (modifiers will be assigned when game starts)
      await roomRef.set({
        'host': playerId,
        'players': {playerId!: true},
        'gameState': 'waiting',
        'luckyMode': luckyMode,
        'turn': playerId,
        'field': [],
        'activityLog': [],
        'fieldAceValue': null,
        'fieldAceValueHistory': [],
        'gameData': {'playerDecks': {}},
        'playerHands': {},
        'playerPrizeCards': {},
        'playerDrawPiles': {},
        'handSizes': {},
        'prizeCardCounts': {},
        'drawPileSizes': {},
        'modifierAssignments':
            {}, // Initialize empty - will be set when game starts
      });

      setState(() {
        waitingForOpponent = true;
        connectionStatus = 'Room created: $roomCode';
        showCreateRoom = true;
        showRoomSelection = false;
        gameMode = 'human';
      });

      _listenToRoom();

      // Publish local player's selected cardback to Firebase so opponent can see it
      try {
        final ref = FirebaseDatabase.instance.ref('rooms/$roomCode/playerSettings/$playerId');
        final pub = <String, dynamic>{
          'cardbackAsset': CardWidget.defaultCardBackAsset,
          'choice': cardbackChoice,
        };
        _stampEquippedCard(pub);
        _stampEnabledPlaymats(pub);
        final nick = arcadePlayerNickname?.trim() ?? '';
        if (nick.isNotEmpty) {
          pub['playerName'] = nick.substring(0, nick.length.clamp(0, 6));
        }
        await ref.update(pub);
        print('DEBUG: Published cardback to Firebase on room creation -> $playerId: ${CardWidget.defaultCardBackAsset}');
      } catch (e) {
        print('DEBUG: Failed to publish cardback on room creation: $e');
      }
    } catch (e) {
      setState(() {
        connectionStatus = 'Error creating room: $e';
        // Stay in create room modal so user can try again
        showCreateRoom = true;
      });
    }
  }

// Update your _joinRoom method
  Future<void> _joinRoom(String code) async {
    // Clean up any existing game state first
    _prepareForMultiplayer();

    try {
      // Ensure Firebase connection is active
      FirebaseDatabase.instance.goOnline();
      
      _generatePlayerId();
      roomCode = code.toUpperCase();
      isHost = false;
      gameMode = 'human';

      final DatabaseReference roomRef =
          FirebaseDatabase.instance.ref('rooms/$roomCode');

      final snapshot = await roomRef.get();
      if (!snapshot.exists) {
        setState(() {
          connectionStatus = 'Room not found';
          // Stay in join room modal so user can try again
          showJoinRoom = true;
          showRoomSelection = false;
        });
        return;
      }

      final data = snapshot.value as Map<dynamic, dynamic>;
      roomLucky = data['luckyMode'] == true;
      final players = data['players'] as Map<dynamic, dynamic>? ?? {};

      if (players.length >= 2) {
        setState(() {
          connectionStatus = 'Room is full';
          // Stay in join room modal so user can try again
          showJoinRoom = true;
          showRoomSelection = false;
        });
        return;
      }

      // Publish the equipped playmats before taking a seat, so the host's
      // table pick can include them as soon as it sees two players.
      try {
        final ref = FirebaseDatabase.instance.ref('rooms/$roomCode/playerSettings/$playerId');
        final pub = <String, dynamic>{
          'cardbackAsset': CardWidget.defaultCardBackAsset,
          'choice': cardbackChoice,
        };
        _stampEquippedCard(pub);
        _stampEnabledPlaymats(pub);
        final nick = arcadePlayerNickname?.trim() ?? '';
        if (nick.isNotEmpty) {
          pub['playerName'] = nick.substring(0, nick.length.clamp(0, 6));
        }
        await ref.update(pub);
      } catch (e) {
        print('DEBUG: Failed to publish settings before join: $e');
      }

      // Add the new player
      await roomRef.child('players').child(playerId!).set(true);

      // Get host's player ID for opponent tracking
      final hostId = data['host'] as String?;
      if (hostId != null && hostId != playerId) {
        opponentId = hostId;
      }

      setState(() {
        waitingForOpponent = true;
        connectionStatus = 'Joined room: $roomCode';
        showJoinRoom = false;
        showRoomSelection = false;
      });

      _listenToRoom();

      // Publish local player's selected cardback to Firebase so opponent can see it
      try {
        final ref = FirebaseDatabase.instance.ref('rooms/$roomCode/playerSettings/$playerId');
        final pub = <String, dynamic>{
          'cardbackAsset': CardWidget.defaultCardBackAsset,
          'choice': cardbackChoice,
        };
        _stampEquippedCard(pub);
        _stampEnabledPlaymats(pub);
        final nick = arcadePlayerNickname?.trim() ?? '';
        if (nick.isNotEmpty) {
          pub['playerName'] = nick.substring(0, nick.length.clamp(0, 6));
        }
        await ref.update(pub);
        print('DEBUG: Published cardback to Firebase on room join -> $playerId: ${CardWidget.defaultCardBackAsset}');
      } catch (e) {
        print('DEBUG: Failed to publish cardback on room join: $e');
      }
    } catch (e) {
      setState(() {
        connectionStatus = 'Error joining room: $e';
        // Stay in join room modal so user can try again
        showJoinRoom = true;
        showRoomSelection = false;
      });
    }
  }

// Add this helper method to safely return to AI mode on errors
  void _resetToAIMode({bool showError = false, String errorMessage = ''}) {
    setState(() {
      gameMode = 'ai';
      isSearchingForGame = false;
      waitingForOpponent = false;
      showCreateRoom = false;
      showJoinRoom = false;
      
      if (showError && errorMessage.isNotEmpty) {
        // Show the Versus Mode modal with error message
        showRoomSelection = true;
        showInitialOverlay = true;
        connectionStatus = errorMessage;
      } else {
        // Return to initial state
        showRoomSelection = false;
        showInitialOverlay = true;
        connectionStatus = '';
      }
    });
  }
  
  // Helper to reset back to search/selection when room disappears before connection
  void _resetToSearchState() {
    gameSubscription?.cancel();
    gameSubscription = null;
    quickMatchSubscription?.cancel();
    quickMatchSubscription = null;

    setState(() {
      isSearchingForGame = false;
      waitingForOpponent = false;
      roomCode = null;
      opponentId = null;
      _hasEverConnected = false;
      // Go back to Versus Mode modal so they can try again
      showRoomSelection = true;
      showInitialOverlay = true;
      connectionStatus = 'Room closed. Please try again.';
    });
  }

  void _listenToRoom() {
    if (roomCode == null) return;

    final DatabaseReference roomRef =
        FirebaseDatabase.instance.ref('rooms/$roomCode');

    gameSubscription = roomRef.onValue.listen((DatabaseEvent event) {
      if (!mounted) return;
      
      // If we're intentionally leaving, ignore all events
      if (_isIntentionallyLeaving) return;

      try {
        final data = event.snapshot.value as Map<dynamic, dynamic>?;
        if (data == null) {
          print('QP: ON_VALUE_NULL room=$roomCode isHost=$isHost creating=$_isCreatingQuickMatchRoom hasConnected=$_hasEverConnected');
          if (_isCreatingQuickMatchRoom) return;
          if (_hasEverConnected) {
            _handleOpponentDisconnect();
          } else {
            _resetToSearchState();
          }
          return;
        }

        final gameState = data['gameState'] as String?;
        final players = data['players'] as Map<dynamic, dynamic>? ?? {};
        roomLucky = data['luckyMode'] == true;
        if (isHost && (players.length == 2 || gameState == 'playing')) {
          print('QP: HOST_ON_VALUE room=$roomCode gameState=$gameState players=${players.length}');
        }

        // Check for opponent disconnect - only if we were actually connected
        if (players.length < 2 && _hasEverConnected && !waitingForOpponent) {
          _handleOpponentDisconnect();
          return;
        }

        // Set opponent ID if we don't have it
        if (opponentId == null && players.length == 2) {
          try {
            for (var key in players.keys) {
              final pid = key is String ? key : key.toString();
              if (pid != playerId) {
                opponentId = pid;
                break;
              }
            }
          } catch (_) {}
        }

        // If we're the host and a second player joined, start the game (once)
        if (isHost && players.length == 2 && gameState == 'waiting' && !_isInitializingNewGame) {
          _isInitializingNewGame = true;
          final opponentIdForInit = opponentId; // Capture for async call
          final lobbyCode = roomCode;
          if (lobbyCode != null) {
            // Stop deleting the whole room once a match is forming.
            FirebaseDatabase.instance.ref('rooms/$lobbyCode').onDisconnect().cancel();
          }
          print('QP: HOST_SAW_2_PLAYERS room=$roomCode opponentId=$opponentIdForInit -> _initializeCompleteGameState()');
          Future.microtask(() async {
            if (!mounted || opponentIdForInit == null) {
              if (mounted) _isInitializingNewGame = false;
              return;
            }
            try {
              await _initializeCompleteGameState();
              if (mounted) _isInitializingNewGame = false;
              print('QP: HOST_INIT_DONE room=$roomCode game started');
            } catch (e, _) {
              if (mounted) _isInitializingNewGame = false;
              print('QP: HOST_INIT_ERROR room=$roomCode error=$e');
              if (mounted) setState(() => connectionStatus = 'Failed to start game. Try again.');
            }
          });
        }

        if (gameState == 'playing' && players.length == 2) {
          print('QP: ON_PLAYING room=$roomCode waitingForOpponent=$waitingForOpponent isHost=$isHost -> updateGame');
          // Mark that we've successfully connected
          _hasEverConnected = true;
          final liveCode = roomCode;
          final me = playerId;
          if (liveCode != null && me != null) {
            final liveRef = FirebaseDatabase.instance.ref('rooms/$liveCode');
            liveRef.onDisconnect().cancel();
            liveRef.child('players').child(me).onDisconnect().remove();
          }
          
          // The match is live. Leave the home screen only now.
          final wasWaitingForOpponent = waitingForOpponent;
          if (waitingForOpponent || showInitialOverlay || gameMode != 'human') {
            setState(() {
              gameMode = 'human';
              waitingForOpponent = false;
              isSearchingForGame = false;
              showInitialOverlay = false;
              showCreateRoom = false;
              if (wasWaitingForOpponent) {
                _gameSessionId++; // Trigger prize card entrance animation for multiplayer (only on first connect)
              }
            });
          }
          _updateGameFromFirebase(data);
        } else if (gameState == 'gameOver') {
          _handleGameOverFromFirebase(data);
        }
      } catch (e) {
        if (mounted) {
          setState(() {
            connectionStatus = 'Connection error occurred';
          });
        }
      }
    });
  }

  Future<void> _initializeCompleteGameState([String? firstPlayer]) async {
    if (!isHost || roomCode == null || opponentId == null) return;

    try {
      final DatabaseReference roomRef =
          FirebaseDatabase.instance.ref('rooms/$roomCode');

      // Lucky Mode: roll two effects first so Binary can reshape the deck.
      final lucky = roomLucky ? rollLuckyEffects(Random()) : const <LuckyEffect>[];
      final luckyBinaryEven = luckyCardOf(lucky, LuckyEffectKind.binary);
      final luckyBinaryPair =
          luckyBinaryEven == null ? null : binaryPairFor(luckyBinaryEven);

      // Create and distribute decks (Binary Lucky uses hybrid deck).
      if (luckyBinaryPair != null) {
        fullDeck = binaryDeck(luckyBinaryPair.$1, luckyBinaryPair.$2, Random());
      } else {
        fullDeck = _createFullDeck();
        fullDeck.shuffle(Random());
      }

      final playerDeck = List<String>.from(fullDeck.sublist(0, 34));
      final opponentDeck = List<String>.from(fullDeck.sublist(34, 68));

      // Use provided firstPlayer or default to host
      final gameFirstPlayer = firstPlayer ?? playerId!;

      // CRITICAL FIX: Generate modifier assignments once and store in Firebase
      List<String> shuffledModifiers = List.from(allModifiers)..shuffle();

      // Assign modifiers to specific player IDs (not local variables)
      List<String> hostModifiers = shuffledModifiers.take(3).toList();
      List<String> guestModifiers = shuffledModifiers.skip(3).take(3).toList();

      // Determine which player gets which modifiers based on their IDs
      Map<String, List<String>> playerModifierAssignments = {
        playerId!: hostModifiers, // Host gets first 3
        opponentId!: guestModifiers, // Guest gets next 3
      };

      // Update local modifier assignments
      playerAvailableModifiers = playerModifierAssignments[playerId!]!;
      opponentAvailableModifiers = playerModifierAssignments[opponentId!]!;

      // Reset modifier usage states based on assignments
      playerModifiers = {};
      opponentModifiers = {};

      for (String modifier in playerAvailableModifiers) {
        playerModifiers[modifier] = false;
      }

      for (String modifier in opponentAvailableModifiers) {
        opponentModifiers[modifier] = false;
      }

      // Create sanitized versions for Firebase
      Map<String, bool> myModifiersSanitized = {};
      Map<String, bool> oppModifiersSanitized = {};

      for (String key in playerModifiers.keys) {
        String sanitizedKey = _sanitizeModifierForFirebase(key);
        myModifiersSanitized[sanitizedKey] = playerModifiers[key] ?? false;
      }

      for (String key in opponentModifiers.keys) {
        String sanitizedKey = _sanitizeModifierForFirebase(key);
        oppModifiersSanitized[sanitizedKey] = opponentModifiers[key] ?? false;
      }

      // Store modifier assignments in Firebase so both players can see them
      Map<String, List<String>> sanitizedAssignments = {};
      for (String playerId in playerModifierAssignments.keys) {
        sanitizedAssignments[playerId] = playerModifierAssignments[playerId]!
            .map((modifier) => _sanitizeModifierForFirebase(modifier))
            .toList();
      }

      // One table for both players. The pool is the original six plus every
      // recolor either player has turned on, including ones only one of them
      // has unlocked.
      final sharedRecolors = await _sharedMatchRecolors(roomRef);
      final nextPlaymat = advancePlaymat(
        backgrounds: backgrounds,
        currentIndex: currentBackgroundIndex,
        enabledRecolors: sharedRecolors,
        random: Random(),
      );
      final playmatAsset = nextPlaymat.backgrounds[nextPlaymat.index];
      if (mounted) setState(() => _applySharedPlaymat(playmatAsset));

      // Lucky Mode deals 4 prize cards a side.
      final stocks = roomLucky ? kLuckyStocks : 3;
      if (mounted) setState(() => luckyEffects = lucky);

      // Initialize complete game state with modifier assignments
      final updates = {
        'lucky': lucky.isEmpty ? null : luckyEffectsToFirebase(lucky),
        'playmat': playmatAsset,
        'gameState': 'playing',
        'turn': gameFirstPlayer,
        'field': [],
        'activityLog': [],
        'fieldAceValue': null,
        'fieldAceValueHistory': [],
        'firstPlayer': gameFirstPlayer,
        'gameData': {
          'playerDecks': {
            playerId!: playerDeck,
            opponentId!: opponentDeck,
          }
        },
        // CRITICAL: Store modifier assignments so both players can see them
        'modifierAssignments': sanitizedAssignments,
        'playerHands/$playerId': playerDeck.sublist(stocks, stocks + 2),
        'playerHands/$opponentId': opponentDeck.sublist(stocks, stocks + 2),
        'playerPrizeCards/$playerId': playerDeck.sublist(0, stocks),
        'playerPrizeCards/$opponentId': opponentDeck.sublist(0, stocks),
        'playerDrawPiles/$playerId': playerDeck.sublist(stocks + 2),
        'playerDrawPiles/$opponentId': opponentDeck.sublist(stocks + 2),
        'handSizes/$playerId': 2,
        'handSizes/$opponentId': 2,
        'maxHandSizes/$playerId': 2,
        'maxHandSizes/$opponentId': 2,
        'prizeCardCounts/$playerId': stocks,
        'prizeCardCounts/$opponentId': stocks,
        'drawPileSizes/$playerId': playerDeck.sublist(stocks + 2).length,
        'drawPileSizes/$opponentId': opponentDeck.sublist(stocks + 2).length,
        'playerModifiers/$playerId': myModifiersSanitized,
        'playerModifiers/$opponentId': oppModifiersSanitized,
        'lastTimeoutPenalty': null,
        'rematchRequests': {},
        // Initialize win streaks if not present (preserve existing values for rematches)
        'winStreaks/$playerId': multiplayerWinStreaks[playerId] ?? 0,
        'winStreaks/$opponentId': multiplayerWinStreaks[opponentId] ?? 0,
        'matchWins/$playerId': multiplayerMatchWins[playerId] ?? 0,
        'matchWins/$opponentId': multiplayerMatchWins[opponentId] ?? 0,
      };

      await roomRef.update(updates);
      print('QP: HOST_WROTE_PLAYING room=$roomCode Firebase updated');
    } catch (e, _) {
      print('QP: HOST_INIT_WRITE_FAIL room=$roomCode error=$e');
      if (mounted) setState(() => connectionStatus = 'Failed to start game. Try again.');
    }
  }

  List<int?> _parseFieldAceValueHistoryFromFirebase(dynamic raw) {
    if (raw is! List) return [];
    final out = <int?>[];
    for (final e in raw) {
      if (e == null) {
        out.add(null);
      } else if (e is int) {
        out.add(e);
      } else if (e is num) {
        out.add(e.toInt());
      } else {
        out.add(null);
      }
    }
    return out;
  }

  List<dynamic> _fieldAceValueHistoryForFirebase() =>
      fieldAceValueHistory.map((e) => e).toList();

  /// Keeps [fieldAceValueHistory] aligned with [newField] when Firebase omits
  /// or has a stale history list (e.g. older clients). Growing the field appends
  /// one entry per new card; shrinking trims from the end.
  void _reconcileFieldAceValueHistoryToField(
    List<String> newField,
    int? fieldAceValueData,
  ) {
    while (fieldAceValueHistory.length > newField.length) {
      fieldAceValueHistory.removeLast();
    }
    for (int i = fieldAceValueHistory.length; i < newField.length; i++) {
      final card = newField[i];
      if (card == 'a') {
        fieldAceValueHistory.add(
          i == newField.length - 1 ? (fieldAceValueData ?? 14) : 14,
        );
      } else {
        fieldAceValueHistory.add(null);
      }
    }
  }

  void _updateGameFromFirebase(Map<dynamic, dynamic> data) {
    try {
      final turn = data['turn'] as String?;
      final gameState = data['gameState'] as String?;
      final fieldData = data['field'] as List<dynamic>? ?? [];
      final activityLogData = data['activityLog'] as List<dynamic>? ?? [];
      final rawFieldAce = data['fieldAceValue'];
      final fieldAceValueData = rawFieldAce != null
          ? (rawFieldAce is int
              ? rawFieldAce
              : (rawFieldAce is num ? rawFieldAce.toInt() : null))
          : null;
      final players = data['players'] as Map<dynamic, dynamic>? ?? {};

      // Lucky Mode: the room's two effects for this game.
      roomLucky = data['luckyMode'] == true;
      final luckyData = data['lucky'] as Map<dynamic, dynamic>?;
      luckyEffects =
          !roomLucky ? const [] : luckyEffectsFromFirebase(luckyData);

      // CRITICAL FIX: Read modifier assignments from Firebase
      final modifierAssignments =
          data['modifierAssignments'] as Map<dynamic, dynamic>? ?? {};

      if (modifierAssignments.isNotEmpty && opponentId != null) {
        // Update my available modifiers
        if (modifierAssignments.containsKey(playerId)) {
          final myAssignedModifiers = List<String>.from(
              (modifierAssignments[playerId] as List<dynamic>? ?? [])
                  .cast<String>());

          // Convert back from sanitized keys
          playerAvailableModifiers = myAssignedModifiers
              .map((sanitized) => _unsanitizeModifierFromFirebase(sanitized))
              .toList();

        }

        // Update opponent's available modifiers
        if (modifierAssignments.containsKey(opponentId)) {
          final oppAssignedModifiers = List<String>.from(
              (modifierAssignments[opponentId] as List<dynamic>? ?? [])
                  .cast<String>());

          // Convert back from sanitized keys
          opponentAvailableModifiers = oppAssignedModifiers
              .map((sanitized) => _unsanitizeModifierFromFirebase(sanitized))
              .toList();

        }
      }

      final playerModifiersData =
          data['playerModifiers'] as Map<dynamic, dynamic>? ?? {};

      if (playerModifiersData.containsKey(playerId)) {
        final myModifiers =
            playerModifiersData[playerId] as Map<dynamic, dynamic>? ?? {};

        // Clear current modifiers
        for (String key in playerModifiers.keys) {
          playerModifiers[key] = false;
        }

        // Only update modifiers that are in our assignment
        for (String modifier in playerAvailableModifiers) {
          String sanitizedKey = _sanitizeModifierForFirebase(modifier);
          if (myModifiers.containsKey(sanitizedKey)) {
            playerModifiers[modifier] =
                myModifiers[sanitizedKey] as bool? ?? false;
          }
        }
      }

      if (opponentId != null && playerModifiersData.containsKey(opponentId)) {
        final oppModifiers =
            playerModifiersData[opponentId] as Map<dynamic, dynamic>? ?? {};

        // Clear current opponent modifiers
        for (String key in opponentModifiers.keys) {
          opponentModifiers[key] = false;
        }

        // Only update modifiers that are in opponent's assignment
        for (String modifier in opponentAvailableModifiers) {
          String sanitizedKey = _sanitizeModifierForFirebase(modifier);
          if (oppModifiers.containsKey(sanitizedKey)) {
            opponentModifiers[modifier] =
                oppModifiers[sanitizedKey] as bool? ?? false;
          }
        }
      }

      // Handle rematch transitions and early returns
      if (gameState == 'playing' && players.length == 2) {
        // Check if this is a rematch transition
        // Use multiple conditions to detect rematch:
        // 1. Standard: waiting flag AND (game was over OR field is empty)
        // 2. Fallback: game is still in gameOver state but Firebase says 'playing' with empty field
        //    This handles the case where non-host receives 'playing' before processing rematch request
        final rematchRequests = data['rematchRequests'] as Map<dynamic, dynamic>? ?? {};
        final isStandardTransition = _waitingForRematch && 
            (gameOver || (fieldData.isEmpty && rematchRequests.isEmpty));
        final isFallbackTransition = !isHost && gameOver && fieldData.isEmpty && rematchRequests.isEmpty;
        final isRematchTransition = isStandardTransition || isFallbackTransition;
        
        print('DEBUG REMATCH: gameState=$gameState, _waitingForRematch=$_waitingForRematch, gameOver=$gameOver, fieldData.isEmpty=${fieldData.isEmpty}, rematchRequests=$rematchRequests, isStandardTransition=$isStandardTransition, isFallbackTransition=$isFallbackTransition, isRematchTransition=$isRematchTransition, isHost=$isHost');
        
        if (isRematchTransition) {
          final firstPlayer = data['firstPlayer'] as String?;
          print('DEBUG REMATCH: Transition detected! firstPlayer=$firstPlayer');
          if (firstPlayer != null) {
            // Only non-host should use _handleRematchStart
            // Host handles transition in _initializeCompleteGameState().then()
            if (!isHost) {
              print('DEBUG REMATCH: Non-host calling _handleRematchStart');
              _handleRematchStart(firstPlayer);
              print('DEBUG REMATCH: Non-host _handleRematchStart complete, continuing to process Firebase data');
            } else {
              // Host: just clear waiting flag, let .then() handle the rest
              print('DEBUG REMATCH: Host clearing waiting flag');
              _waitingForRematch = false;
            }
          }
        }
        
        // SAFEGUARD: If still in waiting state but game is playing, clear it
        // This prevents getting stuck in waiting forever
        if (_waitingForRematch && !gameOver) {
          print('DEBUG REMATCH: Safeguard triggered - clearing stuck waiting state');
          setState(() {
            _waitingForRematch = false;
          });
        }

        // Leave the home screen only once the shared match is actually playing.
        if (waitingForOpponent || showInitialOverlay || gameMode != 'human') {
          setState(() {
            gameMode = 'human';
            waitingForOpponent = false;
            isSearchingForGame = false;
            showInitialOverlay = false;
            showCreateRoom = false;
          });
        }
        // Continue with normal game state processing below
      } else if (gameState == 'gameOver') {
        _handleGameOverFromFirebase(data);
        return; // Exit early for game over state
      }

      // ENHANCED DEBUG LOGGING

      // Get game data
      final gameData = data['gameData'] as Map<dynamic, dynamic>? ?? {};
      final playerDecks =
          gameData['playerDecks'] as Map<dynamic, dynamic>? ?? {};
      final playerHandsData =
          data['playerHands'] as Map<dynamic, dynamic>? ?? {};
      final playerPrizeCardsData =
          data['playerPrizeCards'] as Map<dynamic, dynamic>? ?? {};
      final playerDrawPilesData =
          data['playerDrawPiles'] as Map<dynamic, dynamic>? ?? {};
      final handSizes = data['handSizes'] as Map<dynamic, dynamic>? ?? {};
      final prizeCardCounts =
          data['prizeCardCounts'] as Map<dynamic, dynamic>? ?? {};
      final drawPileSizes =
          data['drawPileSizes'] as Map<dynamic, dynamic>? ?? {};
      final maxHandSizes = data['maxHandSizes'] as Map<dynamic, dynamic>? ?? {};
      
      // Read win streaks for dynamic timer calculation
      final winStreaksData = data['winStreaks'] as Map<dynamic, dynamic>? ?? {};
      for (var entry in winStreaksData.entries) {
        multiplayerWinStreaks[entry.key as String] = entry.value as int? ?? 0;
      }

      final matchWinsData = data['matchWins'] as Map<dynamic, dynamic>? ?? {};
      for (var entry in matchWinsData.entries) {
        multiplayerMatchWins[entry.key as String] = entry.value as int? ?? 0;
      }

      setState(() {
        // FIXED: Store previous turn state to detect changes and add debug logging
        final wasMyTurn = isPlayerTurn;
        final newTurnState = (turn == playerId);


        // CRITICAL: Add validation that we have proper opponent ID
        if (opponentId == null) {
          // Try to find opponent from players in the room data
          if (players.length == 2) {
            for (String pid in players.keys.cast<String>()) {
              if (pid != playerId) {
                opponentId = pid;
                break;
              }
            }
          }
        }

        // CRITICAL FIX: Only trust Firebase for turn state
        isPlayerTurn = newTurnState;

        _applySharedPlaymat(data['playmat']?.toString());

        // Read player-specific settings (like selected cardback) from Firebase
        final playerSettings = data['playerSettings'] as Map<dynamic, dynamic>? ?? {};
        print('DEBUG: playerSettings payload from Firebase: $playerSettings');
        if (playerSettings.isNotEmpty) {
          for (var entry in playerSettings.entries) {
            final pid = entry.key as String;
            final settingsMap = entry.value as Map<dynamic, dynamic>? ?? {};
            String? asset;
            if (settingsMap.containsKey('cardbackAsset')) {
              asset = settingsMap['cardbackAsset'] as String?;
            } else if (settingsMap.containsKey('choice')) {
              final choice = settingsMap['choice'] as String?;
              asset = cardbackForName(choice).asset;
            }

            if (asset != null) {
              playerCardbackAssets[pid] = asset;
            }
            final name = settingsMap['playerName']?.toString()?.trim();
            if (name != null && name.isNotEmpty) {
              playerNames[pid] = name.substring(0, name.length.clamp(0, 6));
            }
            final equipped = settingsMap['equippedCard']?.toString();
            if (equipped != null && equipped.startsWith('card:')) {
              playerEquippedCards[pid] = equipped;
            } else {
              playerEquippedCards.remove(pid);
            }
          }
          print('DEBUG: populated playerCardbackAssets: $playerCardbackAssets');
        }

        // Track previous field length to detect opponent card plays
        final previousFieldLength = field.length;
        field = List<String>.from(fieldData.cast<String>());
        _syncFieldOwnersToField();

        final parsedFieldAceHistory =
            _parseFieldAceValueHistoryFromFirebase(data['fieldAceValueHistory']);
        if (parsedFieldAceHistory.length == field.length) {
          fieldAceValueHistory = parsedFieldAceHistory;
        } else {
          _reconcileFieldAceValueHistoryToField(field, fieldAceValueData);
        }

// Play card sound when opponent plays (field grows and it wasn't my turn)
        if (!wasMyTurn && field.length > previousFieldLength) {
          Future.delayed(const Duration(milliseconds: 100), () {
            playCardSound();
          });
        }

        // FIXED: Process activity log with proper "you" vs "opponent" labeling
        final rawActivityLog =
            List<String>.from(activityLogData.cast<String>());
        activityLog = rawActivityLog.map((message) {
          String processedMessage = message;

          if (message.startsWith('$playerId played:')) {
            processedMessage =
                message.replaceFirst('$playerId played:', 'You played:');
          } else if (opponentId != null &&
              message.startsWith('$opponentId played:')) {
            processedMessage =
                message.replaceFirst('$opponentId played:', 'Opp played:');
          } else if (message.contains('timed out')) {
            // Handle timeout messages
            if (message.startsWith('$playerId timed out')) {
              processedMessage = message.replaceFirst(
                  '$playerId timed out - $opponentId gets prize card!',
                  'You timed out!');
            } else if (opponentId != null &&
                message.startsWith('$opponentId timed out')) {
              processedMessage = message.replaceFirst(
                  '$opponentId timed out - $playerId gets prize card!',
                  'Opponent timed out!');
            }
          } else if (message.contains('used') &&
              (message.contains('modifier') || message.contains('mod'))) {
            // Handle modifier usage messages
            if (message.startsWith('$playerId used')) {
              processedMessage =
                  message.replaceFirst('$playerId used', 'You used');
            } else if (opponentId != null &&
                message.startsWith('$opponentId used')) {
              processedMessage =
                  message.replaceFirst('$opponentId used', 'Opp used');
            }
          }

          // Remove result / Lucky tags from the visible dialogue.
          processedMessage = processedMessage.replaceAll(
              RegExp(r' \((winning|normal|Hexed!|Charmed!)\)'), '');

          return processedMessage;
        }).toList();

// NEW: Set activity log color based on the latest message (before cleaning)
        if (activityLogData.isNotEmpty) {
          final lastRawMessage = activityLogData.last as String;
          if (lastRawMessage.startsWith('$playerId played:')) {
            // Check if this was a winning play
            if (lastRawMessage.contains('(winning)')) {
              activityLogColor = Colors.greenAccent; // Player won a prize
            } else {
              activityLogColor = Colors.white; // Regular play
            }
          } else if (opponentId != null &&
              lastRawMessage.startsWith('$opponentId played:')) {
            // Check if opponent won a prize
            if (lastRawMessage.contains('(winning)')) {
              activityLogColor = Colors.redAccent; // Opponent won a prize
            } else {
              activityLogColor = Colors.white; // Regular play
            }
          } else if (lastRawMessage.contains('timed out')) {
            activityLogColor = Colors.white; // Timeout message
          } else {
            activityLogColor = Colors.white; // Default
          }
        }

        fieldAceValue = fieldAceValueData;

        // Initialize local game if we have deck data
        if (playerDecks.containsKey(playerId)) {
          final myDeck = List<String>.from(
              (playerDecks[playerId] as List<dynamic>)
                  .cast<String>()); // FIXED: Create mutable copy
          if (playerHand.isEmpty) {
            // First time setup
            playerDeck = myDeck;
            final stocks = _multiplayerStocks;
            playerHand = List<String>.from(myDeck.sublist(stocks, stocks + 2));
            playerPrizeCards = List<String>.from(myDeck.sublist(0, stocks));
            playerDrawPile = List<String>.from(myDeck.sublist(stocks + 2));
          }
        }

        // Set up opponent data locally
        if (opponentId != null && playerDecks.containsKey(opponentId)) {
          final opponentDeckData = List<String>.from(
              (playerDecks[opponentId] as List<dynamic>)
                  .cast<String>()); // FIXED: Create mutable copy
          if (opponentActualHand.isEmpty) {
            // First time setup
            opponentDeck = opponentDeckData;
            final oppStocks = _multiplayerStocks;
            opponentActualHand =
                List<String>.from(opponentDeckData.sublist(oppStocks, oppStocks + 2));
            opponentPrizeCards = List.generate(oppStocks, (_) => 'cardback');
            opponentActualDrawPile =
                List<String>.from(opponentDeckData.sublist(oppStocks + 2));
          }
        }

        // FIXED: Only update player data if it exists in Firebase
        if (playerHandsData.containsKey(playerId)) {
          final handData = List<String>.from(
              (playerHandsData[playerId] as List<dynamic>)
                  .cast<String>()); // FIXED: Create mutable copy
          // FIXED: Only update if the data is different to prevent unnecessary overwrites
          if (handData.length != playerHand.length ||
              !_listsEqual(handData, playerHand)) {
            playerHand = handData;
          }
        }

        if (playerPrizeCardsData.containsKey(playerId)) {
          final prizeData = List<String>.from(
              (playerPrizeCardsData[playerId] as List<dynamic>).cast<String>());
          if (prizeData.length != playerPrizeCards.length ||
              !_listsEqual(prizeData, playerPrizeCards)) {
            playerPrizeCards = prizeData;
          }
        } else if (prizeCardCounts.containsKey(playerId)) {
          // FIXED: Only sync counts if we don't have explicit prize card data
          // and ONLY if the count is LARGER than current (never regenerate lost cards)
          final expectedPrizeCount = prizeCardCounts[playerId] as int;
          if (expectedPrizeCount > playerPrizeCards.length) {
            while (playerPrizeCards.length < expectedPrizeCount) {
              playerPrizeCards.add('cardback');
            }
          }
          // DO NOT regenerate if count is smaller - that means cards were legitimately lost
        }

        // Lucky Mode: Firebase drops an emptied list, so a Hexed play that takes
        // my last prize card only shows in the count. Follow the count down.
        if (roomLucky && prizeCardCounts[playerId] is int) {
          final expectedCount = prizeCardCounts[playerId] as int;
          if (expectedCount < playerPrizeCards.length) {
            playerPrizeCards = playerPrizeCards.sublist(0, expectedCount);
          }
        }

        // Lucky Mode: the opponent played the hexed card without a double/half,
        // so a prize card came off me. Give it the point cue.
        if (roomLucky &&
            opponentId != null &&
            activityLogData.isNotEmpty &&
            activityLogData.length != _luckyAckedLogLength) {
          _luckyAckedLogLength = activityLogData.length;
          final lastMove = activityLogData.last.toString();
          if (lastMove.startsWith('$opponentId played:') && lastMove.contains('(Hexed!)')) {
            _showPrizeWinShine = true;
            if (playerPrizeCards.isNotEmpty) {
              Future.delayed(const Duration(milliseconds: 100), () {
                if (mounted) playPrizeCardSound();
              });
            }
            Future.delayed(const Duration(milliseconds: 800), () {
              if (mounted) setState(() => _showPrizeWinShine = false);
            });
          }
        }

        if (playerDrawPilesData.containsKey(playerId)) {
          final drawData = List<String>.from(
              (playerDrawPilesData[playerId] as List<dynamic>)
                  .cast<String>()); // FIXED: Create mutable copy
          if (drawData.length != playerDrawPile.length ||
              !_listsEqual(drawData, playerDrawPile)) {
            playerDrawPile = drawData;
          }
        }

        if (maxHandSizes.containsKey(playerId)) {
          final maxHandSizeData = maxHandSizes[playerId] as int? ?? 2;
          if (maxHandSizeData != playerMaxHandSize) {
            playerMaxHandSize = maxHandSizeData;
          }
        }

        // FIXED: Sync modifier states from Firebase
        final playerModifiersData =
            data['playerModifiers'] as Map<dynamic, dynamic>? ?? {};

        if (playerModifiersData.containsKey(playerId)) {
          final myModifiers =
              playerModifiersData[playerId] as Map<dynamic, dynamic>? ?? {};
          for (String key in playerModifiers.keys) {
            // FIX: Use sanitized key to look up in Firebase data
            String sanitizedKey = _sanitizeModifierForFirebase(key);
            if (myModifiers.containsKey(sanitizedKey)) {
              playerModifiers[key] = myModifiers[sanitizedKey] as bool? ?? false;
            }
          }
        }

        if (opponentId != null && playerModifiersData.containsKey(opponentId)) {
          final oppModifiers =
              playerModifiersData[opponentId] as Map<dynamic, dynamic>? ?? {};
          for (String key in opponentModifiers.keys) {
            // FIX: Use sanitized key to look up in Firebase data
            String sanitizedKey = _sanitizeModifierForFirebase(key);
            if (oppModifiers.containsKey(sanitizedKey)) {
              opponentModifiers[key] = oppModifiers[sanitizedKey] as bool? ?? false;
            }
          }
        }

        // Check for timeout penalty first to determine if opponent prize decrease is due to penalty
        final lastTimeoutPenalty =
            data['lastTimeoutPenalty'] as Map<dynamic, dynamic>?;
        final isOpponentTimeoutPenalty = lastTimeoutPenalty != null &&
            lastTimeoutPenalty['timeoutPlayer'] == opponentId;

        // Update OPPONENT display based on sizes
        if (opponentId != null) {
          final opponentHandSize =
              handSizes[opponentId] as int? ?? opponentHand.length;
          final opponentPrizeCount =
              prizeCardCounts[opponentId] as int? ?? opponentPrizeCards.length;
          final opponentDrawSize =
              drawPileSizes[opponentId] as int? ?? opponentDrawPile.length;
          // Check if opponent won a prize card (their count decreased) before updating
          final previousOpponentPrizeCount = opponentPrizeCards.length;
          final opponentCountDecreased =
              opponentPrizeCount < previousOpponentPrizeCount;

          // Only treat as "opponent won prize" if count decreased AND it's NOT a timeout penalty
          final opponentWonPrize =
              opponentCountDecreased && !isOpponentTimeoutPenalty;

          // FIXED: Only update if sizes changed to prevent unnecessary rebuilds
          if (opponentHand.length != opponentHandSize) {
            opponentHand = List.generate(opponentHandSize, (_) => 'cardback');
          }

          // CRITICAL: Handle player benefiting from opponent timeout BEFORE updating prize counts
          // This ensures animation/sound triggers even if prize count hasn't updated yet
          if (isOpponentTimeoutPenalty) {
            final String penaltyId = (lastTimeoutPenalty['id'] != null)
                ? lastTimeoutPenalty['id'].toString()
                : lastTimeoutPenalty.toString();

            if (!processedTimeoutPenalties.contains(penaltyId)) {
              processedTimeoutPenalties.add(penaltyId);
              print('DEBUG: Opponent timeout detected! Triggering win animation and sound.');

              // Trigger player win shine animation and play win sound
              setState(() {
                _showPrizeWinShine = true;
              });

              Future.delayed(const Duration(milliseconds: 100), () {
                if (mounted) {
                  playerValidPlaysCount++; // Increment counter when opponent times out
                  playPrizeCardSound(); // Use player's win sound
                }
              });

              Future.delayed(const Duration(milliseconds: 800), () {
                if (mounted) {
                  setState(() {
                    _showPrizeWinShine = false;
                  });
                }
              });
            }
          }

          if (opponentPrizeCards.length != opponentPrizeCount) {
            // Handle normal opponent wins (non-timeout)
            if (opponentWonPrize) {
              // Only play sound if opponent still has prize cards left (not the final one)
              if (opponentPrizeCount > 0) {
                final lastMove = activityLogData.isNotEmpty
                    ? activityLogData.last.toString()
                    : '';
                final charmedWin = lastMove.contains('(Charmed!)');
                Future.delayed(const Duration(milliseconds: 100), () {
                  playOpponentPrizeCardSound(charmed: charmedWin);
                });
              }
              // Trigger opponent win shine animation for multiplayer
              _showOpponentWinShine = true;
              Future.delayed(const Duration(milliseconds: 800), () {
                if (mounted) {
                  setState(() {
                    _showOpponentWinShine = false;
                  });
                }
              });
            }

            opponentPrizeCards =
                List.generate(opponentPrizeCount, (_) => 'cardback');
          }
  if (opponentDrawPile.length != opponentDrawSize) {
    opponentDrawPile =
        List.generate(opponentDrawSize, (_) => 'cardback');
  }
}

        // FIXED: Critical turn management - only act on actual turn changes
        if (!gameOver) {
          if (isPlayerTurn && !wasMyTurn) {
            // Turn switched TO me
            message = "Your turn!";
            turnTimer?.cancel();
            startTimer();
            clearSelections();
          } else if (!isPlayerTurn && wasMyTurn) {
            // Turn switched AWAY from me
            message = "Opponent's turn!";
            turnTimer?.cancel();
            _openingDealGate?.cancel();
            _syncChaoticTimer();
            clearSelections();
            activePlayerModifier = null;
            activePlayerModifierIndex = null;
            showModifierSelection = false;

            // NEW: Close ace dialog if it's open
            if (_aceDialogOpen && mounted) {
              Navigator.of(context).pop(); // Close the dialog
              _aceDialogOpen = false;
            }
          } else if (isPlayerTurn &&
              (turnTimer == null || !turnTimer!.isActive)) {
            // I still have turn but timer isn't running
            message = "Your turn!";
            startTimer();
            clearSelections();
          } else if (!isPlayerTurn) {
            message = "Opponent's turn!";
          } else {
          }
        }

        // Check for win conditions
        if (!gameOver) {
          checkForWin();
        }
      });

      // Add debug logging for modifier state
    } catch (e) {
    }
  }

// Helper method to compare lists efficiently
  bool _listsEqual<T>(List<T> list1, List<T> list2) {
    if (list1.length != list2.length) return false;
    for (int i = 0; i < list1.length; i++) {
      if (list1[i] != list2[i]) return false;
    }
    return true;
  }

  void _handleGameOverFromFirebase(Map<dynamic, dynamic> data) {
  final winner = data['winner'] as String?;
  final winnerMessage = data['winnerMessage'] as String?;

  // First, ensure game over state is set for both players
  if (!gameOver) {
    final localWin = winner == playerId;
    setState(() {
      gameOver = true;
      this.winner = localWin ? 'player' : 'opponent';
      message = winnerMessage ??
          (localWin ? "You win!" : "Opponent wins!");
      isPlayerTurn = false;
      // Count multiplayer W/L if checkForWin did not already run locally.
      if (localWin) {
        multiplayerWins += 1;
      } else {
        multiplayerLosses += 1;
        winStreak = 0;
      }
      clearSelections();
    });
    turnTimer?.cancel();
    _savePlaymatProgress();

    Future.delayed(const Duration(milliseconds: 100), () {
      if (localWin) {
        playGameWinSound();
      } else {
        playGameLossSound();
      }
    });
  }

  // FIX: Sync win streaks IMMEDIATELY when game ends, before checking rematch status
  final winStreaksData = data['winStreaks'] as Map<dynamic, dynamic>? ?? {};
  final matchWinsGameOver = data['matchWins'] as Map<dynamic, dynamic>? ?? {};
  if (winStreaksData.isNotEmpty || matchWinsGameOver.isNotEmpty) {
    setState(() {
      for (var entry in winStreaksData.entries) {
        multiplayerWinStreaks[entry.key as String] = entry.value as int? ?? 0;
      }
      for (var entry in matchWinsGameOver.entries) {
        multiplayerMatchWins[entry.key as String] = entry.value as int? ?? 0;
      }
      // Update the local winStreak variable that the UI displays
      // but DO NOT treat multiplayer streaks as global progress for
      // high-score or unlocking cardbacks. High score is only updated
      // from single-player (non-human) wins.
      if (playerId != null && multiplayerWinStreaks.containsKey(playerId)) {
        winStreak = multiplayerWinStreaks[playerId]!;
      }
    });
  }

  // Handle rematch requests - but don't change gameOver state until both players are ready
  final rematchRequests =
      data['rematchRequests'] as Map<dynamic, dynamic>? ?? {};

  print('DEBUG GAMEOVER: Processing rematch. rematchRequests=$rematchRequests, playerId=$playerId, gameOver=$gameOver, isHost=$isHost');

  // If this player hasn't requested rematch yet, don't process other player's request
  if (!rematchRequests.containsKey(playerId)) {
    print('DEBUG GAMEOVER: Early return - this player hasnt requested rematch yet');
    return;
  }

  // Only proceed if both players have requested rematch
  if (rematchRequests.length == 2 && gameOver) {
    print('DEBUG GAMEOVER: Both players requested rematch!');
    
    // CRITICAL: Check if we're already initializing a rematch to prevent double-processing
    if (_isInitializingRematch) {
      print('DEBUG GAMEOVER: Already initializing rematch, skipping');
      return;
    }
    
    // Get who went first last game and alternate
    final lastFirstPlayer = data['firstPlayer'] as String?;
    final nextFirstPlayer =
        (lastFirstPlayer == playerId) ? opponentId : playerId;
    print('DEBUG GAMEOVER: lastFirstPlayer=$lastFirstPlayer, nextFirstPlayer=$nextFirstPlayer');

    if (isHost) {
      print('DEBUG GAMEOVER: Host starting rematch initialization');
      // Set flag to prevent double-processing
      _isInitializingRematch = true;
      
      // CRITICAL: Clear waiting flag IMMEDIATELY to prevent race condition
      // The Firebase listener might trigger before .then() runs, causing double-processing
      _waitingForRematch = false;
      
      // Host initializes the new game
      _resetGameState();
      // Clear hands so they get re-populated from Firebase
      playerHand = [];
      playerPrizeCards = [];
      playerDrawPile = [];
      opponentHand = [];
      opponentPrizeCards = [];
      opponentDrawPile = [];
      opponentActualHand = [];
      opponentActualDrawPile = [];
      // Increment game session ID to trigger animations
      _gameSessionId++;
      
      print('DEBUG GAMEOVER: Host calling _initializeCompleteGameState');
      _initializeCompleteGameState(nextFirstPlayer).then((_) {
        print('DEBUG GAMEOVER: _initializeCompleteGameState completed, mounted=$mounted');
        // Clear the initialization flag
        _isInitializingRematch = false;
        
        if (mounted) {
          setState(() {
            // Always ensure these are in correct state for new game
            gameOver = false;
            waitingForOpponent = false;
            _waitingForRematch = false;
            showInitialOverlay = false; // Ensure overlay is hidden for rematch
            
            // Only set turn message if not already set
            if (message.isEmpty || message.contains('Waiting') || message.contains('Starting')) {
              message = (nextFirstPlayer == playerId)
                  ? "Your turn!"
                  : "Opponent's turn!";
            }
            isPlayerTurn = (nextFirstPlayer == playerId);
          });
          print('DEBUG GAMEOVER: Host setState complete, isPlayerTurn=$isPlayerTurn');
          
          // Start timer if it's our turn and timer isn't already running
          if (nextFirstPlayer == playerId && (turnTimer == null || !turnTimer!.isActive)) {
            print('DEBUG GAMEOVER: Host starting timer');
            startTimer();
          }
        }
      }).catchError((error) {
        print('DEBUG GAMEOVER: _initializeCompleteGameState error: $error');
        // Clear the initialization flag on error too
        _isInitializingRematch = false;
        // Reset waiting state on error
        if (mounted) {
          setState(() {
            _waitingForRematch = false;
            gameOver = true; // Restore game over state on error
            message = "Failed to start new game";
          });
        }
      });
    } else {
      // Non-host waits for host to initialize, but doesn't change gameOver yet
      print('DEBUG GAMEOVER: Non-host setting _waitingForRematch = true');
      setState(() {
        _waitingForRematch = true;
        message = "Starting new game...";
      });

      // The actual game state change will come through the normal Firebase listener
      // when the host updates the game state to 'playing'
    }
  }
  print('DEBUG GAMEOVER: Exiting _handleGameOverFromFirebase');
}

// Also add this helper method to handle the transition from waiting to playing
  void _handleRematchStart(String nextFirstPlayer) {
    print('DEBUG _handleRematchStart: Called with nextFirstPlayer=$nextFirstPlayer, mounted=$mounted, _waitingForRematch=$_waitingForRematch, gameOver=$gameOver, field.isEmpty=${field.isEmpty}');
    if (!mounted) {
      print('DEBUG _handleRematchStart: Early return - not mounted');
      return;
    }
    
    // Only proceed if we were waiting for rematch OR if we're stuck in gameOver with stale data
    final shouldTransition = _waitingForRematch || (gameOver && field.isEmpty);
    if (!shouldTransition) {
      print('DEBUG _handleRematchStart: Early return - shouldTransition=$shouldTransition');
      return;
    }
    print('DEBUG _handleRematchStart: Proceeding with transition');
    
    // CRITICAL FIX: Reset local game state for non-host before processing new game
    // This clears old field, cards, modifiers, etc.
    field = [];
    _luckyAckedLogLength = -1;
    fieldPlayedByPlayer = [];
    activityLog.clear();
    fieldAceValue = null;
    fieldAceValueHistory.clear();
    clearSelections();
    playerMaxHandSize = 2;
    activePlayerModifier = null;
    activePlayerModifierIndex = null;
    showModifierSelection = false;
    
    // Clear hands so they get re-populated from Firebase
    playerHand = [];
    playerPrizeCards = [];
    playerDrawPile = [];
    opponentHand = [];
    opponentPrizeCards = [];
    opponentDrawPile = [];
    opponentActualHand = [];
    opponentActualDrawPile = [];
    
    // Increment game session ID to trigger animations
    _gameSessionId++;
    
    setState(() {
      gameOver = false;
      waitingForOpponent = false;
      _waitingForRematch = false;
      showInitialOverlay = false; // Ensure overlay is hidden for rematch
      message =
          (nextFirstPlayer == playerId) ? "Your turn!" : "Opponent's turn!";
      isPlayerTurn = (nextFirstPlayer == playerId);
    });

    if (nextFirstPlayer == playerId) {
      startTimer();
    }
  }

  Future<void> _updateFirebaseGameState() async {
    if (roomCode == null || playerId == null || _isUpdatingFirebase) return;

    try {
      _isUpdatingFirebase = true;

      // Generate activity message for this move
      String activityMessage;
      List<String> formattedCards = [];

      for (int i = 0; i < playedCards.length; i++) {
        String card = playedCards[i];
        String cardNum;

        if (card == 'a') {
          cardNum = fieldAceValue?.toString() ?? '14';
        } else {
          cardNum = cardValue(card).toString().replaceAll('.0', '');
        }

        if (i == 0) {
          formattedCards.add(cardNum);
        } else if (selectedOps.isNotEmpty && (i - 1) < selectedOps.length) {
          formattedCards.add('${selectedOps[i - 1]} $cardNum');
        } else {
          formattedCards.add('+ $cardNum');
        }
      }

      activityMessage = "$playerId played: ${formattedCards.join(' ')}";

      if (appliedModifier != null) {
        activityMessage += ' ($appliedModifier)';
      }

      activityMessage +=
          ' (${activityLogColor == Colors.greenAccent ? 'winning' : 'normal'})';
      // Lucky Mode: flag a Hexed or Charmed play so both players see it.
      final luckyTag = _luckyTag;
      if (luckyTag != null) activityMessage += ' ($luckyTag)';

      final DatabaseReference roomRef =
          FirebaseDatabase.instance.ref('rooms/$roomCode');

      // ENHANCED: Better retry logic with validation
      int maxRetries = 3;
      int retryDelay = 500;

      for (int attempt = 0; attempt < maxRetries; attempt++) {
        try {
          final result = await roomRef.runTransaction((Object? current) {
            if (current == null) {
              return Transaction.abort();
            }

            final data = current as Map<dynamic, dynamic>;
            final currentTurn = data['turn'] as String?;
            final currentGameState = data['gameState'] as String?;

            // CRITICAL: Enhanced validation
            if (currentTurn != playerId) {
              return Transaction.abort();
            }

            if (currentGameState == 'gameOver') {
              return Transaction.abort();
            }

            // Update all game state atomically
            data['field'] = List.from(field);
            data['activityLog'] = List.from(activityLog)..add(activityMessage);
            data['fieldAceValue'] = fieldAceValue;
            data['fieldAceValueHistory'] = _fieldAceValueHistoryForFirebase();

            // Initialize nested maps if they don't exist
            data['playerHands'] ??= {};
            data['playerPrizeCards'] ??= {};
            data['playerDrawPiles'] ??= {};
            data['handSizes'] ??= {};
            data['prizeCardCounts'] ??= {};
            data['drawPileSizes'] ??= {};
            data['maxHandSizes'] ??= {};
            data['playerModifiers'] ??= {};

            // Update player-specific data
            (data['playerHands'] as Map)[playerId!] = List.from(playerHand);
            (data['playerPrizeCards'] as Map)[playerId!] =
                List.from(playerPrizeCards);
            (data['playerDrawPiles'] as Map)[playerId!] =
                List.from(playerDrawPile);
            (data['handSizes'] as Map)[playerId!] = playerHand.length;
            (data['maxHandSizes'] as Map)[playerId!] = playerMaxHandSize;
            (data['prizeCardCounts'] as Map)[playerId!] =
                playerPrizeCards.length;
            (data['drawPileSizes'] as Map)[playerId!] = playerDrawPile.length;

            // Lucky Mode, Hexed: the opponent's prize cards drop, as a timeout does.
            if (_pendingOpponentPrizePenalty > 0 && opponentId != null) {
              final oppPrizes = List<dynamic>.from(
                  ((data['playerPrizeCards'] as Map)[opponentId] as List<dynamic>?) ?? const []);
              for (var i = 0; i < _pendingOpponentPrizePenalty && oppPrizes.isNotEmpty; i++) {
                oppPrizes.removeLast();
              }
              (data['playerPrizeCards'] as Map)[opponentId!] = oppPrizes;
              (data['prizeCardCounts'] as Map)[opponentId!] = oppPrizes.length;
            }

            // FIX: Sanitize modifier keys before saving to Firebase
            Map<String, bool> sanitizedModifiers = {};
            for (String key in playerModifiers.keys) {
              String sanitizedKey = _sanitizeModifierForFirebase(key);
              sanitizedModifiers[sanitizedKey] = playerModifiers[key] ?? false;
            }
            (data['playerModifiers'] as Map)[playerId!] = sanitizedModifiers;

            // Switch turn to opponent ONLY if game is still playing
            if (opponentId != null &&
                !gameOver &&
                currentGameState == 'playing') {
              data['turn'] = opponentId;
            }

            return Transaction.success(data);
          });

          if (result.committed) {

            // CRITICAL: Only update local state AFTER successful Firebase commit
            if (mounted) {
              setState(() {
                message = "Move sent - waiting for opponent...";
                isPlayerTurn = false; // This should now be reliable
              });
            }
            return; // Success, exit retry loop
          } else {

            if (attempt == maxRetries - 1) {
              throw Exception(
                  'Transaction failed to commit after $maxRetries attempts');
            }

            await Future.delayed(Duration(milliseconds: retryDelay));
            retryDelay *= 2;
          }
        } catch (e) {

          if (attempt == maxRetries - 1) {
            rethrow;
          }

          await Future.delayed(Duration(milliseconds: retryDelay));
          retryDelay *= 2;
        }
      }
    } catch (e) {

      // IMPROVED: Better error recovery
      if (mounted) {
        setState(() {
          message = "Connection issue - retrying...";
          // DON'T immediately restart turn - wait for recovery
        });

        // Attempt to recover by refreshing game state
        Future.delayed(Duration(seconds: 2), () {
          if (mounted && gameMode == 'human' && !gameOver) {
            _refreshGameStateFromFirebase();
          }
        });
      }
    } finally {
      _isUpdatingFirebase = false;
      appliedModifier = null;
      _luckyTag = null;
      _pendingOpponentPrizePenalty = 0;
    }
  }

// Add this helper method for recovery
  Future<void> _refreshGameStateFromFirebase() async {
    if (roomCode == null) return;

    try {
      final roomRef = FirebaseDatabase.instance.ref('rooms/$roomCode');
      final snapshot = await roomRef.get();

      if (snapshot.exists && mounted) {
        final data = snapshot.value as Map<dynamic, dynamic>;
        _updateGameFromFirebase(data);
      }
    } catch (e) {
      // If refresh fails, allow player to try again
      if (mounted) {
        setState(() {
          message = "Connection restored - your turn!";
          isPlayerTurn = true;
        });
        startTimer();
      }
    }
  }

  Future<void> _startRematch() async {
    print('DEBUG _startRematch: Called. roomCode=$roomCode, playerId=$playerId, opponentId=$opponentId, isHost=$isHost');

    if (roomCode == null || playerId == null || opponentId == null) {
      print('DEBUG _startRematch: Early return - missing roomCode/playerId/opponentId');
      return;
    }

    try {
      final DatabaseReference roomRef =
          FirebaseDatabase.instance.ref('rooms/$roomCode');

      // Mark this player as ready for rematch
      print('DEBUG _startRematch: Writing rematchRequest to Firebase for $playerId');
      await roomRef.child('rematchRequests').child(playerId!).set(true);
      print('DEBUG _startRematch: Firebase write complete');

      // Update UI to show waiting state
      setState(() {
        _waitingForRematch = true;
        message = "Waiting for opponent to start next game...";
      });
      print('DEBUG _startRematch: Set _waitingForRematch = true');

      // Note: The actual game state transition will be handled by _handleGameOverFromFirebase
      // when it detects both players have requested a rematch
    } catch (e) {
      setState(() {
        _waitingForRematch = false;
        message = "Failed to start rematch";
      });
    }
  }

  Future<void> _handleOpponentDisconnect() async {
    if (gameMode != 'human') return;
    
    // Don't show disconnect if we're intentionally leaving or never connected
    final shouldShowMessage = _hasEverConnected && !_isIntentionallyLeaving;

    // Cancel any active listeners/timers
    gameSubscription?.cancel();
    gameSubscription = null;
    quickMatchSubscription?.cancel();
    quickMatchSubscription = null;
    turnTimer?.cancel();

    // Stop any audio playback
    try {
      _audioPlayer.stop();
      _tapAudioPlayer.stop();
      _gameOverAudioPlayer.stop();
      _oppWinAudioPlayer.stop();
      _stopDealSound();
    } catch (e) {}

    // Close ace dialog if open
    if (_aceDialogOpen && mounted) {
      try {
        Navigator.of(context).pop();
      } catch (e) {}
      _aceDialogOpen = false;
    }

    // Attempt to remove the room from Firebase if it exists
    final String? rc = roomCode;
    if (rc != null) {
      try {
        await FirebaseDatabase.instance.ref('rooms/$rc').remove();
      } catch (e) {
        // ignore removal errors
      }
    }

    // Full state reset to show AI opponent game in background with initial overlay
    if (mounted) {
      setState(() {
        // Prevent AI from continuing and ensure gameMode is properly reset
        gameOver = true;
        isPlayerTurn = false;
        gameMode = 'ai'; // Explicitly reset to AI mode

        // Show initial overlay and clear transient UI state
        showInitialOverlay = true;
        showRoomSelection = false;
        showCreateRoom = false;
        showJoinRoom = false;
        isSearchingForGame = false;
        waitingForOpponent = false;
        message = '';
        clearSelections();
        activePlayerModifier = null;
        activePlayerModifierIndex = null;
        showModifierSelection = false;

        // Reset dynamic single-player state
        winStreak = 0;
        timerSeconds = 0;
        _isOpponentTurnRunning = false;
        // Reset playmat rotation to initial
        backgrounds = List<String>.of(GameVisuals.playmats);
        currentBackgroundIndex = 0;
        _gameSessionId = 0;
      });
    }

    // Reset connection tracking flags
    _hasEverConnected = false;
    _isIntentionallyLeaving = false;

    // Reset to initial overlay and multiplayer defaults
    _resetMultiplayerState();

    // Show a floating snackbar only if we were actually connected
    if (shouldShowMessage && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        GameVisuals.isTactile
            ? gameSnackBar('opponent left!', error: true)
            : SnackBar(
                content: Text('opponent left!', style: const TextStyle(fontFamily: GameVisuals.fontFamily)),
                behavior: SnackBarBehavior.floating,
                backgroundColor: Colors.black87,
                margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                elevation: 6,
                duration: const Duration(seconds: 2),
              ),
      );
    }

    // Reinitialize underlying game state so the initial overlay shows a fresh game
    _setupGame(rotateBackground: false);
  }

  void _setupMultiplayerGame() {
    // This method is now largely handled by Firebase initialization
    // Just reset local state
    try {

      _resetGameState();

      // CRITICAL: Don't set turn state here - let Firebase handle it
      // The turn state should come from Firebase listener
      message = "Waiting for game to start...";

      setState(() {});

    } catch (e) {
      setState(() {
        connectionStatus = 'Failed to setup game: $e';
        showRoomSelection = true;
      });
    }
  }

  // Update your room selection cancel logic
  void _cancelRoomSelection() {
    setState(() {
      showRoomSelection = false;
      connectionStatus = '';
    });

    // Resume AI game if we were in AI mode and the initial overlay is not shown
    if (_againstAi && !gameOver && !showInitialOverlay) {
      setState(() {
        message = isPlayerTurn ? "Your turn!" : "Opponent's turn!";
      });

      if (isPlayerTurn) {
        startTimer();
      }
    }
  }

// Update your _leaveRoom method to handle cleanup better
  void _leaveRoom() {
    // Set flag to prevent false disconnect messages
    _isIntentionallyLeaving = true;
    
    try {
      // Cancel timers and listeners
      turnTimer?.cancel();
      gameSubscription?.cancel();
      gameSubscription = null;

      // Remove from Firebase room
      if (roomCode != null && playerId != null) {
        final DatabaseReference roomRef =
            FirebaseDatabase.instance.ref('rooms/$roomCode');
        roomRef.child('players').child(playerId!).remove();
      }
    } catch (e) {
    } finally {
      _resetMultiplayerState();
      _resetToAIMode();
    }
  }

  // Centralized global exit handler used by persistent exit icon
  void _handleGlobalExit() {
    // Set flag to prevent false disconnect messages
    _isIntentionallyLeaving = true;
    
    try {
      turnTimer?.cancel();
      _openingDealGate?.cancel();
      _openingDealGate = null;
      gameSubscription?.cancel();
      gameSubscription = null;
      quickMatchSubscription?.cancel();
      quickMatchSubscription = null;
    } catch (e) {}

    // Stop any audio playback
    try {
      _audioPlayer.stop();
      _tapAudioPlayer.stop();
      _gameOverAudioPlayer.stop();
      _oppWinAudioPlayer.stop();
      _stopDealSound();
    } catch (e) {}

    // Close ace dialog if open
    if (_aceDialogOpen && mounted) {
      try {
        Navigator.of(context).pop();
      } catch (e) {}
      _aceDialogOpen = false;
    }

    // Update UI/state to reflect a full reset (like fresh app start)
    setState(() {
      // Prevent AI from continuing and ensure gameMode is properly reset
      gameOver = true;
      isPlayerTurn = false;
      gameMode = 'ai'; // Explicitly reset to AI mode

      // Show initial overlay and clear transient UI state
      showInitialOverlay = true;
      showUnlocks = false;
      showRoomSelection = false;
      showCreateRoom = false;
      showJoinRoom = false;
      isSearchingForGame = false;
      waitingForOpponent = false;
      message = '';
      clearSelections();
      activePlayerModifier = null;
      activePlayerModifierIndex = null;
      showModifierSelection = false;

      // Reset dynamic single-player state
      winStreak = 0;
      trialsStreak = 0;
      _trial = null;
      _trialB = null;
      _trialC = null;
      _trialsBriefing = false;
      _trialScoredWithMod = false;
      _trialFinalPlayOk = false;
      _trialModUsedThisTurn = false;
      _copycatUsedThisTurn = false;
      _shieldUsedThisTurn = false;
      _shieldBlocksOpponentPoint = false;
      _trialModRemaining = 0;
      _trialEquipPending = false;
      _trialWasCompleted = false;
      timerSeconds = 0;
      _isOpponentTurnRunning = false;
      // Reset playmat rotation to initial
      backgrounds = List<String>.of(GameVisuals.playmats);
      currentBackgroundIndex = 0;
      _gameSessionId = 0;
    });

    // Ensure Firebase connection is active after potentially extended offline arcade session
    try {
      FirebaseDatabase.instance.goOnline();
    } catch (e) {
      print('DEBUG: Error bringing Firebase online: $e');
    }

    // Ensure multiplayer cleanup and a fresh multiplayer-ready state
    _leaveRoom();
    _prepareForMultiplayer();
    // Reinitialize underlying game state so the initial overlay shows a fresh game
    _setupGame(rotateBackground: false);
  }

  // Update your _showGameModeSelection method
  void _showGameModeSelection() {
    turnTimer?.cancel();
    // Clear any stale Firebase listeners so quickplay after arcade (or any mode) gets live updates
    gameSubscription?.cancel();
    gameSubscription = null;
    quickMatchSubscription?.cancel();
    quickMatchSubscription = null;
    try {
      FirebaseDatabase.instance.goOnline();
    } catch (_) {}
    // Reset quickplay flags so next search can start the game when host sees 2 players
    _isInitializingNewGame = false;
    _isCreatingQuickMatchRoom = false;

    setState(() {
      showRoomSelection = true;
      isSearchingForGame = false; // Ensure Quick Play is visible no matter where user came from
      message = 'Game paused';
    });
  }

// Helper Methods
  List<String> _createFullDeck() {
    List<String> deck = [];
    for (var value in [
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
      'a'
    ]) {
      for (int i = 0; i < 5; i++) {
        // Changed from 4 to 5
        deck.add(value);
      }
    }
    deck.add('jkr');
    deck.add('jkr');
    deck.add('jkr');
    return deck;
  }

  void _assignRandomModifiers() {
    // Use arcade modifiers if in arcade mode, otherwise use all modifiers
    final modifierPool = (gameMode == 'arcade') ? arcadeModifiers : allModifiers;
    List<String> shuffledModifiers = List.from(modifierPool)..shuffle();

    playerAvailableModifiers = shuffledModifiers.take(3).toList();
    opponentAvailableModifiers = shuffledModifiers.skip(3).take(3).toList();

    // Reset modifier usage maps to only include assigned modifiers
    playerModifiers = {};
    opponentModifiers = {};

    for (String modifier in playerAvailableModifiers) {
      playerModifiers[modifier] = false;
    }

    for (String modifier in opponentAvailableModifiers) {
      opponentModifiers[modifier] = false;
    }
  }

  void _syncFieldOwnersToField() {
    if (fieldPlayedByPlayer.length > field.length) {
      fieldPlayedByPlayer = fieldPlayedByPlayer.sublist(0, field.length);
    }
    while (fieldPlayedByPlayer.length < field.length) {
      fieldPlayedByPlayer.add(false);
    }
  }

  bool _playerPlayedFieldCard(int index) =>
      index >= 0 && index < fieldPlayedByPlayer.length && fieldPlayedByPlayer[index];

  void _resetGameState() {
    _luckyAckedLogLength = -1;
    field = [];
    fieldPlayedByPlayer = [];
    activityLog.clear();
    fieldAceValue = null;
    fieldAceValueHistory.clear();
    gameOver = false;
    clearSelections();
    playerMaxHandSize = 2;
    activePlayerModifiers = [];
    activePlayerModifierIndices = [];
    _clearActiveModifierSelection();
    _modifierSlotsRevealed.clear();
    playerValidPlaysCount = 0; // Reset valid plays counter for new match

    // Reset modifiers for new game
    playerModifiers = {
      'mulligan': false,
      '2x': false,
      '+3': false,
      '+5': false,
      '-3': false,
      '-1': false,
      '+1': false,
      '+11': false,
      'draw1': false,
      '-0.5': false,
      'rewind': false,
    };

    opponentModifiers = {
      'mulligan': false,
      '2x': false,
      '+3': false,
      '+5': false,
      '-3': false,
      '-1': false,
      '+1': false,
      '+11': false,
      'draw1': false,
      '-0.5': false,
      'rewind': false,
    };

    // Assign random modifiers for new game
    _assignRandomModifiers();
  }

  @visibleForTesting
  void debugSatisfyTrialObjective() {
    _trialScoredWithMod = true;
    _trialFinalPlayOk = true;
  }

  @visibleForTesting
  void loadTrial(
    TrialSpec spec, {
    TrialSpec? extra,
    TrialSpec? extra2,
    int? streak,
    bool rotateBackground = false,
  }) {
    turnTimer?.cancel();
    _stopChaoticTimer();
    _openingDealGate?.cancel();
    _openingDealGate = null;
    _trialFirstClearShakeController.stop();
    _trialFirstClearShakeController.value = 0;
    final ids = [
      trialCompletionId(spec),
      if (extra != null) trialCompletionId(extra),
      if (extra2 != null) trialCompletionId(extra2),
    ].whereType<String>();
    final wasCompleted =
        ids.isNotEmpty && ids.every(completedTrials.contains);
    setState(() {
      if (streak != null) trialsStreak = streak;
      _trial = spec;
      _trialB = extra;
      _trialC = extra2;
      _trialScoredWithMod = false;
      _trialFinalPlayOk = false;
      _trialModUsedThisTurn = false;
      _copycatUsedThisTurn = false;
      _shieldUsedThisTurn = false;
      _shieldBlocksOpponentPoint = false;
      _trialModRemaining = 0;
      _trialEquipPending = false;
      _trialWasCompleted = wasCompleted;
      _trialFirstClearFill = false;
      _trialsBriefing = true;
      aiDifficulty = 3;
      gameMode = 'trials';
      showInitialOverlay = false;
      gameOver = false;
      winner = null;
      isPlayerTurn = true;
    });
    _setupGame(rotateBackground: rotateBackground);
  }

  /// Upcoming trial index for this begin: 1 on a fresh run, else completed wins + 1.
  int _upcomingTrialRound({required bool keepStreak}) =>
      keepStreak ? trialsStreak + 1 : 1;

  /// Dedicated 2X mode's every-5th milestone: three compatible trials at once.
  bool _shouldRollTrialTriple({required bool keepStreak}) =>
      _doubledTrialsMode &&
      _upcomingTrialRound(keepStreak: keepStreak) % 5 == 0;

  /// Dedicated 2X mode (non-milestone), or every 5th round of a regular streak.
  bool _shouldRollTrialPair({required bool keepStreak}) {
    if (_shouldRollTrialTriple(keepStreak: keepStreak)) return false;
    return _doubledTrialsMode ||
        _upcomingTrialRound(keepStreak: keepStreak) % 5 == 0;
  }

  void _beginTrial({required bool keepStreak, bool rotateBackground = false}) {
    var keep = keepStreak;
    // TEMP: jump straight to 2X trial #5 (triple) for playtesting.
    if (force2xTrialTriplePlaytest && !keep) {
      _doubledTrialsMode = true;
      trialsStreak = 4;
      keep = true;
    }
    final opening = !keep;
    final streakArg = keep ? null : 0;
    if (_shouldRollTrialTriple(keepStreak: keep)) {
      final trio = TrialSpec.roll3x(Random(), openingRun: opening);
      loadTrial(
        trio.$1,
        extra: trio.$2,
        extra2: trio.$3,
        streak: streakArg,
        rotateBackground: rotateBackground,
      );
      return;
    }
    if (_shouldRollTrialPair(keepStreak: keep)) {
      final pair = TrialSpec.roll2x(Random(), openingRun: opening);
      loadTrial(
        pair.$1,
        extra: pair.$2,
        streak: streakArg,
        rotateBackground: rotateBackground,
      );
      return;
    }
    loadTrial(
      TrialSpec.roll(Random(), openingRun: opening),
      streak: streakArg,
      rotateBackground: rotateBackground,
    );
  }

  @visibleForTesting
  void beginTrialForTest({required bool keepStreak}) =>
      _beginTrial(keepStreak: keepStreak);

  @visibleForTesting
  List<TrialSpec> get activeTrialsForTest => List.unmodifiable(_activeTrials);

  @visibleForTesting
  bool get doubledTrialsModeForTest => _doubledTrialsMode;

  @visibleForTesting
  void setDoubledTrialsModeForTest(bool enabled) => _doubledTrialsMode = enabled;

  void _setDoubledTrialsMode(bool enabled) {
    if (_doubledTrialsMode == enabled) return;
    MenuSound.play();
    setState(() => _doubledTrialsMode = enabled);
    _trials2xShakeController.forward(from: 0);
  }

  void _setTripledArcadeMode(bool enabled) {
    if (_tripledArcadeMode == enabled) return;
    MenuSound.play();
    setState(() => _tripledArcadeMode = enabled);
    _arcade3xShakeController.forward(from: 0);
  }

  /// Rolls a 3X Arcade face + tags from [base], or returns [base] unchanged.
  ({String card, Set<ArcadeGimmick> gimmicks}) _arcadeDealFrom(String base) {
    if (!_tripledArcadeMode || gameMode != 'arcade') {
      return (card: base, gimmicks: <ArcadeGimmick>{});
    }
    return rollArcadeDealtCard(base, Random());
  }

  Set<ArcadeGimmick> _playerArcadeTagsAt(int index) {
    if (index < 0 || index >= playerArcadeGimmicks.length) return const {};
    return playerArcadeGimmicks[index];
  }

  Set<ArcadeGimmick> _opponentArcadeTagsAt(int index) {
    if (index < 0 || index >= opponentArcadeGimmicks.length) return const {};
    return opponentArcadeGimmicks[index];
  }

  bool _arcadeTagsContain(List<Set<ArcadeGimmick>> tags, ArcadeGimmick g) =>
      tags.any((set) => set.contains(g));

  bool get _arcadeRushedInPlay =>
      _tripledArcadeMode &&
      gameMode == 'arcade' &&
      (_arcadeTagsContain(playerArcadeGimmicks, ArcadeGimmick.rushed) ||
          _arcadeTagsContain(opponentArcadeGimmicks, ArcadeGimmick.rushed));

  bool get _arcadeChaoticInPlay =>
      _tripledArcadeMode &&
      gameMode == 'arcade' &&
      (_arcadeTagsContain(playerArcadeGimmicks, ArcadeGimmick.chaotic) ||
          _arcadeTagsContain(opponentArcadeGimmicks, ArcadeGimmick.chaotic));

  Duration get _arcadeTickPeriod => _arcadeRushedInPlay
      ? const Duration(milliseconds: 500)
      : const Duration(seconds: 1);

  void _appendArcadeDealt(List<String> hand, List<Set<ArcadeGimmick>> tags, String base) {
    final dealt = _arcadeDealFrom(base);
    hand.add(dealt.card);
    tags.add(dealt.gimmicks);
  }

  void _removeArcadeHandAt(
    List<String> hand,
    List<Set<ArcadeGimmick>> tags,
    int index,
  ) {
    if (index < 0 || index >= hand.length) return;
    hand.removeAt(index);
    if (index < tags.length) tags.removeAt(index);
  }

  /// Inserts a dealt card at [index], keeping arcade tags aligned (safe when
  /// the tag list is empty outside 3X Arcade / after a clear).
  void _insertArcadeHandAt(
    List<String> hand,
    List<Set<ArcadeGimmick>> tags,
    int index,
    String base,
  ) {
    final dealt = _arcadeDealFrom(base);
    hand.insert(index, dealt.card);
    if (gameMode != 'arcade') return;
    while (tags.length < index) {
      tags.add({});
    }
    if (index <= tags.length) {
      tags.insert(index, dealt.gimmicks);
    } else {
      tags.add(dealt.gimmicks);
    }
  }

  @visibleForTesting
  bool get tripledArcadeModeForTest => _tripledArcadeMode;

  @visibleForTesting
  void setTripledArcadeModeForTest(bool enabled) => _tripledArcadeMode = enabled;

  @visibleForTesting
  List<Set<ArcadeGimmick>> get playerArcadeGimmicksForTest => playerArcadeGimmicks;

  void _dismissTrialsBriefing() {
    if (!_trialsBriefing) return;
    setState(() => _trialsBriefing = false);
    if (isPlayerTurn && !gameOver) startTimer();
    _syncChaoticTimer();
  }

  /// Adds two extra copies of a Charmed/Hexed/Chaotic/Rushed/Winged rank.
  /// Shared-pool deals (default / XL) rebuild both halves; player-only deck
  /// filters only boost the player's side. Parity-wide gimmicks are skipped.
  void _boostCardGimmickRankInDeal() {
    String? rank;
    for (final spec in _activeTrials) {
      rank = singleCardGimmickRank(spec);
      if (rank != null) break;
    }
    if (rank == null) return;

    final random = Random();
    final playerOnlyDeck = _activeTrials.any((s) =>
        s.kind == TrialKind.evens ||
        s.kind == TrialKind.odds ||
        s.kind == TrialKind.highs ||
        s.kind == TrialKind.lows ||
        s.kind == TrialKind.singleDigits);

    if (playerOnlyDeck) {
      playerDeck = withExtraRankCopies(playerDeck, rank, random: random);
      playerPrizeCards = playerDeck.sublist(0, 3);
      playerHand = playerDeck.sublist(3, 5);
      playerDrawPile = playerDeck.sublist(5);
      return;
    }

    final base = _activeTrials.any((s) => s.kind == TrialKind.xlCards)
        ? List<String>.from(fullDeck)
        : _createFullDeck();
    fullDeck = withExtraRankCopies(base, rank, random: random);
    playerDeck = fullDeck.sublist(0, 34);
    opponentDeck = fullDeck.sublist(34, 68);
    playerPrizeCards = playerDeck.sublist(0, 3);
    opponentPrizeCards = opponentDeck.sublist(0, 3);
    playerHand = playerDeck.sublist(3, 5);
    opponentHand = opponentDeck.sublist(3, 5);
    playerDrawPile = playerDeck.sublist(5);
    opponentDrawPile = opponentDeck.sublist(5);
    if (_againstAi) {
      opponentActualHand = List.from(opponentHand);
      opponentActualDrawPile = List.from(opponentDrawPile);
    }
  }

  void _applyTrialSetup() {
    final specs = _activeTrials;
    if (gameMode != 'trials' || specs.isEmpty) return;

    // Deck filters first (they re-deal from a custom deck).
    for (final spec in specs) {
      if (spec.kind == TrialKind.evens || spec.kind == TrialKind.odds) {
        playerDeck = parityDeck(evens: spec.kind == TrialKind.evens, random: Random());
        playerPrizeCards = playerDeck.sublist(0, 3);
        playerHand = playerDeck.sublist(3, 5);
        playerDrawPile = playerDeck.sublist(5);
      } else if (spec.kind == TrialKind.highs || spec.kind == TrialKind.lows) {
        playerDeck =
            spec.kind == TrialKind.highs ? highsDeck(Random()) : lowsDeck(Random());
        playerPrizeCards = playerDeck.sublist(0, 3);
        playerHand = playerDeck.sublist(3, 5);
        playerDrawPile = playerDeck.sublist(5);
      } else if (spec.kind == TrialKind.singleDigits) {
        playerDeck = singleDigitsDeck(Random());
        playerPrizeCards = playerDeck.sublist(0, 3);
        playerHand = playerDeck.sublist(3, 5);
        playerDrawPile = playerDeck.sublist(5);
      } else if (spec.kind == TrialKind.xlCards) {
        fullDeck = xlCardsDeck(Random());
        playerDeck = fullDeck.sublist(0, 34);
        opponentDeck = fullDeck.sublist(34, 68);
        playerPrizeCards = playerDeck.sublist(0, 3);
        opponentPrizeCards = opponentDeck.sublist(0, 3);
        playerHand = playerDeck.sublist(3, 5);
        opponentHand = opponentDeck.sublist(3, 5);
        playerDrawPile = playerDeck.sublist(5);
        opponentDrawPile = opponentDeck.sublist(5);
        if (_againstAi) {
          opponentActualHand = List.from(opponentHand);
          opponentActualDrawPile = List.from(opponentDrawPile);
        }
      } else if (spec.kind == TrialKind.binary) {
        final pair = binaryPairFor(spec.card);
        if (pair != null) {
          fullDeck = binaryDeck(pair.$1, pair.$2, Random());
          playerDeck = fullDeck.sublist(0, 34);
          opponentDeck = fullDeck.sublist(34, 68);
          playerPrizeCards = playerDeck.sublist(0, 3);
          opponentPrizeCards = opponentDeck.sublist(0, 3);
          playerHand = playerDeck.sublist(3, 5);
          opponentHand = opponentDeck.sublist(3, 5);
          playerDrawPile = playerDeck.sublist(5);
          opponentDrawPile = opponentDeck.sublist(5);
          if (_againstAi) {
            opponentActualHand = List.from(opponentHand);
            opponentActualDrawPile = List.from(opponentDrawPile);
          }
        }
      }
    }

    // Card gimmicks: +2 copies of the affected rank so they show up a bit more.
    _boostCardGimmickRankInDeal();

    // Stocks after decks so prize counts survive a custom deal.
    for (final spec in specs) {
      final playerStocks = playerStockCount(spec.kind);
      final opponentStocks = opponentStockCount(spec.kind);
      if (playerStocks != null) {
        playerPrizeCards = playerDeck.sublist(0, playerStocks);
        playerHand = playerDeck.sublist(playerStocks, playerStocks + 2);
        playerDrawPile = playerDeck.sublist(playerStocks + 2);
      }
      if (opponentStocks != null) {
        if (opponentPrizeCards.length > opponentStocks) {
          opponentPrizeCards = opponentPrizeCards.sublist(0, opponentStocks);
        } else if (opponentPrizeCards.length < opponentStocks) {
          opponentPrizeCards = opponentDeck.sublist(0, opponentStocks);
          opponentHand = opponentDeck.sublist(opponentStocks, opponentStocks + 2);
          opponentDrawPile = opponentDeck.sublist(opponentStocks + 2);
          if (_againstAi) {
            opponentActualHand = List.from(opponentHand);
            opponentActualDrawPile = List.from(opponentDrawPile);
          }
        }
      }
    }

    for (final spec in specs) {
      final modCount = trialModifierCount(spec.kind);
      if (modCount != null) {
        final pool = List<String>.from(trialModifierPool(spec.kind) ?? allModifiers)
          ..shuffle(Random());
        playerAvailableModifiers = pool.take(modCount).toList();
        opponentAvailableModifiers = pool.skip(modCount).take(modCount).toList();
        playerModifiers = {for (final m in playerAvailableModifiers) m: false};
        opponentModifiers = {for (final m in opponentAvailableModifiers) m: false};
      } else if (spec.kind == TrialKind.noModifiers) {
        playerAvailableModifiers = [];
        playerModifiers = {};
      } else if (spec.kind == TrialKind.oneStock) {
        playerAvailableModifiers = List<String>.filled(3, 'shield');
        playerModifiers = {'shield': false};
        _trialModRemaining = 3;
      } else if (spec.kind == TrialKind.xsMods) {
        playerAvailableModifiers = List<String>.from(TrialSpec.xsModifiers);
        playerModifiers = {for (final m in playerAvailableModifiers) m: false};
      } else if (spec.kind == TrialKind.modifierPoint && spec.modifier != null) {
        final modifier = spec.modifier!;
        final charges = scoreWithModCharges(modifier);
        playerAvailableModifiers = List<String>.filled(charges, modifier);
        playerModifiers = {modifier: false};
        _trialModRemaining = charges;
      }
    }

    for (final spec in specs) {
      final handSize = trialHandSize(spec.kind);
      if (handSize > 2) {
        playerMaxHandSize = handSize;
        while (playerHand.length < handSize && playerDrawPile.isNotEmpty) {
          playerHand.add(playerDrawPile.removeAt(0));
        }
        while (opponentHand.length < handSize && opponentDrawPile.isNotEmpty) {
          opponentHand.add(opponentDrawPile.removeAt(0));
          if (_againstAi && opponentActualDrawPile.isNotEmpty) {
            opponentActualHand.add(opponentActualDrawPile.removeAt(0));
          }
        }
      }
      if (usesSharedTrialClock(spec.kind)) {
        timerSeconds = trialClockSeconds(spec.kind);
      }
    }

  }

  /// Score-with-[mod] and 1-stock Shield share the multi-charge remaining counter.
  bool _isChargedTrialMod(String modifier) {
    if (gameMode != 'trials') return false;
    for (final spec in _activeTrials) {
      if (spec.kind == TrialKind.modifierPoint && modifier == spec.modifier) {
        return true;
      }
      if (spec.kind == TrialKind.oneStock && modifier == 'shield') return true;
    }
    return false;
  }

  void _markModifierUsed(String modifier) {
    if (_isChargedTrialMod(modifier)) {
      if (_trialModRemaining > 0) {
        _trialModRemaining--;
        _trialModUsedThisTurn = true;
      }
      playerModifiers[modifier] = _trialModRemaining <= 0;
      return;
    }
    playerModifiers[modifier] = true;
  }

  bool _modifierShownUsed(int index) {
    if (index < 0 || index >= playerAvailableModifiers.length) return false;
    final name = playerAvailableModifiers[index];
    if (_isChargedTrialMod(name)) {
      return index >= _trialModRemaining;
    }
    return playerModifiers[name] ?? false;
  }

  bool get _trialAllowsMatchingPlay =>
      gameMode == 'trials' &&
      _activeTrials.any((s) =>
          s.kind == TrialKind.matchingOnly ||
          s.kind == TrialKind.finishByMatching);

  bool _reachesFieldTarget(double result, double target) {
    return reachesFieldTarget(result, target, allowMatch: _trialAllowsMatchingPlay);
  }

  bool _trialAllowsPrize(String? modifier, List<String> ops, {FieldPlayRelation? relation}) {
    if (gameMode != 'trials' || _activeTrials.isEmpty) return true;
    return _activeTrials.every(
      (spec) => playGrantsTrialPrize(
        spec,
        modifier: modifier,
        ops: ops,
        relation: relation,
      ),
    );
  }

  /// How the play landed vs the prior field card (double / half / match).
  FieldPlayRelation? _playFieldRelation(
    List<String> playedCards,
    List<String> ops,
    String lastFieldCard,
    List<int> aceOverrides, {
    List<String> appliedModifiers = const [],
    int? lastFieldAceValue,
  }) {
    final values = <double>[];
    var aceIdx = 0;
    for (final card in playedCards) {
      if (card == 'a') {
        final aceValue = aceIdx < aceOverrides.length ? aceOverrides[aceIdx] : 14;
        values.add(cardValue('a', aceOverride: aceValue));
        aceIdx++;
      } else {
        values.add(cardValue(card));
      }
    }
    if (values.isEmpty) return null;
    var result = values[0];
    for (var i = 1; i < values.length; i++) {
      if (i - 1 < ops.length && ops[i - 1] == '+') {
        result += values[i];
      } else if (i - 1 < ops.length) {
        result -= values[i];
      }
    }
    final lastVal = lastFieldCard == 'a' && lastFieldAceValue != null
        ? cardValue('a', aceOverride: lastFieldAceValue)
        : cardValue(lastFieldCard);
    return fieldRelationWithModifiers(result, lastVal, appliedModifiers);
  }

  void _noteTrialPoint(
    int prizesBefore,
    String? modifier,
    List<String> cards,
    List<int> aceValues, {
    List<String> ops = const [],
    FieldPlayRelation? relation,
    List<String> appliedModifiers = const [],
  }) {
    if (gameMode != 'trials' || _activeTrials.isEmpty) return;
    for (final spec in _activeTrials) {
      if (spec.kind == TrialKind.modifierPoint &&
          (appliedModifiers.contains(spec.modifier) ||
              modifier == spec.modifier ||
              _trialModUsedThisTurn)) {
        _trialScoredWithMod = true;
      }
      if (spec.kind == TrialKind.finalCard) {
        if (scoringPlayUsesCard(spec, cards, aceValues)) {
          _trialFinalPlayOk = true;
        }
      } else if (isFinishConditionTrial(spec.kind) && playerPrizeCards.isEmpty) {
        _trialFinalPlayOk = finishPlaySatisfied(
          spec,
          modifier: appliedModifiers.isNotEmpty ? appliedModifiers.first : modifier,
          ops: ops,
          relation: relation,
        );
      }
      if (prizesBefore == 3 &&
          playerPrizeCards.length == 2 &&
          spec.kind == TrialKind.finalCard) {
        _trialEquipPending = true;
      }
    }
  }

  void _equipTrialCard() {
    final rank = _trialWhere((s) => s.kind == TrialKind.finalCard)?.card;
    if (rank == null || gameMode != 'trials') return;
    if (playerHand.contains(rank)) return;
    final fromDraw = playerDrawPile.indexOf(rank);
    if (fromDraw >= 0) {
      playerHand.add(playerDrawPile.removeAt(fromDraw));
    } else {
      playerHand.add(rank);
    }
    if (playerHand.length > playerMaxHandSize) playerMaxHandSize = playerHand.length;
  }

  /// After 1st/2nd Downscale point, next draw is high; after Upscale, next draw is low.
  /// Only reorders an existing matching card — never invents one.
  void _biasSizeTrialNextDraw(int prizesBefore) {
    final spec = _trialWhere((s) => s.kind == TrialKind.modifierPoint);
    if (gameMode != 'trials' || spec == null) return;
    if (!shouldBiasSizeTrialDraw(prizesBefore)) return;

    final bool Function(String) want;
    if (spec.modifier == 'downscale') {
      want = isDownscaleDrawBiasCard;
    } else if (spec.modifier == 'upscale') {
      want = isUpscaleDrawBiasCard;
    } else {
      return;
    }

    final idx = playerDrawPile.indexWhere(want);
    if (idx <= 0) return;
    final card = playerDrawPile.removeAt(idx);
    playerDrawPile.insert(0, card);
  }

  @visibleForTesting
  void biasSizeTrialNextDrawForTest(int prizesBefore) =>
      _biasSizeTrialNextDraw(prizesBefore);

  @visibleForTesting
  void applyHexedPenaltyForTest(List<String> cards, bool forPlayer) =>
      _applyHexedPenalty(cards, forPlayer: forPlayer);

  @visibleForTesting
  void applyCharmBonusForTest(List<String> cards, bool forPlayer) =>
      _applyCharmBonus(cards, forPlayer: forPlayer);

  @visibleForTesting
  Future<void> handleSwipeUpModifierForTest(String modifierType, {int? index}) =>
      _handleSwipeUpModifier(modifierType, index: index);

  @visibleForTesting
  Future<void> handleWingedMulliganForTest(int index) =>
      _handleWingedCardMulligan(index);

  @visibleForTesting
  Future<void> handleArcadeCardShuffleForTest(int index) async =>
      _handleArcadeCardShuffle(index);

  @visibleForTesting
  bool cardIsWingedForTest(String card) => _cardIsWinged(card);

  @visibleForTesting
  bool opponentWingedMulliganAtForTest(int index) =>
      _opponentWingedMulliganAt(index);

  @visibleForTesting
  List<Map<String, dynamic>> aiCollectValidPlaysForTest([String? modifier]) =>
      _aiCollectValidPlays(modifier);

  @visibleForTesting
  List<Map<String, dynamic>> aiPreparePlaysWithWingedForTest(
          [String? modifier]) =>
      _aiPreparePlaysWithWinged(modifier);

  @visibleForTesting
  Color get playSelectionBorderForTest => _playSelectionBorder;

  @visibleForTesting
  Color get playModifierSelectedBorderForTest => _playModifierSelectedBorder;

  @visibleForTesting
  bool tryAwardOpponentPrizeForTest({List<String>? charmCards}) =>
      _tryAwardOpponentPrize(charmCards: charmCards);

  @visibleForTesting
  bool get shieldBlocksOpponentPointForTest => _shieldBlocksOpponentPoint;

  /// Hexed (trial or Lucky Mode): playing the cursed card without a successful
  /// double/half hands the OTHER side a point (one of their prize cards is
  /// removed), for the player and the opponent alike. If that was their last
  /// prize card, checkForWin() ends the game on the spot. The very first play
  /// has no target to hit, so it never reaches here. In a Lucky Mode room the
  /// opponent's side of this is written to Firebase with the move.
  void _applyHexedPenalty(List<String> cards, {required bool forPlayer}) {
    final hexed = _activeHexedRank;
    if (hexed == null || !cards.contains(hexed)) return;
    final victimGains = forPlayer ? opponentPrizeCards : playerPrizeCards;
    if (victimGains.isEmpty) return;
    victimGains.removeLast();
    HapticFeedback.heavyImpact();
    if (gameMode == 'human') {
      // Tag stays on the Firebase move for opponent SFX; stripped from dialogue.
      _luckyTag = 'Hexed!';
      _pendingOpponentPrizePenalty++;
    }
    // Same cue as a normal point, but not on the final prize card (the win/loss
    // sound covers that). Keep playerValidPlaysCount in step so 4-stock games
    // still go winplay → winplay2 → … → gamewin.
    if (forPlayer) {
      if (opponentPrizeCards.isNotEmpty) playOpponentPrizeCardSound();
    } else if (playerPrizeCards.isNotEmpty) {
      playerValidPlaysCount++;
      playPrizeCardSound();
    }
    setState(() {
      if (forPlayer) {
        _showOpponentWinShine = true;
      } else {
        _showPrizeWinShine = true;
      }
    });
    Future.delayed(const Duration(milliseconds: 800), () {
      if (!mounted) return;
      setState(() {
        _showOpponentWinShine = false;
        _showPrizeWinShine = false;
      });
    });
  }

  /// Charmed (trial or Lucky Mode): a scoring play with the blessed card is
  /// worth 2 points, so a second prize card goes. Same for the player and the
  /// opponent. Call it right after the normal prize card is removed.
  void _applyCharmBonus(List<String> cards, {required bool forPlayer}) {
    final charmed = _activeCharmedRank;
    if (charmed == null || !cards.contains(charmed)) return;
    final prizes = forPlayer ? playerPrizeCards : opponentPrizeCards;
    if (prizes.isEmpty) return;
    prizes.removeLast();
    if (gameMode == 'human') {
      // Tag stays on the Firebase move for opponent SFX; stripped from dialogue.
      _luckyTag = 'Charmed!';
    }
  }
  bool _trialObjectiveMet() {
    if (_activeTrials.isEmpty) return true;
    return _activeTrials.every(
      (spec) => trialObjectiveMet(
        spec,
        scoredWithMod: _trialScoredWithMod,
        finalPlayOk: _trialFinalPlayOk,
      ),
    );
  }

  /// The trial label with any card value deep purple and any mod value deep
  /// orange; the rest inherits the surrounding text style.
  TextSpan _trialLabelSpanFor(TrialSpec? spec) {
    final parts = spec?.labelParts;
    if (spec == null || parts == null) return TextSpan(text: spec?.label ?? '');
    return TextSpan(children: [
      TextSpan(text: parts.prefix),
      TextSpan(
        text: parts.value,
        style: TextStyle(color: parts.isMod ? Colors.deepOrange : Colors.deepPurple),
      ),
    ]);
  }

  TextSpan _trialLabelSpan({bool plusSeparator = false}) {
    final specs = _activeTrials;
    if (specs.isEmpty) return const TextSpan(text: '');
    if (specs.length == 1) return _trialLabelSpanFor(specs.first);
    final sep = plusSeparator
        ? TextSpan(
            text: '\n+\n',
            style: TextStyle(
              color: GameVisuals.isTactile
                  ? TactilePalette.ink.withValues(alpha: 0.4)
                  : Colors.white54,
              fontWeight: FontWeight.w700,
            ),
          )
        : const TextSpan(text: '\n');
    return TextSpan(children: [
      for (var i = 0; i < specs.length; i++) ...[
        if (i > 0) sep,
        _trialLabelSpanFor(specs[i]),
      ],
    ]);
  }

  Widget _buildTrialsBriefing(bool isMobile) {
    final multi = _activeTrials.length > 1;
    final triple = _activeTrials.length >= 3;
    final body = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text.rich(
          _trialLabelSpan(plusSeparator: multi),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: GameVisuals.fontFamily,
            fontSize: isMobile
                ? (triple ? 20 : (multi ? 24 : 28))
                : (triple ? 24 : (multi ? 28 : 34)),
            height: multi ? 1.25 : 1.05,
            fontWeight: FontWeight.w800,
            color: TactilePalette.ink,
          ),
        ),
        const SizedBox(height: 18),
        TactileSlabButton(
          key: const ValueKey('tactile-trial-go'),
          label: 'Go',
          color: TactilePalette.trialsViolet,
          textColor: TactilePalette.ink,
          width: 180,
          height: 54,
          fontSize: 24,
          depth: 6,
          onPressed: _dismissTrialsBriefing,
        ),
      ],
    );
    if (!GameVisuals.isTactile) {
      return Positioned.fill(
        child: Container(color: Colors.black54, child: Center(child: body)),
      );
    }
    return _tactileModalFrame(
      isMobile: isMobile,
      scrim: GameVisuals.homeScrim,
      panelKey: const ValueKey('tactile-trial-briefing'),
      color: _trialWasCompleted ? TactilePalette.trialCompleteFill : TactilePalette.cream,
      child: body,
    );
  }

  Widget _buildUnlocksPage(bool isMobile) {
    const modAspect = 0.78;
    return Positioned.fill(
      child: Container(
        key: const ValueKey('tactile-unlocks-page'),
        color: GameVisuals.homeScrim,
        child: SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(isMobile ? 16 : 28, 12, isMobile ? 16 : 28, 12),
            child: SizedBox(
              height: MediaQuery.of(context).size.height - (isMobile ? 48 : 64),
              child: TactilePanel(
              child: Column(
                children: [
                  Text(
                    'Unlocks',
                    style: TextStyle(
                      fontFamily: GameVisuals.fontFamily,
                      fontSize: isMobile ? 28 : 34,
                      height: 1,
                      color: TactilePalette.ink,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _unlockTab('cardbacks', 'Cardbacks'),
                      const SizedBox(width: 8),
                      _unlockTab('cards', 'Cards'),
                      const SizedBox(width: 8),
                      _unlockTab('mods', 'Mods'),
                      const SizedBox(width: 8),
                      _unlockTab('playmats', 'Playmats'),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Expanded(child: _unlocksGrid(isMobile, modAspect)),
                  const SizedBox(height: 12),
                  TactileSlabButton(
                    key: const ValueKey('tactile-unlocks-close'),
                    label: 'Close',
                    color: TactilePalette.unlocksBlue,
                    textColor: TactilePalette.ink,
                    width: 160,
                    height: 48,
                    fontSize: 18,
                    depth: 6,
                    onPressed: () => setState(() => showUnlocks = false),
                  ),
                ],
              ),
            ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _unlockTab(String id, String label) {
    final selected = unlocksTab == id;
    return Expanded(
      child: GestureDetector(
        key: ValueKey('unlock-tab-$id'),
        onTap: () {
          MenuSound.play();
          setState(() => unlocksTab = id);
        },
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: selected ? TactilePalette.ink : TactilePalette.cream,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: TactilePalette.ink, width: 2.5),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: TextStyle(
                fontFamily: GameVisuals.fontFamily,
                fontSize: 13,
                height: 1,
                fontWeight: FontWeight.w800,
                color: selected ? TactilePalette.cream : TactilePalette.ink,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _unlocksGrid(bool isMobile, double modAspect) {
    late final int columns;
    late final double aspect;
    late final List<Widget> tiles;
    switch (unlocksTab) {
      case 'cards':
        columns = isMobile ? 4 : 7;
        aspect = kTactileCardAspect;
        tiles = [
          for (final rank in TrialSpec.uniqueCardRanks)
            _unlockChoice(
              id: 'card:$rank',
              tileKey: ValueKey('unlock-card-$rank'),
              unlocked: unlockedInversions.contains('card:$rank'),
              lockedMessage: 'Complete ${_cardTrialName(rank)} trial',
              lockedEmphasis: _cardTrialName(rank),
              onUnlocked: () => _toggleEquipped('card:$rank'),
              child: unlockedInversions.contains('card:$rank')
                  ? TactileCardFace(value: rank, isJoker: rank == 'jkr', inverted: true)
                  : const TactileLockedFace(),
            ),
        ];
      case 'playmats':
        columns = 3;
        aspect = kTactilePlaymatPreviewAspect;
        tiles = [
          for (var i = 0; i < GameVisuals.playmatRecolors.length; i++)
            GestureDetector(
              key: ValueKey('unlock-playmat-${i + 1}'),
              onTap: () {
                MenuSound.play();
                final asset = GameVisuals.playmatRecolors[i];
                if (!unlockedPlaymats.contains(asset)) {
                  _showPlaymatLocked(i);
                  return;
                }
                _togglePlaymat(asset);
              },
              child: unlockedPlaymats.contains(GameVisuals.playmatRecolors[i])
                  ? Stack(
                      fit: StackFit.expand,
                      children: [
                        TactilePlaymatPreview(asset: GameVisuals.playmatRecolors[i]),
                        if (enabledPlaymats.contains(GameVisuals.playmatRecolors[i]))
                          Positioned(
                            top: 2,
                            right: 2,
                            child: DecoratedBox(
                              decoration: const BoxDecoration(color: TactilePalette.cream, shape: BoxShape.circle),
                              child: Icon(
                                Icons.check_circle,
                                key: ValueKey('unlock-playmat-on-${i + 1}'),
                                color: TactilePalette.ink,
                                size: 21.6,
                              ),
                            ),
                          ),
                      ],
                    )
                  : const TactileLockedFace(aspect: kTactilePlaymatPreviewAspect),
            ),
        ];
      case 'mods':
        columns = 5;
        aspect = modAspect;
        tiles = [
          for (final modifier in TrialSpec.unlockModifiers)
            _unlockChoice(
              id: 'mod:$modifier',
              tileKey: ValueKey('unlock-mod-$modifier'),
              unlocked: unlockedInversions.contains('mod:$modifier'),
              lockedMessage: 'Complete ${_modTrialName(modifier)} trial',
              lockedEmphasis: _modTrialName(modifier),
              onUnlocked: () => _toggleEquipped('mod:$modifier'),
              child: unlockedInversions.contains('mod:$modifier')
                  ? TactileModifierFace(type: modifier, inverted: true)
                  : TactileLockedFace(aspect: modAspect),
            ),
        ];
      default:
        columns = isMobile ? 3 : 5;
        aspect = kTactileCardAspect;
        tiles = [
          for (final back in _cardbackUnlocks)
            _unlockChoice(
              id: 'back:${back.name}',
              tileKey: ValueKey('unlock-cardback-${back.name.toLowerCase()}'),
              unlocked: back.unlocked,
              lockedMessage: 'Reach a ${back.requirement} to unlock.',
              lockedEmphasis: back.requirement,
              onUnlocked: () => _selectCardback(back.name),
              child: back.unlocked
                  ? TactileCardBack(asset: back.asset)
                  : const TactileLockedFace(),
            ),
        ];
    }
    return GridView.count(
      crossAxisCount: columns,
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      childAspectRatio: aspect,
      children: tiles,
    );
  }

  String _cardTrialName(String rank) =>
      rank == 'a' ? 'Score with 1 or 14' : 'Score with ${cardLabel(rank, null)}';

  String _modTrialName(String modifier) =>
      modifier == 'shield' ? '1 stock' : 'Score with ${modifierLabel(modifier)}';

  List<({String name, String asset, String requirement, bool unlocked})> get _cardbackUnlocks => [
        for (final option in kCardbackOptions)
          (
            name: option.name,
            asset: option.asset,
            requirement: option.trialStreak != null
                ? '${option.trialStreak} Trial winstreak'
                : '${option.sharpStreak} winstreak',
            unlocked: cardbackUnlocked(option.name),
          ),
      ];

  Widget _unlockChoice({
    required String id,
    required Key tileKey,
    required bool unlocked,
    required String lockedMessage,
    required String lockedEmphasis,
    required VoidCallback onUnlocked,
    required Widget child,
  }) {
    final equipped = unlocked && (id.startsWith('back:')
        ? cardbackChoice == id.substring(5)
        : id.startsWith('mod:')
            ? equippedMod == id
            : equippedCard == id);
    return GestureDetector(
      key: tileKey,
      onTap: () {
        MenuSound.play();
        if (!unlocked) {
          final messenger = ScaffoldMessenger.of(context);
          messenger.hideCurrentSnackBar();
          messenger.showSnackBar(gameSnackBar(lockedMessage, emphasis: lockedEmphasis));
          return;
        }
        onUnlocked();
      },
      child: Stack(
        children: [
          child,
          if (equipped)
            Positioned(
              top: 0,
              right: 0,
              // Mods are drawn black, so their check is white to stay visible.
              child: Icon(
                Icons.check_circle,
                key: const ValueKey('unlock-equipped'),
                color: id.startsWith('mod:') ? Colors.white : TactilePalette.ink,
                size: 19.2,
              ),
            ),
        ],
      ),
    );
  }

  /// Lucky Mode's top-right chip: two effect lines, card values deep purple.
  Widget _buildLuckyChip() {
    const valueStyle = TextStyle(color: Colors.deepPurple);
    final spans = <InlineSpan>[];
    for (var i = 0; i < luckyEffects.length; i++) {
      if (i > 0) spans.add(const TextSpan(text: '\n'));
      final effect = luckyEffects[i];
      spans.add(TextSpan(text: effect.labelPrefix));
      spans.add(TextSpan(text: effect.labelValue, style: valueStyle));
    }
    return TactilePanel(
      key: const ValueKey('tactile-lucky-chip'),
      radius: 16,
      depth: 5,
      outline: 3,
      color: TactilePalette.cream,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 210),
        child: Text.rich(
          TextSpan(children: spans),
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontFamily: GameVisuals.fontFamily,
            fontSize: 13,
            height: 1.35,
            fontWeight: FontWeight.w800,
            color: TactilePalette.ink,
          ),
        ),
      ),
    );
  }

  /// The trial chip's dice: on a run's first game it re-rolls straight away;
  /// mid-streak it asks first, since a new trial starts a new run.
  void _onTrialDicePressed() {
    if (gameMode != 'trials' || _trial == null) return;
    if (trialsStreak == 0) {
      _rerollTrial();
      return;
    }
    _confirmNewTrialRun();
  }

  /// Rolls a fresh trial for a new run, avoiding the one already on screen.
  void _rerollTrial() {
    if (_doubledTrialsMode) {
      // Dice always starts a fresh run (round 1) — pair, not the every-5th triple.
      final current = {_trial?.label, _trialB?.label, _trialC?.label};
      var pair = TrialSpec.roll2x(Random(), openingRun: true);
      for (var i = 0;
          i < 12 &&
              current.contains(pair.$1.label) &&
              current.contains(pair.$2.label);
          i++) {
        pair = TrialSpec.roll2x(Random(), openingRun: true);
      }
      loadTrial(pair.$1, extra: pair.$2, streak: 0);
      return;
    }
    final current = _trial?.label;
    var spec = TrialSpec.roll(Random(), openingRun: true);
    for (var i = 0; i < 12 && spec.label == current; i++) {
      spec = TrialSpec.roll(Random(), openingRun: true);
    }
    loadTrial(spec, streak: 0);
  }

  /// The open "Start new run?" modal's context, so a game over behind it can
  /// close it and leave the game over screen showing.
  BuildContext? _newRunDialogContext;

  Future<void> _confirmNewTrialRun() async {
    if (_newRunDialogContext != null) return;
    // The clock keeps running while the question is open.
    final confirmed = await showTactileDialog<bool>(
      context: context,
      builder: (ctx) {
        _newRunDialogContext = ctx;
        return TactileConfirmDialog(
          title: 'Start new run?',
          confirmLabel: 'Start',
          onCancel: () => Navigator.of(ctx).pop(false),
          onConfirm: () => Navigator.of(ctx).pop(true),
        );
      },
    );
    _newRunDialogContext = null;
    if (!mounted || gameOver) return;
    if (confirmed == true) _rerollTrial();
  }

  /// Closes the "Start new run?" modal once the game has ended behind it.
  void _closeNewRunDialogIfGameOver() {
    final ctx = _newRunDialogContext;
    if (ctx == null || !gameOver) return;
    _newRunDialogContext = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (ctx.mounted) Navigator.of(ctx).pop(false);
    });
  }

  /// Seafoam when already cleared, or after a first-clear Victory fill.
  bool get _trialChipShowsComplete => _trialWasCompleted || _trialFirstClearFill;

  @visibleForTesting
  double get trialFirstClearShakeForTest => _trialFirstClearShakeController.value;

  void _playTrialFirstClearCelebration() {
    if (_trialWasCompleted || _trialFirstClearFill) return;
    setState(() => _trialFirstClearFill = true);
    _trialFirstClearShakeController.forward(from: 0);
  }

  Widget _buildTrialChip() {
    final multi = _activeTrials.length > 1;
    final triple = _activeTrials.length >= 3;
    final chip = TactilePanel(
      key: const ValueKey('tactile-trial-chip'),
      radius: 16,
      depth: 5,
      outline: 3,
      color: _trialChipShowsComplete
          ? TactilePalette.trialCompleteFill
          : TactilePalette.cream,
      // First clear: whole pill snaps to seafoam quickly.
      duration: _trialWasCompleted ? null : const Duration(milliseconds: 140),
      curve: Curves.easeOut,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: triple ? 188 : (multi ? 168 : 148),
        ),
        child: Text.rich(
          _trialLabelSpan(),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: GameVisuals.fontFamily,
            fontSize: triple ? 11 : (multi ? 12 : 13),
            height: multi ? 1.25 : 1.05,
            fontWeight: FontWeight.w800,
            color: TactilePalette.ink,
          ),
        ),
      ),
    );
    return AnimatedBuilder(
      animation: _trialFirstClearShakeController,
      builder: (context, child) {
        final t = _trialFirstClearShakeController.value;
        // A few soft wiggles that die out — ~1.2px peak.
        final damp = (1.0 - t).clamp(0.0, 1.0);
        final shakeX = t > 0 && t < 1 ? sin(t * pi * 5) * 1.2 * damp : 0.0;
        return Transform.translate(offset: Offset(shakeX, 0), child: child);
      },
      child: chip,
    );
  }

  void _resetMultiplayerState() {
    quickMatchSubscription?.cancel();
    quickMatchSubscription = null;
    gameSubscription?.cancel();
    gameSubscription = null;

    // Reset rematch initialization flag
    _isInitializingRematch = false;

    setState(() {
      roomCode = null;
      playerId = null;
      opponentId = null;
      isHost = false;
      waitingForOpponent = false;
      isSearchingForGame = false;
      connectionStatus = '';
      gameMode = 'ai';
      showRoomSelection = false;
      showInitialOverlay = true;
      _hasEverConnected = false;
      _isIntentionallyLeaving = false;
      _waitingForRematch = false;
      // Reset hand data
      opponentActualHand = [];
      opponentActualDrawPile = [];
      lastKnownOpponentHandSize = null;
      lastKnownOpponentDrawPileSize = null;
      // Reset multiplayer win streaks when leaving a session
      multiplayerWinStreaks = {};
      multiplayerMatchWins = {};
      playerCardbackAssets = {};
      playerEquippedCards = {};
      playerNames = {};
      roomLucky = false;
      luckyEffects = const [];
      _luckyTag = null;
      _pendingOpponentPrizePenalty = 0;
      _luckyAckedLogLength = -1;
    });
  }

// Defensive Helper Methods
  void safeRemoveFromHand(
      List<String> hand, List<int> indices, String handName) {
// Validate all indices before removing any
    for (int i = 0; i < indices.length; i++) {
      if (indices[i] < 0 || indices[i] >= hand.length) {
        return;
      }
    }

// Sort indices in descending order to avoid index shifting issues
    List<int> sortedIndices = List.from(indices)
      ..sort((a, b) => b.compareTo(a));

// Remove cards from hand
    for (int index in sortedIndices) {
      if (index >= 0 && index < hand.length) {
        hand.removeAt(index);
      } else {
        break;
      }
    }
  }

  T? safeListAccess<T>(List<T> list, int index, [String? listName]) {
    if (index < 0 || index >= list.length) {
      if (listName != null) {
      }
      return null;
    }
    return list[index];
  }

  bool validateSelections() {
    for (int i = 0; i < selectedIndices.length; i++) {
      if (selectedIndices[i] < 0 || selectedIndices[i] >= playerHand.length) {
        return false;
      }
    }

    int expectedOpsCount =
        selectedIndices.length > 1 ? selectedIndices.length - 1 : 0;
    if (selectedOps.length != expectedOpsCount) {
      return false;
    }

    return true;
  }

  void safeDrawCards(List<String> hand, List<String> drawPile, int targetSize,
      {bool forPlayer = true}) {
    final tags = forPlayer ? playerArcadeGimmicks : opponentArcadeGimmicks;
    while (hand.length < targetSize) {
      if (drawPile.isNotEmpty) {
        try {
          final base = drawPile.removeAt(0);
          if (gameMode == 'arcade' && _tripledArcadeMode) {
            _appendArcadeDealt(hand, tags, base);
          } else {
            hand.add(base);
            if (gameMode == 'arcade') tags.add({});
          }
        } catch (e) {
          break;
        }
      } else if (gameMode == 'arcade') {
        // Bottomless arcade deck: generate a random card from a fresh full deck
        final full = _createFullDeck();
        final base = full[Random().nextInt(full.length)];
        if (_tripledArcadeMode) {
          _appendArcadeDealt(hand, tags, base);
        } else {
          hand.add(base);
          tags.add({});
        }
      } else {
        break;
      }
    }
    // Keep tag lists aligned if a non-arcade path left them short.
    while (gameMode == 'arcade' && tags.length < hand.length) {
      tags.add({});
    }
  }

  void clearSelections() {
    selectedIndices.clear();
    selectedOps.clear();
  }

  bool isSelectionValidForPlay() {
    if (selectedIndices.isEmpty) return false;
    if (!selectedIndices.every((i) => i >= 0 && i < playerHand.length)) {
      return false;
    }
    if (selectedOps.length != selectedIndices.length - 1 &&
        selectedIndices.length > 1) {
      return false;
    }
    return true;
  }

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    // Initialize opponent data structures
    opponentActualHand = [];
    opponentActualDrawPile = [];
    opponentHand = [];
    opponentDrawPile = [];
    opponentPrizeCards = [];
    processedTimeoutPenalties = <String>{};
    
    // First-clear trial chip: subtle horizontal shake while the pill fills.
    _trialFirstClearShakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    );
    _trials2xShakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    );
    _arcade3xShakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    );

    // Initialize floating text animation controller
    _floatingTextController = AnimationController(
      duration: const Duration(milliseconds: 750),
      vsync: this,
    );
    _floatingTextScale = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _floatingTextController, curve: Curves.elasticOut),
    );
    _floatingTextOpacity = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(parent: _floatingTextController, curve: Curves.easeInOut),
    );
    
    // Initialize arcade score shake animation
    _scoreShakeController = AnimationController(
      duration: const Duration(milliseconds: 150),
      vsync: this,
    );
    _scoreShakeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _scoreShakeController, curve: Curves.elasticInOut),
    );
    
    // Initialize mulligan shake animation
    _mulliganShakeController = AnimationController(
      duration: const Duration(milliseconds: 170),
      vsync: this,
    );
    _mulliganShakeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _mulliganShakeController, curve: Curves.easeInOut),
    );
    
    // Initialize audio context and players so they inherit the configured audio context
    _initAudioPlayers(); // Allow mixing with other audio (e.g., Spotify)
    _loadHighScore();
    _loadUnlockedInversions();
    _loadTotalWins();
    _loadTrialStats();
    _loadArcadeHighScore();
    _loadArcadePlayerNickname();
    // Ensure unlocked flags are loaded before loading choice, then ensure unlocked
    // After loading the saved cardback choice, set the AI opponent cardback
    // to match the player's selected cardback so the initial overlay shows
    // the same visual immediately.
    _loadEnabledPlaymats();
    _loadUnlockedCardbacks().then((_) {
      _loadCardbackChoice().then((_) {
        _ensureCardbackUnlocked();
        setState(() {
          aiOpponentCardbackAsset = CardWidget.defaultCardBackAsset;
        });
      });
    });
    _loadVolumeSetting();
    _loadLuckyMode();
    // Load saved default difficulty and apply it to the selector immediately
    _loadDefaultDifficulty().then((_) {
      setState(() {
        aiDifficulty = defaultAiDifficulty;
      });
    });
    _setupGame(rotateBackground: false);
    // Check for tutorial after UI builds (first-time users start tutorial)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkTutorialStatus();
    });
  }

  bool _imagesPrecached = false;
  
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Precache operator images to prevent loading delay on mobile web
    if (!_imagesPrecached) {
      _imagesPrecached = true;
      precacheImage(const AssetImage('assets/images/plus.png'), context);
      precacheImage(const AssetImage('assets/images/minus.png'), context);
      precacheImage(const AssetImage('assets/images/equal.png'), context);
    }
  }

  Future<void> _preloadTapSound() async {
    try {
      await _tapAudioPlayer.setSource(AssetSource('sounds/tap.mp3'));
      await _tapAudioPlayer.setReleaseMode(ReleaseMode.stop);
    } catch (e) {
    }
  }

  Future<void> _configureLowLatencyAudio() async {
    try {
      await _tapAudioPlayer.setPlayerMode(PlayerMode.lowLatency);
    } catch (e) {
    }
  }

  /// Configure audio to mix with other apps (e.g., Spotify) instead of pausing them
  Future<void> _configureAudioSession() async {
    try {
      // Set global audio context to allow mixing with other audio sources
      final audioContext = AudioContext(
        iOS: AudioContextIOS(
          category: AVAudioSessionCategory.ambient, // Mixes with other audio
          options: {
            AVAudioSessionOptions.mixWithOthers,
          },
        ),
        android: AudioContextAndroid(
          isSpeakerphoneOn: false,
          audioMode: AndroidAudioMode.normal,
          stayAwake: false,
          contentType: AndroidContentType.music,
          usageType: AndroidUsageType.game,
          audioFocus: AndroidAudioFocus.none, // Don't request audio focus
        ),
      );
      await AudioPlayer.global.setAudioContext(audioContext);
    } catch (e) {
      // Silently handle - audio will still work, just might pause other apps
    }
  }

  @override
  void dispose() {
    _floatingTextController.dispose();
    _scoreShakeController.dispose();
    _mulliganShakeController.dispose();
    _trialFirstClearShakeController.dispose();
    _trials2xShakeController.dispose();
    _arcade3xShakeController.dispose();
    turnTimer?.cancel();
    _openingDealGate?.cancel();
    gameSubscription?.cancel();
    quickMatchSubscription?.cancel();
    roomCodeController.dispose();
    _audioPlayer.dispose();
    _gameOverAudioPlayer.dispose();
    _tapAudioPlayer.dispose();
    _oppWinAudioPlayer.dispose();
    _stopDealSound();
    if (InversionEquip.card == equippedCard) InversionEquip.card = null;
    if (InversionEquip.mod == equippedMod) InversionEquip.mod = null;
    HexedCard.rank = null;
    CharmedCard.rank = null;
    ChaoticCard.rank = null;
    RushedCard.rank = null;
    RushedCard.allOdds = false;
    WingedCard.rank = null;
    WingedCard.allEvens = false;
    _stopChaoticTimer();
    super.dispose();
  }

  Widget buildDifficultySelector({required bool isMobile}) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isMobile ? 6 : 8,
        vertical: isMobile ? 1 : 2, // REDUCED: was 3/4, now 1/2
      ),
      decoration: BoxDecoration(
        color: GameVisuals.hudChipFill,
        borderRadius: BorderRadius.circular(10),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.10),
            blurRadius: 3,
            offset: const Offset(1, 1),
          ),
        ],
        border: Border.all(
          color: GameVisuals.hudChipBorder,
          width: GameVisuals.hudChipBorderWidth,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.hdr_strong,
            color: GameVisuals.hudAccent,
            size: 15,
          ),
          SizedBox(width: isMobile ? 3 : 5),
          Text(
            ':',
            style: TextStyle(
              color: GameVisuals.hudTextDim,
              fontWeight: FontWeight.w500,
              fontSize: isMobile ? 9 : 11,
              letterSpacing: 0.7,
              fontFamily: GameVisuals.fontFamily,
              height: 1.0,
            ),
          ),
          SizedBox(width: isMobile ? 5 : 7),
          if (GameVisuals.isTactile)
            TactileMenuField<int>(
              key: const ValueKey('tactile-hud-difficulty'),
              value: aiDifficulty,
              items: const [
                TactileMenuItem(1, 'Dull'),
                TactileMenuItem(2, 'Keen'),
                TactileMenuItem(3, 'Sharp'),
              ],
              onSelected: (value) => setState(() => aiDifficulty = value),
              bareStyle: TextStyle(
                color: GameVisuals.hudText,
                fontWeight: FontWeight.w500,
                fontSize: 11,
                fontFamily: GameVisuals.fontFamily,
                height: 1.0,
              ),
            )
          else
          DropdownButton<int>(
  value: aiDifficulty,
  dropdownColor: GameVisuals.hudDropdownFill,
  style: TextStyle(
    color: GameVisuals.hudText,
    fontWeight: FontWeight.w500,
    fontSize: 11,
    fontFamily: GameVisuals.fontFamily,
    height: 1.0,
  ),
  underline: SizedBox.shrink(),
  icon: Icon(
    Icons.arrow_drop_down,
    color: GameVisuals.hudAccent,
    size: 15,
  ),
  isDense: true,
  // Remove isExpanded if you added it
  // Remove width: double.infinity from children
  items: const [
    DropdownMenuItem(
      value: 1,
      child: Text(
        'Dull',
        style: TextStyle(fontFamily: GameVisuals.fontFamily),
      ),
    ),
    DropdownMenuItem(
      value: 2,
      child: Text(
        'Keen',
        style: TextStyle(fontFamily: GameVisuals.fontFamily),
      ),
    ),
    DropdownMenuItem(
      value: 3,
      child: Text(
        'Sharp',
        style: TextStyle(fontFamily: GameVisuals.fontFamily),
      ),
    ),
  ],
  onChanged: (value) {
    setState(() {
      aiDifficulty = value!;
    });
  },
)
        ],
      ),
    );
  }

  // Home "How to Play" link. Classic shows it under the buttons; Tactile pins it
  // to the bottom of the screen like the mock.
  Widget _buildHowToPlayLink() {
    return GestureDetector(
  onTap: () {
    MenuSound.play();
    setState(() {
      showRules = !showRules;
    });
  },
  child: Container(
    padding: const EdgeInsets.symmetric(
      horizontal: 16,
      vertical: 8,
    ),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!GameVisuals.isTactile) SizedBox(width: 28),
        Text(
          'How to Play',
          style: TextStyle(
            color: GameVisuals.isTactile
                ? TactilePalette.cream
                : const Color.fromARGB(
                192, 242, 244, 255),
            shadows: GameVisuals.isTactile ? TactilePalette.outline(1.5) : null,
            fontFamily: GameVisuals.fontFamily,
            fontSize: GameVisuals.isTactile ? 16 : 14,
            fontWeight: FontWeight.w500,
            decoration: TextDecoration.underline,
            decorationColor: GameVisuals.isTactile
                ? TactilePalette.cream
                : const Color.fromARGB(180, 175, 182, 223)
                    .withOpacity(0.8),
          ),
        ),
        if (!GameVisuals.isTactile) const SizedBox(width: 8),
        if (!GameVisuals.isTactile) Icon(
          showRules
              ? Icons.expand_less
              : Icons.expand_more,
          color: Color.fromARGB(182, 77, 104, 255),
          size: 20,
        ),
      ],
    ),
  ),
);
  }

  // The expandable rules list opened by the How to Play link.
  Widget _buildRulesPanel({required bool isMobile}) {
    return AnimatedContainer(
  duration: const Duration(milliseconds: 300),
  curve: Curves.easeInOut,
  height: showRules ? null : 0,
  child: showRules
      ? Container(
          constraints: BoxConstraints(
            maxWidth: isMobile ? 300 : 400,
          ),
          padding: const EdgeInsets.all(16),
          margin: const EdgeInsets.symmetric(
              horizontal: 20),
          decoration: BoxDecoration(
            color: GameVisuals.isTactile
                ? TactilePalette.ink.withValues(alpha: 0.92)
                : Colors.black.withOpacity(0.3),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: GameVisuals.isTactile
                  ? TactilePalette.ink
                  : const Color.fromARGB(
                      255, 87, 111, 251)
                  .withOpacity(0.3),
              width: GameVisuals.isTactile ? 3 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment:
                CrossAxisAlignment.start,
            children: [
                _buildRuleItem(
                  'Take turns playing card(s)'),
                const SizedBox(height: 12),
                _buildRuleItem(
                  'Try to double or halve the last played card'),
                const SizedBox(height: 12),
                _buildRuleItem(
                  '+ or - cards for strategic plays'),
                const SizedBox(height: 12),
                _buildRuleItemWithAction('Play Tutorial', () {
                  setState(() => showInitialOverlay = false);
                  _initializeTutorial();
                }),
                const SizedBox(height: 12),
            ],
          ),
        )
      : const SizedBox.shrink(),
);
  }

  Widget buildWinStreak({required bool isMobile}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          Icons.content_cut_sharp,
          color: GameVisuals.streakIconColor,
          size: 18,
          shadows: GameVisuals.hudTextShadows,
        ),
        SizedBox(width: isMobile ? 4 : 6),
        Text(
          ': ${gameMode == 'trials' ? trialsStreak : winStreak}',
          style: TextStyle(
            fontFamily: GameVisuals.fontFamily,
            color: GameVisuals.streakColor,
            fontWeight: FontWeight.bold,
            fontSize: isMobile ? 16 : 18,
            shadows: GameVisuals.hudTextShadows,
          ),
        ),
      ],
    );
  }

Widget buildHighScore({required bool isMobile}) {
  return Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      Icon(
        Icons.cut_sharp,
        color: GameVisuals.highScoreColor,
        size: 18,
        shadows: GameVisuals.hudTextShadows,
      ),
      SizedBox(width: isMobile ? 4 : 6),
      Text(
        ': $highScore',
        style: TextStyle(
          fontFamily: GameVisuals.fontFamily,
          color: GameVisuals.highScoreColor,
          fontWeight: FontWeight.bold,
          fontSize: isMobile ? 16 : 18,
          shadows: GameVisuals.hudTextShadows,
        ),
      ),
    ],
  );
}

  void useMulliganModifier() async {
    if (!playerModifiers['mulligan']! && isPlayerTurn && !gameOver) {
      HapticFeedback.lightImpact();

      // Replace cards immediately while animation plays
      setState(() {
        _isMulliganAnimating = true;
        _shufflingCardIndex = 0; // Shake all cards in hand during mulligan

        // Mark mulligan as used
        _markModifierUsed('mulligan');

        // Put current hand back into draw pile
        playerDrawPile.addAll(playerHand);
        playerHand.clear();
        playerArcadeGimmicks.clear();

        // Shuffle draw pile
        playerDrawPile.shuffle(Random());

        // Draw 2 new cards
        safeDrawCards(playerHand, playerDrawPile, _baseHandSize);

        // Clear any current selections
        clearSelections();
        _clearActiveModifierSelection();

        // Add to activity log
        activityLog.add('You mulliganed');
        activityLogColor = Colors.blueAccent;
      });

      // Start shake animation
      _mulliganShakeController.repeat(reverse: true);

      // Wait for shake animation to play (200ms duration)
      await Future.delayed(const Duration(milliseconds: 200));

      // Stop shake animation
      _mulliganShakeController.stop();
      _mulliganShakeController.reset();

      setState(() {
        // End animation state
        _isMulliganAnimating = false;
        _shufflingCardIndex = null; // Clear the shuffling card index
      });
      _clampTimerForRushedHand();

      // Update Firebase if in multiplayer
      if (gameMode == 'human') {
        _updateFirebaseMulliganState();
      }

      playModifierSound();
    }
  }

// Add this new method
  Future<void> _updateFirebaseMulliganState() async {
    if (roomCode == null || playerId == null) return;

    try {
      final DatabaseReference roomRef =
          FirebaseDatabase.instance.ref('rooms/$roomCode');

      await roomRef.update({
        'playerHands/$playerId': List.from(playerHand),
        'playerDrawPiles/$playerId': List.from(playerDrawPile),
        'handSizes/$playerId': playerHand.length,
        'drawPileSizes/$playerId': playerDrawPile.length,
        'activityLog': List.from(activityLog)
          ..add('$playerId used mulligan mod'),
        'playerModifiers/$playerId': Map.from(playerModifiers),
      });
    } catch (e) {
    }
  }

  double applyValueModifiers(double baseValue) {
    final mods = _selectedPlayModifiers();
    if (mods.isEmpty) return baseValue;
    return applyModifierStack(baseValue, mods);
  }

  String _createPlayDescription(
      List<String> playedCards, List<String> ops, List<int> aceOverrides) {
    int aceOverrideIdx = 0;
    return 'You played ${playedCards.asMap().entries.map((entry) {
      int i = entry.key;
      String card = entry.value;
      String cardNum;
      if (card == 'a' &&
          aceOverrides.isNotEmpty &&
          aceOverrideIdx < aceOverrides.length) {
        cardNum = aceOverrides[aceOverrideIdx].toString();
        aceOverrideIdx++;
      } else {
        cardNum = cardValue(card).toString().replaceAll('.0', '');
      }
      if (i == 0) return cardNum;
      if (ops.isEmpty || (i - 1) >= ops.length || (i - 1) < 0) {
        return ' $cardNum';
      }
      return ' ${ops[i - 1]} $cardNum';
    }).join('')}';
  }

  bool _hasModifierCharge(String modifier) {
    if (_isChargedTrialMod(modifier)) {
      return _trialModRemaining > 0;
    }
    return !(playerModifiers[modifier] ?? true);
  }

  /// Opponent scores a point unless an active Shield blocks it for this turn.
  /// Returns true when a prize card was actually taken.
  bool _tryAwardOpponentPrize({List<String>? charmCards}) {
    if (opponentPrizeCards.isEmpty) return false;
    if (_shieldBlocksOpponentPoint) {
      _shieldBlocksOpponentPoint = false;
      activityLog.add('Shield!');
      activityLogColor = Colors.lightBlueAccent;
      return false;
    }
    opponentPrizeCards.removeLast();
    if (charmCards != null) {
      _applyCharmBonus(charmCards, forPlayer: false);
    }
    return true;
  }

  void _useCopycatModifier() {
    if (!_hasModifierCharge('copycat') || !isPlayerTurn || gameOver) return;
    if (field.isEmpty || _copycatUsedThisTurn || playerHand.length >= 3) return;

    HapticFeedback.lightImpact();
    final last = field.last;
    final copied = last == 'a' ? '${fieldAceValue ?? 14}' : last;

    setState(() {
      _markModifierUsed('copycat');
      _copycatUsedThisTurn = true;
      playerHand.add(copied);
      if (playerMaxHandSize < playerHand.length) {
        playerMaxHandSize = playerHand.length;
      }
      activityLog.add('Copycat copied $copied');
      activityLogColor = Colors.blueAccent;
    });
    _clampTimerForRushedHand();
    playModifierSound();
  }

  void _useDownscaleModifier() {
    if (!_hasModifierCharge('downscale') || !isPlayerTurn || gameOver) return;
    if (!playerHand.any(canDownscaleCard)) return;

    HapticFeedback.lightImpact();
    setState(() {
      _markModifierUsed('downscale');
      for (var i = 0; i < playerHand.length; i++) {
        final next = downscaleHandCard(playerHand[i]);
        if (next != null) playerHand[i] = next;
      }
      _aceValueFromHandSwipe.clear();
      activityLog.add('Downscaled high cards');
      activityLogColor = Colors.blueAccent;
    });
    playModifierSound();
  }

  void _useUpscaleModifier() {
    if (!_hasModifierCharge('upscale') || !isPlayerTurn || gameOver) return;
    if (!playerHand.any(canUpscaleCard)) return;

    HapticFeedback.lightImpact();
    setState(() {
      _markModifierUsed('upscale');
      for (var i = 0; i < playerHand.length; i++) {
        final next = upscaleHandCard(playerHand[i]);
        if (next != null) playerHand[i] = next;
      }
      _aceValueFromHandSwipe.clear();
      activityLog.add('Upscaled low cards');
      activityLogColor = Colors.blueAccent;
    });
    playModifierSound();
  }

  void _useDrawModifier() {
    if (!playerModifiers['draw1']! && isPlayerTurn && !gameOver) {
      HapticFeedback.lightImpact();

      setState(() {
        // Mark draw1 as used
        _markModifierUsed('draw1');

        // Draw 1 extra card if available
        if (playerDrawPile.isNotEmpty) {
          playerHand.add(playerDrawPile.removeAt(0));
          // Temporarily increase max hand size to accommodate the extra card
          playerMaxHandSize = _baseHandSize + 1;
        }

        // Add to activity log
        activityLog.add('You drew an extra card');
        activityLogColor = Colors.blueAccent;
      });
      _clampTimerForRushedHand();

      // Update Firebase if in multiplayer - ENHANCE THIS
      if (gameMode == 'human') {
        _updateFirebaseDraw1State();
      }

      playModifierSound();
    }
  }

// Add this new method
  Future<void> _updateFirebaseDraw1State() async {
    if (roomCode == null || playerId == null) return;

    try {
      final DatabaseReference roomRef =
          FirebaseDatabase.instance.ref('rooms/$roomCode');

      // FIX: Sanitize modifier keys before saving to Firebase
      Map<String, bool> sanitizedModifiers = {};
      for (String key in playerModifiers.keys) {
        String sanitizedKey = _sanitizeModifierForFirebase(key);
        sanitizedModifiers[sanitizedKey] = playerModifiers[key] ?? false;
      }

      await roomRef.update({
        'playerHands/$playerId': List.from(playerHand),
        'playerDrawPiles/$playerId': List.from(playerDrawPile),
        'handSizes/$playerId': playerHand.length,
        'maxHandSizes/$playerId': playerMaxHandSize,
        'drawPileSizes/$playerId': playerDrawPile.length,
        'activityLog': List.from(activityLog)..add('$playerId used draw mod'),
        'playerModifiers/$playerId': sanitizedModifiers,
      });
    } catch (e) {
    }
  }

  void _useRewindModifier() {
    if (!playerModifiers['rewind']! &&
        isPlayerTurn &&
        !gameOver &&
        field.length > 1) {
      HapticFeedback.lightImpact();

      setState(() {
        // Mark rewind as used
        _markModifierUsed('rewind');

        // Remove the last card from field
        field.removeLast();
        if (fieldPlayedByPlayer.isNotEmpty) fieldPlayedByPlayer.removeLast();

        // Remove the corresponding ace value from history
        if (fieldAceValueHistory.isNotEmpty) {
          fieldAceValueHistory.removeLast();
        }

        // Restore proper ace value if the new last card is an ace
        if (field.isNotEmpty && field.last == 'a') {
          // Find the ace value from history for this position
          if (fieldAceValueHistory.isNotEmpty) {
            fieldAceValue = fieldAceValueHistory.last;
          } else {
            fieldAceValue = null; // Fallback
          }
        } else {
          fieldAceValue = null;
        }

        // Add to activity log
        activityLog.add('You rewound the field');
        activityLogColor = Colors.blueAccent;
      });

      // Update Firebase if in multiplayer
      if (gameMode == 'human') {
        _updateFirebaseRewindState();
      }

      playModifierSound();
    }
  }

// Add this new method
  Future<void> _updateFirebaseRewindState() async {
    if (roomCode == null || playerId == null) return;

    try {
      final DatabaseReference roomRef =
          FirebaseDatabase.instance.ref('rooms/$roomCode');

      await roomRef.update({
        'field': List.from(field),
        'fieldAceValue': fieldAceValue,
        'fieldAceValueHistory': _fieldAceValueHistoryForFirebase(),
        'activityLog': List.from(activityLog)..add('$playerId used rewind mod'),
        'playerModifiers/$playerId': Map.from(playerModifiers),
      });
    } catch (e) {
    }
  }

  void _useModifier(String modifierType, {int? index}) {
    if (modifierType == 'mulligan') {
      useMulliganModifier();
    } else if (modifierType == 'copycat') {
      _useCopycatModifier();
    } else if (modifierType == 'downscale') {
      _useDownscaleModifier();
    } else if (modifierType == 'upscale') {
      _useUpscaleModifier();
    } else if (isAttachableModifier(modifierType)) {
      _selectValueModifier(modifierType, index: index);
    } else if (modifierType == 'draw1') {
      _useDrawModifier();
    } else if (modifierType == 'rewind') {
      _useRewindModifier();
    }
  }

Future<void> _handleSwipeUpModifier(String modifierType, {int? index}) async {
  if (!isPlayerTurn || gameOver || selectedIndices.isEmpty) return;
  if (!_canActivateModifier(modifierType)) return;
  
  // Add Firebase turn validation for multiplayer
  if (gameMode == 'human' && roomCode != null) {
    try {
      final snapshot = await FirebaseDatabase.instance
          .ref('rooms/$roomCode/turn')
          .get();
      final currentTurn = snapshot.value as String?;
      
      if (currentTurn != playerId) {
        setState(() {
          message = "Not your turn!";
        });
        return;
      }
    } catch (e) {
      return;
    }
  }

  // Handle instant-use modifiers (mulligan, draw1, rewind, copycat, size)
  if (['mulligan', 'draw1', 'rewind', 'copycat', 'downscale', 'upscale']
      .contains(modifierType)) {
    _useModifier(modifierType, index: index);
    return;
  }

  // Attachable mods (value + Shield): swipe selects then submits the play.
  if (isAttachableModifier(modifierType)) {
    _selectValueModifier(modifierType, index: index);
    await playSelectedCards();
  }
}

  void _selectValueModifier(String modifierType, {int? index}) {
    if (!_canActivateModifier(modifierType)) return;
    HapticFeedback.lightImpact();

    var selected = false;
    setState(() {
      final sameSlot = activePlayerModifier == modifierType &&
          (index == null || activePlayerModifierIndex == index);
      if (sameSlot) {
        _clearActiveModifierSelection();
      } else {
        activePlayerModifier = modifierType;
        activePlayerModifierIndex = index;
        showModifierSelection = true;
        selected = true;
      }
    });

    if (selected) {
      activityLog.add('Selected $modifierType mod');
      activityLogColor = Colors.blueAccent;
    } else {
      activityLog.add('Mod deselected');
      activityLogColor = Colors.white;
    }

    if (gameMode == 'human') {
      _updateFirebaseModifierState();
    }

    playModifierSound();
  }

  Future<void> _updateFirebaseModifierState() async {
    if (roomCode == null || playerId == null) return;

    try {
      final DatabaseReference roomRef =
          FirebaseDatabase.instance.ref('rooms/$roomCode');

      // Prepare updates based on which modifiers are used
      Map<String, dynamic> updates = {
        'playerModifiers/$playerId': Map.from(playerModifiers),
      };

      // Add activity log update
      if (activityLog.isNotEmpty) {
        updates['activityLog'] = List.from(activityLog);
      }

      // Add active modifier state
      if (activePlayerModifier != null) {
        updates['activeModifiers/$playerId'] = activePlayerModifier;
      } else {
        updates['activeModifiers/$playerId'] = null;
      }

      await roomRef.update(updates);
    } catch (e) {
    }
  }

  // ==================== TUTORIAL SYSTEM (from 8xtutorial reference) ====================

  Future<void> _checkTutorialStatus() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      hasCompletedTutorial = prefs.getBool('hasCompletedTutorial') ?? false;
      if (!hasCompletedTutorial && mounted) {
        _initializeTutorial(showSkipButton: false);
      }
    } catch (e) {
      hasCompletedTutorial = true;
    }
  }

  void _initializeTutorial({bool showSkipButton = true}) {
    turnTimer?.cancel();
    _openingDealGate?.cancel();
    _openingDealGate = null;
    setState(() {
      isTutorialActive = true;
      currentTutorialStep = 0;
      _tutorialShowSkipButton = showSkipButton;
      _tutorialStepTransitioning = false;
      gameMode = 'tutorial';
      showInitialOverlay = false;
      gameOver = false;
      isPlayerTurn = true;
      message = '';
      selectedIndices.clear();
      selectedOps.clear();
      activePlayerModifier = null;
      activePlayerModifierIndex = null;
      showModifierSelection = false;
      _tutorialTapSequence = 0;
      _swipingCardIndex = null;
      _swipeTiltAmount = 0.0;
      activityLog.clear();
      _firstCardPlayed = false;
      field = [];
      fieldPlayedByPlayer = [];
      _playerCardKeys.clear();
      for (int i = 0; i < 5; i++) {
        _playerCardKeys.add(GlobalKey());
      }
      playerAvailableModifiers = ['2x', '+3', '-1'];
      for (var mod in playerAvailableModifiers) {
        playerModifiers[mod] = true;
      }
      playerPrizeCards = ['prize', 'prize', 'prize'];
      opponentPrizeCards = ['prize', 'prize', 'prize'];
    });
    _applyTutorialStep();
  }

  void _applyTutorialStep() {
    if (currentTutorialStep >= tutorialSteps.length) {
      _completeTutorial();
      return;
    }
    final step = tutorialSteps[currentTutorialStep];
    final previousPrizeCount = playerPrizeCards.length;
    final newPrizeCount = step.expectedPrizeCount;
    final prizeWonThisStep = previousPrizeCount > newPrizeCount && step.stepNumber == 9;
    setState(() {
      _tutorialStepTransitioning = false;
      _swipingCardIndex = null;
      _swipeTiltAmount = 0.0;
      playerHand = List.from(step.playerHandOverride);
      while (_playerCardKeys.length < playerHand.length) {
        _playerCardKeys.add(GlobalKey());
      }
      field = List<String>.from(step.fieldStateOverride);
      // Must be growable: tutorial swipes append the just-played card with .add.
      fieldPlayedByPlayer = List<bool>.filled(field.length, false, growable: true);
      // Match-log visibility follows the field, same as a normal game.
      if (field.isEmpty) {
        activityLog.clear();
        _firstCardPlayed = false;
      }
      playerPrizeCards = List.generate(step.expectedPrizeCount, (_) => 'prize');
      _tutorialTapSequence = 0;
      selectedIndices.clear();
      selectedOps.clear();
    });
    if (prizeWonThisStep) {
      _playTutorialPrizeSound(2);
    }
  }

  void _advanceTutorialStep() {
    if (!isTutorialActive) return;
    currentTutorialStep++;
    if (currentTutorialStep >= tutorialSteps.length) {
      _tutorialStepTransitioning = false;
      _completeTutorial();
      return;
    }
    _applyTutorialStep();
  }

  void _handleTutorialTapAnywhere() {
    if (!isTutorialActive) return;
    final step = tutorialSteps[currentTutorialStep];
    if (step.requiredAction == RequiredAction.tapAnywhere ||
        step.requiredAction == RequiredAction.triggerVictory) {
      _advanceTutorialStep();
    }
  }

  void _performTutorialMultiCardPlay() {
    List<String> cardsToPlay = selectedIndices.map((i) => playerHand[i]).toList();
    double result = 0;
    for (int i = 0; i < cardsToPlay.length; i++) {
      double val = cardValue(cardsToPlay[i]);
      if (i == 0) {
        result = val;
      } else {
        String op = (i - 1) < selectedOps.length ? selectedOps[i - 1] : '+';
        result += op == '+' ? val : -val;
      }
    }
    HapticFeedback.mediumImpact();
    playCardSound();
    final step = tutorialSteps[currentTutorialStep];
    String fieldCard;
    bool awardPrizeNow;
    if (step.requiredAction == RequiredAction.tap5And2ThenPlay) {
      fieldCard = cardsToPlay.last;
      awardPrizeNow = false;
    } else if (step.requiredAction == RequiredAction.tap12And4ChangeToMinusThenPlay) {
      // 12 - 4: result is the second card (4), not 8
      fieldCard = cardsToPlay.last;
      awardPrizeNow = true;
    } else {
      fieldCard = result.toStringAsFixed(result % 1 == 0 ? 0 : 1);
      awardPrizeNow = true;
    }
    final int prizeCountBefore = awardPrizeNow ? playerPrizeCards.length : 0;
    setState(() {
      List<int> sortedIndices = List.from(selectedIndices)..sort((a, b) => b.compareTo(a));
      for (int idx in sortedIndices) {
        playerHand.removeAt(idx);
      }
      field.add(fieldCard);
      fieldPlayedByPlayer.add(true);
      selectedIndices.clear();
      selectedOps.clear();
      activityLog.add('You played $fieldCard');
      activityLogColor = Colors.greenAccent;
      if (awardPrizeNow && playerPrizeCards.isNotEmpty) {
        playerPrizeCards.removeLast();
        _showPrizeWinShine = true;
      }
    });
    if (awardPrizeNow) {
      _playTutorialPrizeSound(prizeCountBefore);
      Future.delayed(const Duration(milliseconds: 800), () {
        if (mounted) setState(() => _showPrizeWinShine = false);
      });
    }
    Future.delayed(const Duration(milliseconds: 800), () {
      if (mounted && isTutorialActive) _advanceTutorialStep();
    });
  }

  void _performTutorialSwipeUp(int index) {
    if (index < 0 || index >= playerHand.length) return;
    final cardToPlay = playerHand[index];
    HapticFeedback.mediumImpact();
    playCardSound();
    setState(() {
      playerHand.removeAt(index);
      field.add(cardToPlay);
      fieldPlayedByPlayer.add(true);
      activityLog.add('You played $cardToPlay');
      activityLogColor = Colors.greenAccent;
      _firstCardPlayed = true;
      _tutorialStepTransitioning = true;
      _swipingCardIndex = null;
      _swipeTiltAmount = 0.0;
    });
    final step = tutorialSteps[currentTutorialStep];
    final epoch = currentTutorialStep;
    if (step.requiredAction == RequiredAction.swipeUpCard10) {
      final int prizeCountBefore = playerPrizeCards.length;
      setState(() {
        if (playerPrizeCards.isNotEmpty) playerPrizeCards.removeLast();
        _showPrizeWinShine = true;
      });
      _playTutorialPrizeSound(prizeCountBefore);
      Future.delayed(const Duration(milliseconds: 800), () {
        if (mounted) setState(() => _showPrizeWinShine = false);
      });
    }
    Future.delayed(const Duration(milliseconds: 950), () {
      if (!mounted || !isTutorialActive) return;
      // Only advance if we are still on the step that started this swipe.
      if (currentTutorialStep != epoch) return;
      _advanceTutorialStep();
    });
  }

  Future<void> _completeTutorial() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('hasCompletedTutorial', true);
      hasCompletedTutorial = true;
    } catch (e) {}
    setState(() {
      isTutorialActive = false;
      gameMode = 'ai';
      showInitialOverlay = true;
      for (var mod in playerAvailableModifiers) {
        playerModifiers[mod] = false;
      }
    });
    _setupGame(rotateBackground: false);
  }

  void _closeSettings() {
    setState(() {
      showSettings = false;
      _settingsPane = _SettingsPane.main;
    });
  }

  void _openSettings() {
    setState(() {
      _settingsPane = _SettingsPane.main;
      showSettings = true;
    });
  }

  void startTutorialFromSettings() {
    setState(() {
      showSettings = false;
      _settingsPane = _SettingsPane.main;
    });
    _initializeTutorial();
  }

  Rect? _getHighlightRect() {
    if (!isTutorialActive || currentTutorialStep >= tutorialSteps.length) return null;
    final step = tutorialSteps[currentTutorialStep];
    switch (step.highlightRegion) {
      case HighlightRegion.none:
        return null;
      case HighlightRegion.cardInHand:
        // Spotlight only on step 2 (swipe up on 4), not on step 4 (swipe up on 10)
        if (step.requiredAction != RequiredAction.swipeUpCard4) return null;
        if (step.highlightCardValue != null) {
          final cardIndex = playerHand.indexOf(step.highlightCardValue!);
          if (cardIndex >= 0 && cardIndex < _playerCardKeys.length) {
            final rect = _getRectFromKey(_playerCardKeys[cardIndex]);
            // Step 2: rect from KeyedSubtree can be misaligned; shift up to cover card
            if (rect != null) {
              return rect.translate(0, -52);
            }
          }
        }
        return null;
      case HighlightRegion.playerPrizeCards:
        return _getRectFromKey(_playerPrizeCardsKey);
      case HighlightRegion.handCards:
        return _getRectFromKey(_playerHandKey);
      case HighlightRegion.handCardsAndOperator:
        return _getRectFromKey(_playerHandKey);
    }
  }

  Rect? _getRectFromKey(GlobalKey key) {
    final renderBox = key.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox != null && renderBox.hasSize) {
      final position = renderBox.localToGlobal(Offset.zero);
      return Rect.fromLTWH(position.dx, position.dy, renderBox.size.width, renderBox.size.height);
    }
    return null;
  }

  // ==================== END TUTORIAL SYSTEM ====================

  // Reset arcade mode state for a new run
  void _resetArcadeState() {
    playerArcadeGimmicks = [];
    opponentArcadeGimmicks = [];
    arcadeScore = 0;
    arcadeHighestStreak = 0;
    arcadeValidPlaysCount = 0;
    arcadeSurvivalTime = 0;
    _arcadeSurvivalMs = 0;
    consecutivePlayerWins = 0;
    consecutiveOpponentWins = 0;
    hasShuffledThisTurn = false;
    _arcadeOneSecondMissStreak = 0;
    print('DEBUG _resetArcadeState: consecutivePlayerWins reset to $consecutivePlayerWins');
  }

  /// At 1s, dumping non-scoring plays pauses the clock and grants a fresh tick.
  /// Three of those in a row ends the run so players can't stall forever.
  /// Returns true when this call forced game over.
  bool _noteArcadeOneSecondOutcome({required bool scored}) {
    if (gameMode != 'arcade' || gameOver) return false;
    if (scored || timerSeconds != 1) {
      _arcadeOneSecondMissStreak = 0;
      return false;
    }
    _arcadeOneSecondMissStreak++;
    if (_arcadeOneSecondMissStreak < 3) return false;
    _arcadeOneSecondMissStreak = 0;
    turnTimer?.cancel();
    setState(() => timerSeconds = 0);
    _handleArcadeGameOver();
    return true;
  }

  @visibleForTesting
  int get arcadeOneSecondMissStreakForTest => _arcadeOneSecondMissStreak;

  // Start arcade mode
  void _startArcadeMode() {
    print('\n========== ARCADE MODE STARTED ==========');
    _resetArcadeState();

    // Ensure any lingering selections or active modifiers are cleared
    clearSelections();
    activePlayerModifier = null;
    activePlayerModifierIndex = null;
    showModifierSelection = false;

    setState(() {
      gameMode = 'arcade';
      showInitialOverlay = false;
      aiDifficulty = 3; // Always use Sharp AI
      timerSeconds = arcadeStartingTime; // Start with 20 seconds
      gameOver = false;
      isPlayerTurn = true;
      message = "Your turn!";
      _gameSessionId++;
    });

    print('ARCADE: After _resetArcadeState - consecutivePlayerWins = $consecutivePlayerWins');
    print('ARCADE: After _resetArcadeState - playerValidPlaysCount = $playerValidPlaysCount');
    
    // Setup game but with arcade-specific modifications
    _setupArcadeGame();
    print('ARCADE: After _setupArcadeGame - consecutivePlayerWins = $consecutivePlayerWins');
    startTimer();
  }

  // Handle arcade game over (time ran out)
  Future<void> _handleArcadeGameOver() async {
    turnTimer?.cancel();

    final isNewHighScore = arcadeScore > arcadeHighScore;
    final hasExistingNickname = (arcadePlayerNickname?.trim() ?? '').isNotEmpty;
    final qualifiesForLeaderboard = arcadeScore >= 1000;

    setState(() {
      gameOver = true;
      message = "Time's Up!";
      if (isNewHighScore && qualifiesForLeaderboard && !hasExistingNickname) {
        _showNicknameDialogForHighScore = true;
      }
    });

    if (isNewHighScore && qualifiesForLeaderboard) {
      String? nicknameToUse;
      if (hasExistingNickname) {
        nicknameToUse = arcadePlayerNickname!.trim();
      } else {
        nicknameToUse = await _showNicknameEntryDialog(
          initialNickname: arcadePlayerNickname ?? '',
          isEditing: false,
        );
        if (!mounted) return;
        setState(() => _showNicknameDialogForHighScore = false);
      }

      if (nicknameToUse != null && nicknameToUse.isNotEmpty) {
        if (!hasExistingNickname) {
          await _saveArcadePlayerNickname(nicknameToUse);
        }
        final success = await _submitScoreToLeaderboard(nicknameToUse, arcadeScore);
        if (success && mounted) {
          arcadeHighScore = arcadeScore;
          final prefs = await SharedPreferences.getInstance();
          await prefs.setInt('arcadeHighScore', arcadeHighScore);
        }
      }
    } else {
      _checkAndSaveArcadeHighScore();
    }

    // Play game over sound
    try {
      _gameOverAudioPlayer.stop();
      _playScaled(_gameOverAudioPlayer, 'sounds/gameloss.mp3', _resultSoundGain);
    } catch (e) {}
  }

  // Show nickname entry dialog, returns entered nickname or null if cancelled
  Future<String?> _showNicknameEntryDialog({required String initialNickname, required bool isEditing}) async {
    Widget builder(BuildContext context) => _NicknameEntryDialog(
          initialNickname: initialNickname,
          isEditing: isEditing,
          isMobile: MediaQuery.of(context).size.width < 600,
        );
    if (GameVisuals.isTactile) {
      return showTactileDialog<String>(context: context, builder: builder);
    }
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: builder,
    );
  }

  // Calculate and add points for a valid play
  void _awardArcadePoints({bool charmed = false}) {
    // Points = 100 + (100 * streak * 0.5); Charmed doubles the award.
    int basePoints = 100;
    double streakMultiplier = consecutivePlayerWins * 0.5;
    int pointsAwarded = (basePoints + (basePoints * streakMultiplier)).round();
    if (charmed) pointsAwarded *= 2;
    
    setState(() {
      arcadeScore += pointsAwarded;
      arcadeValidPlaysCount++;
    });
    if (arcadeScore >= 5000) _unlockPlaymatsIfNeeded();
  }

  // Adjust arcade timer based on who won the round
  void _adjustArcadeTimer({
    required bool playerWon,
    int cardsUsed = 1,
    String? usedModifier,
    bool charmed = false,
  }) {
    if (gameMode != 'arcade') return;
    
    if (playerWon) {
      // Player wins: +2 + streak bonus + bonus for 2+ cards + bonus for modifier
      int timeToAdd = 2 + consecutivePlayerWins;
      // Bonus: +1 second if 2 or more cards used
      if (cardsUsed >= 2) {
        timeToAdd += 1;
      }
      // Bonus: +1 second if a modifier was used
      if (usedModifier != null) {
        timeToAdd += 1;
      }
      // Charmed: double the time bonus (mirrors the double-point prize).
      if (charmed) {
        timeToAdd *= 2;
      }
      print('      [_adjustArcadeTimer] Before increment: consecutivePlayerWins = $consecutivePlayerWins, timeToAdd = $timeToAdd');
      setState(() {
        timerSeconds = (timerSeconds + timeToAdd).clamp(0, 60); // Cap at 60s
        consecutivePlayerWins++;
        consecutiveOpponentWins = 0; // Reset opponent streak
        if (consecutivePlayerWins > arcadeHighestStreak) {
          arcadeHighestStreak = consecutivePlayerWins;
        }
        print('      [_adjustArcadeTimer] After increment in setState: consecutivePlayerWins = $consecutivePlayerWins');
      });
      // Trigger floating text animation for player time gain
      _showTimerFloatingText('+$timeToAdd');
    } else {
      // Opponent wins: -(2 + streak)
      // Don't reset player streak here - it only resets on invalid player plays
      int timeToSubtract = 2 + consecutiveOpponentWins;
      setState(() {
        timerSeconds = (timerSeconds - timeToSubtract).clamp(0, 60);
        consecutiveOpponentWins++;
      });
      // Trigger floating text animation for player time loss
      _showTimerFloatingText('-$timeToSubtract');
    }
  }

  void _showTimerFloatingText(String text) {
    setState(() {
      _floatingTextValue = text;
      _showFloatingText = true;
    });
    _floatingTextController.forward(from: 0.0);
  }

  /// Applies a cardback pick (shared by the Classic dropdown and the Tactile menu).
  Future<void> _selectCardback(String v) async {
    final option = cardbackForName(v);
    if (!cardbackUnlocked(option.name)) {
      final requirement = option.trialStreak != null
          ? '${option.trialStreak} Trial winstreak'
          : '${option.sharpStreak} winstreak';
      _showCardbackLockedSnackBar('Reach a $requirement to unlock.');
      return;
    }
    setState(() {
      cardbackChoice = option.name;
      selectedCardback = option.asset;
      CardWidget.defaultCardBackAsset = option.asset;
    });
    await _saveCardbackChoice();
  }

  /// Tactile hides the in-match activity log box (the "You played: ..." dialogue
  /// box beside the field) until the first card has been played by either side.
  /// A new game clears the field and the log together, which re-arms it. The
  /// tutorial uses the same rule so an empty dialogue box does not appear before
  /// the first play.
  bool _firstCardPlayed = false;
  bool _logBoxVisible() {
    if (field.isNotEmpty) {
      _firstCardPlayed = true;
    } else if (activityLog.isEmpty) {
      _firstCardPlayed = false;
    }
    return !GameVisuals.isTactile || _firstCardPlayed;
  }

  /// Error toast: a coral-badged cream pill in Tactile, the original red bar in Classic.
  SnackBar _errorSnackBar(String message) {
    if (GameVisuals.isTactile) {
      return gameSnackBar(message, error: true, duration: const Duration(seconds: 4));
    }
    return SnackBar(
      content: Text(message, style: const TextStyle(fontFamily: GameVisuals.fontFamily)),
      behavior: SnackBarBehavior.floating,
      backgroundColor: Colors.red[800],
    );
  }

  void _showCardbackLockedSnackBar(String message) {
    if (!mounted) return;
    final streak = RegExp(r'\d+ Trial winstreak|\d+ winstreak').firstMatch(message)?.group(0);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(gameSnackBar(message, emphasis: streak));
  }

  // Check and save arcade high score
  Future<void> _checkAndSaveArcadeHighScore() async {
    if (arcadeScore > arcadeHighScore) {
      arcadeHighScore = arcadeScore;
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setInt('arcadeHighScore', arcadeHighScore);
      } catch (e) {}
    }
  }

  // Load arcade high score from storage
  Future<void> _loadArcadeHighScore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      arcadeHighScore = prefs.getInt('arcadeHighScore') ?? 0;
      _unlockPlaymatsIfNeeded();
    } catch (e) {}
  }

  // Load arcade player nickname from storage
  Future<void> _loadArcadePlayerNickname() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final nick = prefs.getString('arcadePlayerNickname');
      if (mounted) setState(() => arcadePlayerNickname = nick);
    } catch (e) {}
  }

  // Save arcade player nickname to storage
  Future<void> _saveArcadePlayerNickname(String nickname) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('arcadePlayerNickname', nickname);
      arcadePlayerNickname = nickname;
    } catch (e) {}
  }

  // Submit score to Firebase arcadeLeaderboard
  Future<bool> _submitScoreToLeaderboard(String nickname, int score) async {
    try {
      final ref = FirebaseDatabase.instance.ref('arcadeLeaderboard');
      await ref.push().set({
        'playerName': nickname.substring(0, nickname.length.clamp(0, 6)),
        'score': score,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      });
      return true;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(_errorSnackBar('Failed to submit score: $e'));
      }
      return false;
    }
  }

  // Fetch top 10 leaderboard entries (sorted by score descending)
  Future<List<Map<String, dynamic>>> _fetchLeaderboard() async {
    try {
      final ref = FirebaseDatabase.instance.ref('arcadeLeaderboard');
      final snapshot = await ref.orderByChild('score').limitToLast(10).get();
      if (snapshot.value == null) return [];
      final data = snapshot.value as Map<dynamic, dynamic>;
      final entries = <Map<String, dynamic>>[];
      for (var entry in data.entries) {
        final map = entry.value as Map<dynamic, dynamic>;
        entries.add({
          'key': entry.key,
          'playerName': map['playerName']?.toString() ?? '',
          'score': (map['score'] is int) ? map['score'] as int : int.tryParse(map['score']?.toString() ?? '0') ?? 0,
          'timestamp': (map['timestamp'] is int) ? map['timestamp'] as int : 0,
        });
      }
      entries.sort((a, b) => (b['score'] as int).compareTo(a['score'] as int));
      return entries;
    } catch (e) {
      if (mounted) {
        final msg = 'Failed to load leaderboard: $e';
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(_errorSnackBar(msg));
        });
      }
      return [];
    }
  }

  // Update all leaderboard entries with old nickname to new nickname
  Future<bool> _updateNicknameInLeaderboard(String oldNickname, String newNickname) async {
    try {
      final ref = FirebaseDatabase.instance.ref('arcadeLeaderboard');
      final snapshot = await ref.get();
      if (snapshot.value == null) return true;
      final data = snapshot.value as Map<dynamic, dynamic>;
      final newName = newNickname.substring(0, newNickname.length.clamp(0, 6));
      for (var entry in data.entries) {
        final map = entry.value as Map<dynamic, dynamic>;
        if (map['playerName']?.toString() == oldNickname) {
          await ref.child(entry.key).update({'playerName': newName});
        }
      }
      return true;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(_errorSnackBar('Failed to update nickname: $e'));
      }
      return false;
    }
  }

  /// Winged: swipe down on a winged hand card to mulligan it for a random
  /// card from the draw pile (the mulliganed card goes back into the pile).
  /// Unlimited uses during a turn — no once-per-turn latch.
  Future<void> _handleWingedCardMulligan(int index) async {
    if (!isPlayerTurn || gameOver) return;
    if (index < 0 || index >= playerHand.length) return;
    if (!_handIndexIsWinged(index, forPlayer: true)) return;
    if (playerDrawPile.isEmpty && gameMode != 'arcade') {
      setState(() {
        message = 'Draw pile empty!';
        _swipingCardIndex = null;
        _swipeTiltAmount = 0.0;
      });
      return;
    }

    HapticFeedback.lightImpact();
    final rng = Random();
    final epoch = ++_wingedMulliganEpoch;
    setState(() {
      _isMulliganAnimating = true;
      _shufflingCardIndex = index;
      // Clear swipe latch immediately so the next swipe-down can re-arm.
      _swipingCardIndex = null;
      _swipeTiltAmount = 0.0;
      selectedIndices.remove(index);
      selectedOps.clear();
      _aceValueFromHandSwipe.remove(index);

      // Draw a replacement first, then return the mulliganed card — so the
      // player always gets a different card when the pile has anything else.
      final card = playerHand.removeAt(index);
      if (index < playerArcadeGimmicks.length) {
        playerArcadeGimmicks.removeAt(index);
      }
      final String base;
      if (playerDrawPile.isNotEmpty) {
        base = playerDrawPile.removeAt(rng.nextInt(playerDrawPile.length));
      } else {
        final full = _createFullDeck();
        base = full[rng.nextInt(full.length)];
      }
      playerDrawPile.insert(rng.nextInt(playerDrawPile.length + 1), card);
      _insertArcadeHandAt(playerHand, playerArcadeGimmicks, index, base);

      activityLog.add('Winged mulligan!');
      activityLogColor = Colors.lightBlueAccent;
    });

    // Shake briefly without awaiting — widget tests hang on Future.delayed.
    try {
      _mulliganShakeController.repeat(reverse: true);
    } catch (_) {}
    Future<void>.delayed(const Duration(milliseconds: 200), () {
      if (!mounted || epoch != _wingedMulliganEpoch) return;
      try {
        _mulliganShakeController.stop();
        _mulliganShakeController.reset();
      } catch (_) {}
      setState(() {
        _isMulliganAnimating = false;
        _shufflingCardIndex = null;
        _swipingCardIndex = null;
        _swipeTiltAmount = 0.0;
      });
    });
    _clampTimerForRushedHand();

    if (gameMode == 'human') {
      await _updateFirebaseMulliganState();
    }
  }

  // Handle arcade mode card shuffle (swipe down on card)
  void _handleArcadeCardShuffle(int index) async {
    if (gameMode != 'arcade' || !isPlayerTurn || gameOver) return;
    if (index < 0 || index >= playerHand.length) return;
    // Winged cards always use the unlimited winged mulligan, never the
    // once-per-turn Arcade shuffle latch.
    if (_handIndexIsWinged(index, forPlayer: true)) {
      await _handleWingedCardMulligan(index);
      return;
    }
    if (hasShuffledThisTurn) {
      setState(() {
        message = "Already shuffled this turn!";
      });
      return;
    }
    if (playerDrawPile.isEmpty && gameMode != 'arcade') {
      setState(() {
        message = "Draw pile empty!";
      });
      return;
    }
    
    HapticFeedback.lightImpact();
    final epoch = ++_wingedMulliganEpoch;

    // Shuffle the card immediately and start shake animation
    setState(() {
      _isMulliganAnimating = true;
      _shufflingCardIndex = index; // Track which card is being shuffled
      _swipingCardIndex = null;
      _swipeTiltAmount = 0.0;

      // Remove the card from hand and add to end of draw pile
      String cardToShuffle = playerHand.removeAt(index);
      if (index < playerArcadeGimmicks.length) {
        playerArcadeGimmicks.removeAt(index);
      }
      playerDrawPile.add(cardToShuffle);

      // Draw a new card: in arcade mode use a random card (bottomless deck),
      // otherwise draw from the draw pile as usual.
      if (gameMode == 'arcade') {
        final full = _createFullDeck();
        _insertArcadeHandAt(
          playerHand,
          playerArcadeGimmicks,
          index,
          full[Random().nextInt(full.length)],
        );
      } else if (playerDrawPile.isNotEmpty) {
        playerHand.insert(index, playerDrawPile.removeAt(0));
      }

      hasShuffledThisTurn = true;
      activityLog.add('Shuffled a card!');
      activityLogColor = Colors.orangeAccent;
    });

    // Shake briefly without awaiting — widget tests hang on Future.delayed.
    try {
      _mulliganShakeController.repeat(reverse: true);
    } catch (_) {}
    Future<void>.delayed(const Duration(milliseconds: 200), () {
      if (!mounted || epoch != _wingedMulliganEpoch) return;
      try {
        _mulliganShakeController.stop();
        _mulliganShakeController.reset();
      } catch (_) {}
      setState(() {
        _isMulliganAnimating = false;
        _shufflingCardIndex = null;
        _swipingCardIndex = null;
        _swipeTiltAmount = 0.0;
      });
    });
  }

  // Refresh player modifiers after a valid play in arcade mode
  void _refreshPlayerModifiersOnWin(String? usedModifier) {
    if (gameMode != 'arcade' || usedModifier == null) return;
    
    // Reshuffle modifiers to get new ones (use arcade modifiers pool in arcade mode)
    final modifierPool = arcadeModifiers;
    List<String> shuffledModifiers = List.from(modifierPool)..shuffle();
    
    setState(() {
      // Assign new set of modifiers
      playerAvailableModifiers = shuffledModifiers.take(3).toList();
      
      // Reset modifier usage states
      playerModifiers = {};
      for (String modifier in playerAvailableModifiers) {
        playerModifiers[modifier] = false;
      }
    });
  }

  void _refreshOpponentModifiersOnWin(String? usedModifier) {
    if (gameMode != 'arcade' || usedModifier == null) return;
    
    // Reshuffle modifiers to get new ones (use arcade modifiers pool in arcade mode)
    final modifierPool = arcadeModifiers;
    List<String> shuffledModifiers = List.from(modifierPool)..shuffle();
    
    setState(() {
      // Assign new set of modifiers
      opponentAvailableModifiers = shuffledModifiers.take(3).toList();
      
      // Reset modifier usage states
      opponentModifiers = {};
      for (String modifier in opponentAvailableModifiers) {
        opponentModifiers[modifier] = false;
      }
    });
  }

  // Setup game specifically for arcade mode (no prize cards)
  void _setupArcadeGame() {
    try {
      _tactileSetupCount++;
      _invalidateOpponentTurns();
      // Reset general game state
      _resetGameState();
      
      fullDeck = _createFullDeck();
      fullDeck.shuffle(Random());

      // Use full deck for longer gameplay
      playerDeck = fullDeck.sublist(0, 34);
      opponentDeck = fullDeck.sublist(34, 68);

      // NO prize cards in arcade mode
      playerPrizeCards = [];
      opponentPrizeCards = [];

      playerHand = [];
      opponentHand = [];
      opponentActualHand = [];
      playerArcadeGimmicks = [];
      opponentArcadeGimmicks = [];
      for (final base in playerDeck.sublist(0, 2)) {
        _appendArcadeDealt(playerHand, playerArcadeGimmicks, base);
      }
      for (final base in opponentDeck.sublist(0, 2)) {
        _appendArcadeDealt(opponentHand, opponentArcadeGimmicks, base);
      }
      opponentActualHand = List.from(opponentHand);

      playerDrawPile = playerDeck.sublist(2);
      opponentDrawPile = opponentDeck.sublist(2);
      opponentActualDrawPile = List.from(opponentDrawPile);

      // AI uses default cardback in arcade
      aiOpponentCardbackAsset = CardWidget.defaultCardBackAsset;

      // Initialize card counting
      playedCardCounts.clear();
      gameHistory.clear();
      playerPlayPatterns.clear();
      totalCardsPlayed = 0;

      for (String cardValue in ['2', '3', '4', '5', '6', '7', '8', '9', '10', 'j', 'q', 'k', 'a', 'jkr']) {
        playedCardCounts[cardValue] = 0;
      }

      // Assign random modifiers
      _assignRandomModifiers();
      activePlayerModifier = null;
      activePlayerModifierIndex = null;
      showModifierSelection = false;

      field = [];
      fieldPlayedByPlayer = [];
      fieldAceValue = null;
      fieldAceValueHistory = [];
      activityLog = [];

      setState(_advancePlaymat);
    } catch (e) {
      print('Error setting up arcade game: $e');
    }
  }

  // ---- Tactile opening deal ----
  final GlobalKey _tactileDeckKey = GlobalKey(debugLabel: 'tactileDeck');
  int _tactileSetupCount = 0;
  String _tactileDealId = '';
  Duration _tactileDealStamp = Duration.zero;

  /// Cards dealt in the current game, as laid out on the board.
  int _tactileDealCount() =>
      (gameMode == 'arcade' ? 0 : opponentPrizeCards.length + playerPrizeCards.length) +
      opponentHand.length +
      playerHand.length;

  /// Milliseconds into the current game's opening deal, or null when the deal
  /// does not apply (Classic theme, tutorial, or the Play overlay is up). The
  /// clock starts on the first frame a new game is shown.
  int? _tactileDealElapsedMs() {
    if (!GameVisuals.isTactile || isTutorialActive || showInitialOverlay) return null;
    final id = '$_gameSessionId:$_tactileSetupCount';
    final now = SchedulerBinding.instance.currentSystemFrameTimeStamp;
    if (_tactileDealId != id) {
      _tactileDealId = id;
      _tactileDealStamp = now;
    }
    return (now - _tactileDealStamp).inMilliseconds;
  }

  /// Wraps one board card in the deal flight. [group] is op (opponent prize),
  /// mp (my prize), oh (opponent hand) or h (my hand), dealt in that order.
  Widget _dealCard({
    required String group,
    required int index,
    required double cardWidth,
    required Widget child,
    double tilt = 0,
    Widget? back,
  }) {
    final elapsed = _tactileDealElapsedMs();
    if (elapsed == null) return child;
    final nOp = gameMode == 'arcade' ? 0 : opponentPrizeCards.length;
    final nMp = gameMode == 'arcade' ? 0 : playerPrizeCards.length;
    final nOh = opponentHand.length;
    final order = switch (group) {
      'op' => index,
      'mp' => nOp + index,
      'oh' => nOp + nMp + index,
      _ => nOp + nMp + nOh + index,
    };
    return TactileDealIn(
      key: ValueKey('tdeal_${_tactileDealId}_${group}_$index'),
      order: order,
      count: _tactileDealCount(),
      kind: group == 'h' ? TactileDealKind.hand : TactileDealKind.faceDown,
      cardWidth: cardWidth,
      deckWidth: _tactileDeckWidth,
      deckKey: _tactileDeckKey,
      startElapsedMs: elapsed,
      tiltDegrees: tilt,
      back: back,
      child: child,
    );
  }

  double get _tactileDeckWidth => 44;

  String _dealSoundId = '';

  /// Plays the deal sound once per deal, the first time the deck is on screen.
  /// Always returns true so it can sit inside the deck's build condition.
  bool _startDealSound() {
    if (_dealSoundId != _tactileDealId) {
      final dealId = _tactileDealId;
      _dealSoundId = dealId;
      _stopDealSound();
      final token = _dealSoundToken;
      // Arcade has its own deal sound and starts it immediately.
      final isArcade = gameMode == 'arcade';
      // Lucky Mode multiplayer uses the Trials deal sound.
      final isLucky = gameMode == 'human' && roomLucky;
      final soundAsset = switch (gameMode) {
        'arcade' => 'sounds/carddeal2.mp3',
        'trials' => 'sounds/carddeal3.mp3',
        _ => isLucky ? 'sounds/carddeal3.mp3' : 'sounds/carddeal.mp3',
      };
      // Only the regular-game deal sound is toned down; arcade, trials and Lucky stay full.
      final dealGain = (gameMode == 'arcade' || gameMode == 'trials' || isLucky) ? 1.0 : 0.7;
      // Valid only while this exact deal is still the one on screen.
      bool stale() =>
          token != _dealSoundToken ||
          !mounted ||
          showInitialOverlay ||
          isTutorialActive ||
          _tactileDealId != dealId;
      Future.microtask(() async {
        AudioPlayer? player;
        try {
          if (!isArcade) await Future.delayed(const Duration(milliseconds: 70));
          if (stale()) return;
          // A fresh player per deal: stopping it disposes it, so nothing can
          // be left over to start again later (e.g. on the menu).
          final p = AudioPlayer();
          player = p;
          _dealPlayer = p;
          await p.setReleaseMode(ReleaseMode.release);
          _dealGain = dealGain;
          await p.setVolume(volumeEnabled ? dealGain : 0.0);
          if (stale()) {
            _disposeDealPlayer(p);
            return;
          }
          p.onPlayerComplete.first.then((_) => _disposeDealPlayer(p));
          await p.play(AssetSource(soundAsset));
          // Left the game while the sound was starting up.
          if (stale()) _disposeDealPlayer(p);
        } catch (e) {
          if (player != null) _disposeDealPlayer(player);
        }
      });
    }
    return true;
  }

  int _dealSoundToken = 0;
  double _dealGain = 1.0; // gain of the deal sound currently playing
  AudioPlayer? _dealPlayer;

  void _disposeDealPlayer(AudioPlayer player) {
    if (identical(_dealPlayer, player)) _dealPlayer = null;
    try {
      player.stop();
      player.dispose();
    } catch (e) {}
  }

  /// Cuts the deal sound and cancels one that is still starting.
  void _stopDealSound() {
    _dealSoundToken++;
    final player = _dealPlayer;
    if (player != null) _disposeDealPlayer(player);
  }

  void _setupGame({bool rotateBackground = true}) {
    _tactileSetupCount++;
    _invalidateOpponentTurns();
    // Rotate to next background and increment game session for animations
    if (rotateBackground) {
      setState(() {
        _advancePlaymat();
        _gameSessionId++; // Trigger prize card entrance animation
      });
    }
    try {
      fullDeck = _createFullDeck();
      fullDeck.shuffle(Random());

      playerDeck = fullDeck.sublist(0, 34);
      opponentDeck = fullDeck.sublist(34, 68);

      playerPrizeCards = playerDeck.sublist(0, 3);
      opponentPrizeCards = opponentDeck.sublist(0, 3);

      playerHand = playerDeck.sublist(3, 5);
      opponentHand = opponentDeck.sublist(3, 5);
      opponentActualHand = _againstAi ? List.from(opponentHand) : [];

      playerDrawPile = playerDeck.sublist(5);
      opponentDrawPile = opponentDeck.sublist(5);
      opponentActualDrawPile =
          _againstAi ? List.from(opponentDrawPile) : [];

      // Configure AI opponent cardback for Sharp difficulty.
      // Default the AI's cardback to the player's chosen cardback until
      // the player has achieved 2 consecutive wins. After 2 consecutive
      // wins, the next (third) match will show the overridden cardback
      // based on projected streak thresholds.
      // Trials: rounds 2, 4, 6 and 8 always face the cardback that winning that
      // round unlocks (Emerald, Sapphire, Ruby, Ametrine).
      final trialRoundBack = gameMode == 'trials' ? trialRoundCardbackAsset(trialsStreak + 1) : null;
      if (trialRoundBack != null) {
        aiOpponentCardbackAsset = trialRoundBack;
      } else if (_againstAi && aiDifficulty == 3) {
        if (winStreak < 2) {
          // Keep AI visually matching the player for early/familiar matches
          aiOpponentCardbackAsset = CardWidget.defaultCardBackAsset;
        } else {
          // Player has 2+ consecutive wins — show milestone-based cardback
          final projectedStreak = winStreak + 1; // this game would be the next win
          if (projectedStreak >= 10) {
            aiOpponentCardbackAsset = 'assets/images/cardback5.png'; // Opal
          } else if (projectedStreak >= 7) {
            aiOpponentCardbackAsset = 'assets/images/cardback4.png'; // Amethyst
          } else if (projectedStreak >= 5) {
            aiOpponentCardbackAsset = 'assets/images/cardback3.png'; // Amber
          } else if (projectedStreak >= 3) {
            aiOpponentCardbackAsset = 'assets/images/cardback2.png'; // Onyx
          } else {
            aiOpponentCardbackAsset = CardWidget.defaultCardBackAsset;
          }
        }
      } else {
        aiOpponentCardbackAsset = CardWidget.defaultCardBackAsset;
      }

      // Initialize card counting for new game
      playedCardCounts.clear();
      gameHistory.clear();
      playerPlayPatterns.clear();
      totalCardsPlayed = 0;

      // Initialize all card counts to 0
      for (String cardValue in [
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
        'a',
        'jkr'
      ]) {
        playedCardCounts[cardValue] = 0;
      }

      // Reset modifiers for new game - UPDATED to use random assignment
      _assignRandomModifiers();

      activePlayerModifier = null;
      activePlayerModifierIndex = null;
      showModifierSelection = false;

      _resetGameState();
      _applyTrialSetup();
      isPlayerTurn = true;
      message = "Your turn!";

      setState(() {});

      if (!showInitialOverlay) {
        turnTimer?.cancel();
        if (isPlayerTurn) {
          startTimer();
        } else if (_againstAi || gameMode == 'arcade') {
          // AI leads only after the opening deal has finished dealing.
          message = "Opponent's turn!";
          _scheduleOpponentTurn();
        }
      }
    } catch (e) {
    }
  }

  double cardValue(String card, {int? aceOverride}) {
    if (isBinaryCard(card)) {
      return cardValue(_binaryResolvedFace(card), aceOverride: aceOverride);
    }
    if (card == 'jkr') return 0.5;
    if (card == 'j') return 11;
    if (card == 'q') return 12;
    if (card == 'k') return 13;
    if (card == 'a') return aceOverride?.toDouble() ?? 14;
    return double.tryParse(card) ?? 0;
  }

  String _binaryResolvedFace(String card) {
    final secs = isPlayerTurn ? timerSeconds : _binaryFaceSeconds;
    return binaryFaceAt(card, secs);
  }

  List<String> _resolveBinaryCards(List<String> cards, {List<int>? handIndices}) {
    if (handIndices == null || handIndices.length != cards.length) {
      return cards.map(_resolveHandCardForPlay).toList();
    }
    return [
      for (var i = 0; i < cards.length; i++)
        _resolveHandCardForPlay(cards[i], handIndex: handIndices[i]),
    ];
  }

  String _resolveHandCardForPlay(String card, {int? handIndex}) {
    if (isBinaryCard(card)) return _binaryResolvedFace(card);
    if (_climbAppliesTo(card)) return _climbResolvedFace(card);
    if (_chaoticAppliesTo(card, handIndex: handIndex)) {
      return _chaoticResolvedFace(card);
    }
    return card;
  }

  TrialKind? get _climbTrialKind {
    if (gameMode != 'trials') return null;
    for (final spec in _activeTrials) {
      if (isClimbTrial(spec.kind)) return spec.kind;
    }
    return null;
  }

  bool get _trialsUseSharedClock =>
      gameMode == 'trials' &&
      _activeTrials.any((s) => usesSharedTrialClock(s.kind));

  /// Shared countdown, else turn-clock trial, else primary trial kind.
  TrialKind? get _timerTrialKind {
    for (final spec in _activeTrials) {
      if (usesSharedTrialClock(spec.kind)) return spec.kind;
    }
    for (final spec in _activeTrials) {
      if (trialAxes(spec.kind).contains(TrialAxis.turnClock)) return spec.kind;
    }
    return _trial?.kind;
  }

  bool _climbAppliesTo(String card) {
    final kind = _climbTrialKind;
    return kind != null && climbCardAffected(card, kind);
  }

  String _climbResolvedFace(String card) {
    final kind = _climbTrialKind;
    if (kind == null || !isClimbTrial(kind)) return card;
    // Reset to printed base whenever the player's timer is not running.
    final elapsed = isPlayerTurn
        ? (_playerTurnStartSeconds - timerSeconds).clamp(0, _playerTurnStartSeconds)
        : 0;
    return climbFaceAt(card, kind, elapsed);
  }

  bool _chaoticAppliesTo(String card, {int? handIndex, bool forPlayer = true}) {
    if (handIndex != null &&
        _tripledArcadeMode &&
        gameMode == 'arcade' &&
        (forPlayer
                ? _playerArcadeTagsAt(handIndex)
                : _opponentArcadeTagsAt(handIndex))
            .contains(ArcadeGimmick.chaotic)) {
      return true;
    }
    return isChaoticRankCard(card, _activeChaoticRank);
  }

  /// Printed face off-turn; cycling face while the player acts.
  String _chaoticResolvedFace(String card) {
    if (!isPlayerTurn) return card;
    return chaoticFaceAt(_chaoticTick);
  }

  void _stopChaoticTimer() {
    _chaoticTimer?.cancel();
    _chaoticTimer = null;
  }

  /// Run the 200ms Chaotic oscillator only during the player's turn.
  void _syncChaoticTimer() {
    final chaoticActive = (_activeChaoticRank != null &&
            (gameMode == 'trials' || (gameMode == 'human' && roomLucky))) ||
        _arcadeChaoticInPlay;
    final active = chaoticActive &&
        isPlayerTurn &&
        !gameOver &&
        !showInitialOverlay &&
        !_trialsBriefing;
    if (!active) {
      _stopChaoticTimer();
      return;
    }
    if (_chaoticTimer != null) return;
    _chaoticTick = 0;
    _chaoticTimer = Timer.periodic(kChaoticStepDuration, (_) {
      if (!mounted) return;
      if (!isPlayerTurn || gameOver || showInitialOverlay || _trialsBriefing) {
        _stopChaoticTimer();
        return;
      }
      setState(() => _chaoticTick++);
    });
  }

  /// Concrete readings the AI may play for [card]. Binary hybrids offer both
  /// faces; aces offer 1 and 14. Player-hand oscillation is not consulted.
  List<({String playCard, List<int> aceOverrides, double value})> _aiCardReadings(
      String card) {
    if (card == 'a') {
      return [
        for (final v in [1, 14])
          (playCard: 'a', aceOverrides: [v], value: v.toDouble()),
      ];
    }
    final faces = binaryAiFaces(card);
    if (faces.isNotEmpty) {
      return [
        for (final face in faces)
          (playCard: face, aceOverrides: <int>[], value: cardValue(face)),
      ];
    }
    return [
      (playCard: card, aceOverrides: <int>[], value: cardValue(card)),
    ];
  }

  /// Swap one opponent winged hand card for a random draw-pile card.
  /// Returns false when the slot is not winged or the pile is empty.
  bool _opponentWingedMulliganAt(int index) {
    if (index < 0 || index >= opponentActualHand.length) return false;
    if (!_handIndexIsWinged(index, forPlayer: false)) return false;
    if (opponentActualDrawPile.isEmpty && gameMode != 'arcade') return false;

    final rng = Random();
    final card = opponentActualHand.removeAt(index);
    if (index < opponentArcadeGimmicks.length) {
      opponentArcadeGimmicks.removeAt(index);
    }
    final String base;
    if (opponentActualDrawPile.isNotEmpty) {
      base = opponentActualDrawPile
          .removeAt(rng.nextInt(opponentActualDrawPile.length));
    } else {
      final full = _createFullDeck();
      base = full[rng.nextInt(full.length)];
    }
    opponentActualDrawPile.insert(
        rng.nextInt(opponentActualDrawPile.length + 1), card);
    _insertArcadeHandAt(
        opponentActualHand, opponentArcadeGimmicks, index, base);
    activityLog.add('Opp winged mulligan!');
    activityLogColor = Colors.lightBlueAccent;
    return true;
  }

  /// All genuinely valid AI plays for the current field (with optional value mod).
  List<Map<String, dynamic>> _aiCollectValidPlays(String? aiModifierToUse) {
    final validPlays = <Map<String, dynamic>>[];

    for (int i = 0; i < opponentActualHand.length; i++) {
      final card = opponentActualHand[i];
      if (field.isEmpty) {
        if (card == 'a') {
          validPlays.add({
            'indices': [i],
            'cards': ['a'],
            'ops': [],
            'aceOverrides': [14],
            'isValid': true,
            'score': 1.0,
            'modifier': null,
          });
        } else {
          for (final reading in _aiCardReadings(card)) {
            validPlays.add({
              'indices': [i],
              'cards': [reading.playCard],
              'ops': [],
              'aceOverrides': List<int>.from(reading.aceOverrides),
              'isValid': true,
              'score': isBinaryCard(card) ? reading.value : 1.0,
              'modifier': null,
            });
          }
        }
        continue;
      }

      final fieldCard = field.last;
      final targetValue = fieldCard == 'a' && fieldAceValue != null
          ? fieldAceValue!.toDouble()
          : cardValue(fieldCard);

      for (final reading in _aiCardReadings(card)) {
        final played = [reading.playCard];
        final mods = aiModifierToUse != null ? [aiModifierToUse] : <String>[];
        if (!_playReachesWithModifiers(reading.value, targetValue, mods)) {
          continue;
        }
        _addAiValidPlay(
          validPlays,
          indices: [i],
          cards: played,
          ops: const [],
          aceOverrides: List<int>.from(reading.aceOverrides),
          score: mods.isEmpty ? 3.0 : 4.0,
          modifiers: mods,
        );
      }
    }

    if (opponentActualHand.length >= 2 && field.isNotEmpty) {
      final fieldCard = field.last;
      final targetValue = fieldCard == 'a' && fieldAceValue != null
          ? fieldAceValue!.toDouble()
          : cardValue(fieldCard);

      for (int i = 0; i < opponentActualHand.length; i++) {
        for (int j = i + 1; j < opponentActualHand.length; j++) {
          final card1 = opponentActualHand[i];
          final card2 = opponentActualHand[j];
          for (final op in ['+', '-']) {
            for (final r1 in _aiCardReadings(card1)) {
              for (final r2 in _aiCardReadings(card2)) {
                final raw =
                    op == '+' ? r1.value + r2.value : r1.value - r2.value;
                final played = [r1.playCard, r2.playCard];
                final aceOverrides = <int>[
                  ...r1.aceOverrides,
                  ...r2.aceOverrides,
                ];
                final mods =
                    aiModifierToUse != null ? [aiModifierToUse] : <String>[];
                if (!_playReachesWithModifiers(raw, targetValue, mods)) {
                  continue;
                }
                _addAiValidPlay(
                  validPlays,
                  indices: [i, j],
                  cards: played,
                  ops: [op],
                  aceOverrides: aceOverrides,
                  score: mods.isEmpty ? 2.0 : 3.0,
                  modifiers: mods,
                );
              }
            }
          }
        }
      }
    }

    return validPlays;
  }

  /// Winged: fish for a scoring card when stuck; on Medium/Hard, also swap
  /// unused winged cards before a scoring play.
  List<Map<String, dynamic>> _aiPreparePlaysWithWinged(String? aiModifierToUse) {
    var validPlays = _aiCollectValidPlays(aiModifierToUse);
    final arcadeWingedLive = _tripledArcadeMode &&
        gameMode == 'arcade' &&
        opponentArcadeGimmicks.any((t) => t.contains(ArcadeGimmick.winged));
    final wingedLive =
        _wingedEvensActive || _activeWingedRank != null || arcadeWingedLive;
    if (!wingedLive || field.isEmpty) return validPlays;

    // Stuck: no scoring play — mulligan winged cards until one appears.
    var stuckAttempts = 0;
    const maxStuck = 4;
    while (validPlays.isEmpty &&
        stuckAttempts < maxStuck &&
        (opponentActualDrawPile.isNotEmpty || gameMode == 'arcade')) {
      final magIdx = List.generate(opponentActualHand.length, (i) => i)
          .indexWhere((i) => _handIndexIsWinged(i, forPlayer: false));
      if (magIdx < 0) break;
      if (!_opponentWingedMulliganAt(magIdx)) break;
      stuckAttempts++;
      validPlays = _aiCollectValidPlays(aiModifierToUse);
    }

    // Already able to score: on Medium/Hard, mulligan one unused winged card
    // to improve the leftover hand (in-place swap keeps play indices stable).
    if (validPlays.isNotEmpty &&
        aiDifficulty > 1 &&
        opponentActualDrawPile.isNotEmpty) {
      validPlays.sort(
          (a, b) => (b['score'] as double).compareTo(a['score'] as double));
      final bestIndices =
          Set<int>.from(List<int>.from(validPlays.first['indices'] as List));
      for (var i = 0; i < opponentActualHand.length; i++) {
        if (bestIndices.contains(i)) continue;
        if (!_handIndexIsWinged(i, forPlayer: false)) continue;
        if (aiDifficulty < 3 && Random().nextDouble() >= 0.55) continue;
        if (_opponentWingedMulliganAt(i)) {
          validPlays = _aiCollectValidPlays(aiModifierToUse);
        }
        break;
      }
    }

    return validPlays;
  }

  String buildPlayDescription(List<String> cards, List<String> ops) {
    if (cards.isEmpty) return '';
    String result = cardValue(cards[0]).toString().replaceAll('.0', '');
    for (int i = 1; i < cards.length; i++) {
      if (i - 1 < ops.length) {
        result +=
            ' ${ops[i - 1]} ${cardValue(cards[i]).toString().replaceAll('.0', '')}';
      } else {
        result += ' ${cardValue(cards[i]).toString().replaceAll('.0', '')}';
      }
    }
    return result;
  }

  bool isValidPlay(List<String> playedCards, List<String> ops,
      String lastFieldCard, List<int>? aceOverrides,
      {int? fieldAceValue, List<String> appliedModifiers = const []}) {
    aceOverrides = aceOverrides ?? [];

    if (playedCards.isEmpty || playedCards.length > 3) return false;
    if (playedCards.length > 1 && ops.length != playedCards.length - 1) {
      return false;
    }

    // NEW: Check that cards are played in descending order (largest to smallest)
    if (playedCards.length > 1) {
      List<double> originalValues = [];
      int aceIdx = 0;
      for (int i = 0; i < playedCards.length; i++) {
        if (playedCards[i] == 'a') {
          int aceValue = 14;
          if (aceIdx < aceOverrides.length) {
            aceValue = aceOverrides[aceIdx];
          }
          originalValues.add(cardValue('a', aceOverride: aceValue));
          aceIdx++;
        } else {
          originalValues.add(cardValue(playedCards[i]));
        }
      }

      // Check if cards are in descending order
      for (int i = 0; i < originalValues.length - 1; i++) {
        if (originalValues[i] < originalValues[i + 1]) {
          return false; // Invalid: smaller number comes before larger
        }
      }
    }

    // Create copies to avoid modifying originals
    List<String> cardsCopy = List.from(playedCards);
    List<int> aceOverridesCopy = List.from(aceOverrides);

    List<double> values = [];
    int aceIdx = 0;
    for (int i = 0; i < cardsCopy.length; i++) {
      if (cardsCopy[i] == 'a') {
        int aceValue = 14;
        if (aceIdx < aceOverridesCopy.length) {
          aceValue = aceOverridesCopy[aceIdx];
        }
        values.add(cardValue('a', aceOverride: aceValue));
        aceIdx++;
      } else {
        values.add(cardValue(cardsCopy[i]));
      }
    }

    double minValue = values.reduce(min);
    int minIdx = values.indexOf(minValue);
    if (minIdx != values.length - 1) {
      String tempCard = cardsCopy[minIdx];
      cardsCopy.removeAt(minIdx);
      cardsCopy.add(tempCard);

      if (cardsCopy[cardsCopy.length - 1] == 'a' &&
          aceOverridesCopy.isNotEmpty &&
          minIdx < aceOverridesCopy.length) {
        int tempAce = aceOverridesCopy[minIdx];
        aceOverridesCopy.removeAt(minIdx);
        aceOverridesCopy.add(tempAce);
      }

      values = [];
      int aceIdx2 = 0;
      for (int i = 0; i < cardsCopy.length; i++) {
        if (cardsCopy[i] == 'a') {
          int aceValue = 14;
          if (aceIdx2 < aceOverridesCopy.length) {
            aceValue = aceOverridesCopy[aceIdx2];
          }
          values.add(cardValue('a', aceOverride: aceValue));
          aceIdx2++;
        } else {
          values.add(cardValue(cardsCopy[i]));
        }
      }
    }

    // Use original values and order for calculation
    List<double> originalValues = [];
    int aceIdx3 = 0;
    for (int i = 0; i < playedCards.length; i++) {
      if (playedCards[i] == 'a') {
        int aceValue = 14;
        if (aceIdx3 < aceOverrides.length) {
          aceValue = aceOverrides[aceIdx3];
        }
        originalValues.add(cardValue('a', aceOverride: aceValue));
        aceIdx3++;
      } else {
        originalValues.add(cardValue(playedCards[i]));
      }
    }

    double result = originalValues[0];
    for (int i = 1; i < originalValues.length; i++) {
      if (i - 1 < ops.length && ops[i - 1] == '+') {
        result += originalValues[i];
      } else if (i - 1 < ops.length) {
        result -= originalValues[i];
      }
    }

    double lastVal;
    if (lastFieldCard == 'a' && fieldAceValue != null) {
      lastVal = cardValue('a', aceOverride: fieldAceValue);
    } else {
      lastVal = cardValue(lastFieldCard);
    }

    return reachesFieldWithModifiers(
      result,
      lastVal,
      appliedModifiers,
      allowMatch: _trialAllowsMatchingPlay,
    );
  }

  Map<String, double> _calculateRemainingCardProbabilities() {
    Map<String, double> probabilities = {};

    try {
      final startTime = DateTime.now();
      const maxCalculationTime = Duration(milliseconds: 100);

      for (String cardValue in [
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
        'a'
      ]) {
        // Check timeout
        if (DateTime.now().difference(startTime) > maxCalculationTime) {
          break;
        }

        int totalInDeck = cardValue == 'jkr' ? 3 : 5;
        int played = playedCardCounts[cardValue] ?? 0;

        // Bounds checking to prevent invalid states
        if (played < 0 || played > totalInDeck) {
          played = played.clamp(0, totalInDeck);
        }

        int remaining = totalInDeck - played;

        // Calculate probability this card is in player's hand or draw pile
        int totalUnknownCards = playerHand.length + playerDrawPile.length;
        probabilities[cardValue] =
            totalUnknownCards > 0 ? remaining / totalUnknownCards : 0.0;
      }
    } catch (e) {
      return {}; // Return empty map as fallback
    }

    return probabilities;
  }

  double _evaluatePlayStrategically(Map<String, dynamic> play,
      Map<String, double> cardProbabilities, double playerThreatLevel) {
    try {
      final startTime = DateTime.now();
      const maxEvaluationTime = Duration(milliseconds: 50);

      double baseScore = play['score'].toDouble() * 10; // Base prize card value
      List<String> cards = play['cards'];

      // Bounds checking
      if (cards.isEmpty) return baseScore;

      // Bonus for card efficiency (fewer cards used)
      double efficiencyBonus = (4 - cards.length) * 2;

      // Penalty for playing high-value cards when player likely has counters
      double conservationPenalty = 0;
      for (String card in cards) {
        if (['k', 'q', 'j', '10'].contains(card)) {
          conservationPenalty +=
              playerThreatLevel * 3; // Higher penalty if player is threatening
        }
      }

      // Bonus for creating difficult target values for player
      double targetDifficultyBonus = 0;
      if (cards.isNotEmpty && cardProbabilities.isNotEmpty) {
        String resultCard = cards.last; // Card that will be left on field
        double cardVal = cardValue(resultCard);

        // Check if target values (double/half) are likely hard for player to hit
        List<double> targets = [cardVal * 2, cardVal / 2];
        for (double target in targets) {
          // Check timeout during nested loops
          if (DateTime.now().difference(startTime) > maxEvaluationTime) {
            break;
          }

          bool targetIsHard = true;
          // Limit the search to prevent excessive loops
          int checkedCards = 0;
          for (String possibleCard in cardProbabilities.keys) {
            if (checkedCards++ > 20) break; // Limit iterations

            if (cardValue(possibleCard) == target &&
                (cardProbabilities[possibleCard] ?? 0) > 0.2) {
              targetIsHard = false;
              break;
            }
          }
          if (targetIsHard) targetDifficultyBonus += 2;
        }
      }

      return baseScore +
          efficiencyBonus -
          conservationPenalty +
          targetDifficultyBonus;
    } catch (e) {
      return play['score'].toDouble() * 10; // Fallback to base score
    }
  }

  void checkForWin() {
  if (gameOver) return; // Add this line to prevent duplicate calls

  // Arcade mode doesn't use prize cards - game ends when timer reaches 0
  if (gameMode == 'arcade') return;

  if (playerPrizeCards.isEmpty) {
    HapticFeedback.mediumImpact();
    // ADDED: Stop any currently playing sounds before game over sound
    _audioPlayer.stop();

    final trialComplete = gameMode != 'trials' || _trialObjectiveMet();
    setState(() {
      message = trialComplete ? "You win!" : "Trial missed";
      isPlayerTurn = false;
      gameOver = true;
      winner = trialComplete ? 'player' : 'miss';
      // Update win streak only for single-player (AI) mode on Sharp difficulty.
      // Multiplayer win streaks are tracked via Firebase and should NOT
      // affect the global high score or unlocks.
      // Win streaks and cardback unlocks are ONLY for Sharp difficulty (aiDifficulty == 3)
      if (gameMode == 'trials') {
        trialsStreak = trialComplete ? trialsStreak + 1 : 0;
        if (trialComplete) {
          _rememberTrialUnlock();
          trialWins += 1;
          if (trialsStreak > trialBestStreak) {
            trialBestStreak = trialsStreak;
          }
        }
      } else if (gameMode == 'human') {
        multiplayerWins += 1;
      } else if (gameMode != 'human' && aiDifficulty == 3) {
        winStreak += 1;
        _checkAndUpdateHighScore();
        totalWins += 1;
        _saveTotalWins(totalWins);
        // Perfect: the opponent never scored, so they still hold 3 prizes.
        perfectSharpStreak = opponentPrizeCards.length == 3 ? perfectSharpStreak + 1 : 0;
      }
      clearSelections();
    });
    turnTimer?.cancel();
    if (gameMode == 'trials' && trialComplete) {
      _unlockTrialCardbacks();
      _saveTrialWins(trialWins);
      _saveTrialBestStreak(trialBestStreak);
      if (!_trialWasCompleted) _playTrialFirstClearCelebration();
    }
    _savePlaymatProgress();
    _unlockPlaymatsIfNeeded();

    // Sync game over state to Firebase
    if (gameMode == 'human') {
      _updateFirebaseGameOverState('player');
    }

    Future.delayed(const Duration(milliseconds: 100), () {
      if (trialComplete) {
        playGameWinSound();
      } else {
        playGameLossSound();
      }
    });
  } else if (opponentPrizeCards.isEmpty) {
    HapticFeedback.mediumImpact();
    setState(() {
      message = "Opponent wins!";
      isPlayerTurn = false;
      gameOver = true;
      winner = 'opponent';
      // FIX: In multiplayer, opponent winning should still increment their streak
      // which is tracked in Firebase. Reset local streak since we lost.
      if (gameMode == 'trials') {
        trialsStreak = 0;
      } else if (gameMode == 'human') {
        multiplayerLosses += 1;
        winStreak = 0;
      } else {
        winStreak = 0;
        if (aiDifficulty == 3) perfectSharpStreak = 0;
      }
      clearSelections();
    });
    turnTimer?.cancel();
    if (gameMode == 'human' ||
        (gameMode != 'trials' && aiDifficulty == 3)) {
      _savePlaymatProgress();
    }

    // Sync game over state to Firebase
    if (gameMode == 'human') {
      _updateFirebaseGameOverState('opponent');
    }

    Future.delayed(const Duration(milliseconds: 100), () {
      playGameLossSound();
    });
  }
}

  Future<void> _updateFirebaseGameOverState(String winner) async {
  if (roomCode == null || playerId == null || opponentId == null) return;

  try {
    final DatabaseReference roomRef =
        FirebaseDatabase.instance.ref('rooms/$roomCode');

    // Get current win streaks to update them
    final winnerId = winner == 'player' ? playerId : opponentId;
    final loserId = winner == 'player' ? opponentId : playerId;
    final currentWinnerStreak = multiplayerWinStreaks[winnerId] ?? 0;
    final currentWinnerMatchWins = multiplayerMatchWins[winnerId] ?? 0;

    // FIX: Update local map immediately so timer calculation works on rematch
    setState(() {
      multiplayerWinStreaks[winnerId!] = currentWinnerStreak + 1;
      multiplayerWinStreaks[loserId!] = 0;
      multiplayerMatchWins[winnerId] = currentWinnerMatchWins + 1;
    });

    await roomRef.update({
      'gameState': 'gameOver',
      'winner': winnerId,
      'winnerMessage': winner == 'player' ? 'You win!' : 'Opponent wins!',
      'rematchRequests': {}, // Reset rematch requests
      // Winner's streak increases, loser's resets to 0
      'winStreaks/$winnerId': multiplayerWinStreaks[winnerId],
      'winStreaks/$loserId': 0,
      'matchWins/$winnerId': multiplayerMatchWins[winnerId],
    });
  } catch (e) {
  }
}

  static const List<String> _cardPlaySounds = [
    'sounds/cardplay1.mp3',
    'sounds/cardplay2.mp3',
    'sounds/cardplay3.mp3',
    'sounds/cardplay4.mp3',
  ];
  final List<String> _cardPlaySoundQueue = [];
  String? _lastCardPlaySound;

  /// Shuffled round-robin: every sound plays once per cycle in random order,
  /// and the same sound is never played twice in a row across cycles.
  String _nextCardPlaySound() {
    if (_cardPlaySoundQueue.isEmpty) {
      _cardPlaySoundQueue.addAll(_cardPlaySounds);
      _cardPlaySoundQueue.shuffle(Random());
      if (_cardPlaySoundQueue.first == _lastCardPlaySound) {
        final swap = _cardPlaySoundQueue.removeAt(0);
        _cardPlaySoundQueue.add(swap);
      }
    }
    return _lastCardPlaySound = _cardPlaySoundQueue.removeAt(0);
  }

  Future<void> playCardSound() async {
    try {
      await _audioPlayer.stop();
      await _playScaled(_audioPlayer, _nextCardPlaySound(), 1.0);
    } catch (e) {
    }
  }

  /// Mid-game point cue: winplay on the first earned point, winplay2 on every
  /// later non-final point (including the 3rd point in 4-stock / Lucky games).
  /// A scoring play that includes the charmed card uses [charmedwinplay2]
  /// instead. The last prize uses [playGameWinSound] instead.
  Future<void> playPrizeCardSound({bool charmed = false}) async {
    try {
      await _audioPlayer.stop();
      final String soundFile;
      if (charmed) {
        soundFile = 'sounds/charmedwinplay2.mp3';
      } else if (playerValidPlaysCount >= 2) {
        soundFile = 'sounds/winplay2.mp3';
      } else {
        soundFile = 'sounds/winplay.mp3';
      }
      await _playScaled(_audioPlayer, soundFile, _resultSoundGain);
    } catch (e) {
    }
  }

  Future<void> playOpponentPrizeCardSound({bool charmed = false}) async {
    try {
      await _oppWinAudioPlayer.stop();
      final soundFile = charmed
          ? 'sounds/charmedoppwinplay.mp3'
          : 'sounds/oppwinplay.mp3';
      await _playScaled(_oppWinAudioPlayer, soundFile, _resultSoundGain);
    } catch (e) {
    }
  }

  Future<void> playArcadeStreakSound() async {
    try {
      await _audioPlayer.stop();
      // Determine sound based on consecutive valid plays
      // NOTE: consecutivePlayerWins is already incremented at this point
      String soundFile;
      print('\n>>> playArcadeStreakSound CALLED <<<');
      print('    consecutivePlayerWins = $consecutivePlayerWins');
      print('    playerValidPlaysCount = $playerValidPlaysCount');
      if (consecutivePlayerWins == 1) {
        // First valid play in streak (just incremented from 0 to 1)
        soundFile = 'sounds/winplay.mp3';
        print('    CONDITION MET: consecutivePlayerWins == 1 (first valid play)');
        print('    Selected: winplay.mp3 (first valid play)');
      } else if (consecutivePlayerWins == 2) {
        // Second consecutive valid play (just incremented from 1 to 2)
        soundFile = 'sounds/winplay2.mp3';
        print('    CONDITION MET: consecutivePlayerWins == 2 (second consecutive valid play)');
        print('    Selected: winplay2.mp3 (second consecutive valid play)');
      } else {
        // Third or more consecutive valid plays (incrementec from 2+ to 3+)
        soundFile = 'sounds/gamewin.mp3';
        print('    CONDITION MET: consecutivePlayerWins >= 3 (value = $consecutivePlayerWins)');
        print('    Selected: gamewin.mp3 (third+ consecutive valid plays)');
      }
      print('    Now playing: $soundFile');
      await _playScaled(_audioPlayer, soundFile, _resultSoundGain);
      print('    Sound play initiated\n');
    } catch (e) {
      print('ERROR in playArcadeStreakSound: $e');
    }
  }

  Future<void> playGameWinSound() async {
    try {
      await _playScaled(_gameOverAudioPlayer, 'sounds/gamewin.mp3', _resultSoundGain);
    } catch (e) {
    }
  }

  /// During tutorial: winplay (1st), winplay2 (any later non-final), gamewin (last).
  Future<void> _playTutorialPrizeSound(int prizeCountBeforeRemoval) async {
    try {
      if (prizeCountBeforeRemoval == 1) {
        await _playScaled(_gameOverAudioPlayer, 'sounds/gamewin.mp3', _resultSoundGain);
      } else {
        await _audioPlayer.stop();
        // First point is when still at full stocks (3 in the tutorial); after that
        // every non-final point uses winplay2 — same rule as 4-stock modes.
        final path = prizeCountBeforeRemoval >= 3
            ? 'sounds/winplay.mp3'
            : 'sounds/winplay2.mp3';
        await _playScaled(_audioPlayer, path, _resultSoundGain);
      }
    } catch (e) {}
  }

  Future<void> playGameLossSound() async {
    try {
      await _playScaled(_gameOverAudioPlayer, 'sounds/gameloss.mp3', _resultSoundGain);
    } catch (e) {
    }
  }

  void _triggerScoreShake() {
    _scoreShakeController.forward(from: 0.0);
  }

  Future<void> playModifierSound() async {
    try {
      await _audioPlayer.stop();
      await _playScaled(_audioPlayer, 'sounds/modplay.mp3', 1.0);
    } catch (e) {
    }
  }

  Future<void> playTapSound() async {
    try {
      await _tapAudioPlayer.stop();
      await _tapAudioPlayer.resume();
    } catch (e) {
    }
  }

  /// Time left in the opening deal, or 0 once the cards have landed.
  /// The deal clock is the same one the card flight uses, so the turn timer
  /// starts as the last card arrives.
  int _openingDealHoldMs() {
    if (!GameVisuals.isTactile || isTutorialActive || showInitialOverlay) return 0;
    final count = _tactileDealCount();
    // Cards are not on the board yet (a rematch clears them, then deals).
    // Wait for the layout that actually plays the deal instead of ticking now.
    if (count <= 0) return -1;
    final elapsed = _tactileDealElapsedMs();
    if (elapsed == null) return 0;
    final left = TactileDealTiming.totalMs(count) - elapsed;
    return left > 32 ? left : 0;
  }

  /// True while the tactile opening deal is still on screen (no 32ms early-out).
  /// Used so the AI cannot lead under the shuffling deck.
  bool _openingDealInProgress() {
    if (!GameVisuals.isTactile || isTutorialActive || showInitialOverlay) return false;
    final count = _tactileDealCount();
    if (count <= 0) return true;
    final elapsed = _tactileDealElapsedMs();
    if (elapsed == null) return false;
    return elapsed < TactileDealTiming.totalMs(count);
  }

  void _assignTurnSeconds() {
    // Rushed (player only): holding the rushed rank forces a 2s turn clock,
    // overriding other turn-clock trials in 2X. Shared match countdowns keep
    // their budget and are not rewritten here.
    if (!_trialsUseSharedClock &&
        isPlayerTurn &&
        _handHasRushed(playerHand)) {
      timerSeconds = 2;
      return;
    }
    if (gameMode == 'trials' && _timerTrialKind != null) {
      // Countdown trials keep a shared budget; setup seeds it once and plays only pause it.
      if (_trialsUseSharedClock) return;
      timerSeconds = trialClockSeconds(_timerTrialKind!);
      return;
    }
    int baseTime;
    if (aiDifficulty == 1) {
      baseTime = 10;
    } else if (aiDifficulty == 2) {
      baseTime = 8;
    } else {
      baseTime = 6;
    }

    if (gameMode == 'human') {
      // Dynamic timer based on player's consecutive wins (6 seconds base, -1 per win, min 4)
      final myWinStreak = multiplayerWinStreaks[playerId] ?? 0;
      timerSeconds = (6 - myWinStreak).clamp(4, 6);
    } else if (aiDifficulty == 3) {
      int timeReduction = (winStreak).clamp(0, 3);
      timerSeconds = (baseTime - timeReduction).clamp(4, baseTime);
    } else {
      timerSeconds = baseTime;
    }
  }

  void _holdTimerForOpeningDeal(int holdMs) {
    _openingDealGate?.cancel();
    _openingDealGate = Timer(Duration(milliseconds: holdMs), () {
      _openingDealGate = null;
      if (!mounted || showInitialOverlay || isSearchingForGame || gameOver || _trialsBriefing) return;
      if (gameMode != 'arcade' && !isPlayerTurn) return;
      startTimer();
    });
  }

  void _invalidateOpponentTurns() {
    _opponentTurnEpoch++;
    _isOpponentTurnRunning = false;
  }

  @visibleForTesting
  int get debugOpponentTurnEpoch => _opponentTurnEpoch;

  @visibleForTesting
  void invalidateOpponentTurnsForTest() => _invalidateOpponentTurns();

  /// Schedules the AI after [delay], skipping stale calls from a prior deal.
  void _scheduleOpponentTurn([Duration delay = Duration.zero]) {
    final epoch = _opponentTurnEpoch;
    Future.delayed(delay, () {
      if (!mounted || epoch != _opponentTurnEpoch || gameOver || showInitialOverlay) return;
      if (isTutorialActive) return;
      if (!_againstAi && gameMode != 'arcade') return;
      opponentTurn();
    });
  }

  void startTimer() {
    // Don't start the clock on the home screen, during the tutorial, or while a quick-play search is still open.
    if (showInitialOverlay || isSearchingForGame || _trialsBriefing || gameOver || isTutorialActive) return;

    final holdMs = _openingDealHoldMs();
    if (holdMs < 0) {
      turnTimer?.cancel();
      return;
    }
    if (holdMs > 0) {
      turnTimer?.cancel();
      if (gameMode != 'arcade' && !_trialsUseSharedClock) {
        _assignTurnSeconds();
        if (mounted) setState(() {});
      }
      _holdTimerForOpeningDeal(holdMs);
      return;
    }
    _openingDealGate?.cancel();
    _openingDealGate = null;

    turnTimer?.cancel();

    final sharedTrialClock = _trialsUseSharedClock;

    // Arcade / countdown trials — don't reset; continue from the remaining budget.
    if (gameMode == 'arcade' || sharedTrialClock) {
      if (timerSeconds <= 0) {
        if (gameMode == 'arcade') {
          if (!gameOver) _handleArcadeGameOver();
        } else if (isPlayerTurn && !gameOver) {
          handlePlayerTimeout();
        }
        return;
      }
      if (isPlayerTurn) {
        _binaryFaceSeconds = timerSeconds;
        _playerTurnStartSeconds = timerSeconds;
      }
      setState(() {});
      _syncChaoticTimer();

      final arcadePeriod =
          gameMode == 'arcade' ? _arcadeTickPeriod : const Duration(seconds: 1);
      final rushedWhenStarted = _arcadeRushedInPlay;
      turnTimer = Timer.periodic(arcadePeriod, (timer) {
        if (!mounted) return;
        if (gameMode == 'arcade' && _arcadeRushedInPlay != rushedWhenStarted) {
          turnTimer?.cancel();
          if (timerSeconds > 0 && !gameOver) startTimer();
          return;
        }
        setState(() {
          timerSeconds--;
          if (isPlayerTurn) _binaryFaceSeconds = timerSeconds;
          if (gameMode == 'arcade') {
            // Wall-clock survival — don't double-count under 500ms rushed ticks.
            _arcadeSurvivalMs += arcadePeriod.inMilliseconds;
            arcadeSurvivalTime = _arcadeSurvivalMs ~/ 1000;
          }
        });
        if (timerSeconds <= 0) {
          turnTimer?.cancel();
          if (gameMode == 'arcade') {
            if (!gameOver) {
              _handleArcadeGameOver();
            }
          } else if (isPlayerTurn && !gameOver) {
            handlePlayerTimeout();
          }
        }
      });
      return;
    }

    _assignTurnSeconds();
    if (isPlayerTurn) {
      _binaryFaceSeconds = timerSeconds;
      _playerTurnStartSeconds = timerSeconds;
    }
    setState(() {});
    _syncChaoticTimer();

    turnTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      setState(() {
        timerSeconds--;
        if (isPlayerTurn) _binaryFaceSeconds = timerSeconds;
      });
      if (timerSeconds <= 0) {
        turnTimer?.cancel();
        if (isPlayerTurn && !gameOver) {
          handlePlayerTimeout();
        }
      }
    });
  }

  void handlePlayerTimeout() {
    // Don't handle timeout if we're on the initial overlay (user exited to menu)
    if (showInitialOverlay || gameOver || isTutorialActive) return;
    
    setState(() {
      message = "Time's up!";
      clearSelections();
      activePlayerModifier = null;
      activePlayerModifierIndex = null;
      showModifierSelection = false;
    });

    // NEW: Close ace dialog if it's open
    if (_aceDialogOpen && mounted) {
      Navigator.of(context).pop();
      _aceDialogOpen = false;
    }

    // Show grey shine animation on field card when player times out
    if (field.isNotEmpty) {
      setState(() {
        _showOpponentWinShine = true;
      });
      Future.delayed(const Duration(milliseconds: 850), () {
        if (mounted) {
          setState(() {
            _showOpponentWinShine = false;
          });
        }
      });
    }

    if (gameMode == 'human') {
      // Immediately update local activity log for instant feedback
      setState(() {
        activityLog.add('You timed out!');
        activityLogColor = Colors.redAccent;
      });
      
      _updateTimeoutPenaltyToFirebase().then((_) {
        if (mounted && !gameOver) {
          setState(() {
            isPlayerTurn = false;
            message = "You timed out - opponent gets a prize card!";
          });
        }
      }).catchError((error) {
        if (mounted && !gameOver) {
          setState(() {
            isPlayerTurn = false;
            message = "Time's up - opponent's turn!";
          });
          _updateFirebaseGameState();
        }
      });
    } else if (!gameOver && _againstAi) {
      // AI mode - opponent (AI) gets a prize card when human times out
      setState(() {
        activityLog.add('You timed out!');
        activityLogColor = Colors.redAccent;
      });
      
      if (opponentPrizeCards.isNotEmpty) {
        opponentPrizeCards.removeLast();
        // Only play sound if opponent still has prize cards left (not the final one)
        if (opponentPrizeCards.isNotEmpty) {
          playOpponentPrizeCardSound();
        }
        checkForWin();
      }
      isPlayerTurn = false;
      turnTimer?.cancel();
      if (!gameOver) {
        _scheduleOpponentTurn(const Duration(seconds: 1));
      }
    }
  }

 Future<void> _updateTimeoutPenaltyToFirebase() async {
  if (roomCode == null || opponentId == null || playerId == null) return;

  try {
    final DatabaseReference roomRef =
        FirebaseDatabase.instance.ref('rooms/$roomCode');

    final result = await roomRef.runTransaction((Object? current) {
      if (current == null) {
        return Transaction.abort();
      }

      final data = current as Map<dynamic, dynamic>;
      final currentTurn = data['turn'] as String?;
      final currentGameState = data['gameState'] as String?;

      if (currentTurn != playerId || currentGameState == 'gameOver') {
        return Transaction.abort();
      }

      // Initialize nested maps if they don't exist
      data['prizeCardCounts'] ??= {};
      data['playerPrizeCards'] ??= {};
      data['activityLog'] ??= [];

      // Get current OPPONENT prize count (opponent should get a prize card)
      final currentOpponentPrizeCount =
          (data['prizeCardCounts'] as Map)[opponentId] as int? ?? 3;

      // Decrease OPPONENT's prize card count (they draw a prize card - get closer to winning)
      final newOpponentPrizeCount =
          (currentOpponentPrizeCount > 0) ? currentOpponentPrizeCount - 1 : 0;
      (data['prizeCardCounts'] as Map)[opponentId] = newOpponentPrizeCount;

      // Update the OPPONENT's prize cards list
      final currentOpponentPrizeCards =
          (data['playerPrizeCards'] as Map)[opponentId] as List<dynamic>? ??
              List.generate(currentOpponentPrizeCount, (_) => 'cardback');

      // Create a mutable copy to avoid fixed-length list error
      final mutablePrizeCards = List<dynamic>.from(currentOpponentPrizeCards);

      if (mutablePrizeCards.isNotEmpty) {
        mutablePrizeCards.removeLast();
      }
      (data['playerPrizeCards'] as Map)[opponentId] = mutablePrizeCards;

      // Add timeout message to activity log
      final currentActivityLog = List<String>.from(
          (data['activityLog'] as List? ?? []).cast<String>());
      currentActivityLog
          .add('$playerId timed out - $opponentId gets prize card!');
      data['activityLog'] = currentActivityLog;

      // Add timeout penalty marker
      final timeoutId = DateTime.now().millisecondsSinceEpoch.toString();
      data['lastTimeoutPenalty'] = {
        'timeoutPlayer': playerId,
        'benefitPlayer': opponentId,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
        'id': timeoutId,
      };

      // FIX: Check if opponent won due to timeout
      if (newOpponentPrizeCount == 0) {
        // Opponent wins! Set game over state
        data['gameState'] = 'gameOver';
        data['winner'] = opponentId;
        data['winnerMessage'] = 'Opponent wins!';
        data['rematchRequests'] = {};
        
        // Get win streaks and update them
        final winStreaksData = data['winStreaks'] as Map<dynamic, dynamic>? ?? {};
        final opponentCurrentStreak = winStreaksData[opponentId] as int? ?? 0;

        final matchWinsFb = data['matchWins'] as Map<dynamic, dynamic>? ?? {};
        final opponentMatchWins = matchWinsFb[opponentId] as int? ?? 0;

        // Initialize winStreaks if not present
        data['winStreaks'] ??= {};
        (data['winStreaks'] as Map)[opponentId!] = opponentCurrentStreak + 1;
        (data['winStreaks'] as Map)[playerId!] = 0;

        data['matchWins'] ??= {};
        (data['matchWins'] as Map)[opponentId!] = opponentMatchWins + 1;
      } else {
        // Game continues - switch turn to opponent
        data['turn'] = opponentId;
      }

      return Transaction.success(data);
    });

    if (result.committed) {
      // FIX: Update local win streaks immediately if game ended
      final snapshot = await roomRef.get();
      if (snapshot.exists) {
        final data = snapshot.value as Map<dynamic, dynamic>;
        final gameState = data['gameState'] as String?;
        
        if (gameState == 'gameOver') {
          final winStreaksData = data['winStreaks'] as Map<dynamic, dynamic>? ?? {};
          final matchWinsSnap = data['matchWins'] as Map<dynamic, dynamic>? ?? {};
          setState(() {
            for (var entry in winStreaksData.entries) {
              multiplayerWinStreaks[entry.key as String] = entry.value as int? ?? 0;
            }
            for (var entry in matchWinsSnap.entries) {
              multiplayerMatchWins[entry.key as String] = entry.value as int? ?? 0;
            }

            // Update the local winStreak variable for UI display only
            // NOTE: Multiplayer streaks do NOT affect high score or cardback unlocks
            // Those are reserved for Sharp difficulty AI wins only
            if (playerId != null && multiplayerWinStreaks.containsKey(playerId)) {
              winStreak = multiplayerWinStreaks[playerId]!;
            }
          });
        }
      }
    } else {
      throw Exception('Transaction failed to commit');
    }
  } catch (e) {
    rethrow;
  }
}

  void handleOpponentTimeout() {
    // This method should only be called in AI mode
    // In multiplayer, opponent timeout is handled via Firebase sync
    if (!_againstAi) return;

    setState(() {
      message = "Opponent ran out of time!";
      if (playerPrizeCards.length < 3) {
        playerPrizeCards.add('prize');
        playerValidPlaysCount++; // Increment counter when opponent times out
        playPrizeCardSound();
      }
      isPlayerTurn = true;
    });

    startTimer();
  }

  int? get _trialLockedAce =>
      gameMode == 'trials'
          ? _activeTrials
              .map((s) => lockedAceValue(s.kind))
              .whereType<int>()
              .firstOrNull
          : null;

  /// Cards a side refills to each turn: 3 in the 3-card hand trial, else 2.
  int get _baseHandSize {
    if (gameMode != 'trials') return 2;
    var size = 2;
    for (final spec in _activeTrials) {
      final n = trialHandSize(spec.kind);
      if (n > size) size = n;
    }
    return size;
  }

  String _handCardFace(String card, int index) {
    if (isBinaryCard(card)) return _binaryResolvedFace(card);
    if (_climbAppliesTo(card)) return _climbResolvedFace(card);
    if (_chaoticAppliesTo(card, handIndex: index)) return _chaoticResolvedFace(card);
    if (card != 'a') return card;
    final locked = _trialLockedAce;
    if (locked != null) return '$locked';
    final chosen = _aceValueFromHandSwipe[index];
    if (chosen != null) return '$chosen';
    return card;
  }

  Future<List<int>> promptForAceValues(List<String> playedCards, List<int> playedIndices) async {
    List<int> aceOverrides = [];

    for (int i = 0; i < playedCards.length; i++) {
      final card = playedCards[i];
      final handIndex = i < playedIndices.length ? playedIndices[i] : -1;
      if (card == 'a') {
        final lockedAce = gameMode == 'trials'
            ? _activeTrials
                .map((s) => lockedAceValue(s.kind))
                .whereType<int>()
                .firstOrNull
            : null;
        if (lockedAce != null) {
          aceOverrides.add(lockedAce);
          continue;
        }
        if (handIndex >= 0 && _aceValueFromHandSwipe.containsKey(handIndex)) {
          aceOverrides.add(_aceValueFromHandSwipe[handIndex]!);
          continue;
        }
        setState(() {
          _aceDialogOpen = true;
        });

        int? aceValue = await (GameVisuals.isTactile
            ? showTactileDialog<int>(
                context: context,
                builder: (dialogContext) => TactileAceDialog(
                  onPick: (value) {
                    setState(() {
                      _aceDialogOpen = false;
                    });
                    Navigator.of(dialogContext).pop(value);
                  },
                ),
              )
            : showDialog<int>(
          context: context,
          barrierDismissible: false, // Prevent dismissing by tapping outside
          builder: (context) => AlertDialog(
            backgroundColor: Colors.black.withOpacity(0.9),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: const BorderSide(
                color: Color.fromARGB(255, 64, 182, 255),
                width: 1.5,
              ),
            ),
            title: const Text(
              'Choose Value',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Color.fromARGB(255, 64, 182, 255),
                fontWeight: FontWeight.bold,
                fontSize: 18,
                letterSpacing: 1.1,
                fontFamily: GameVisuals.fontFamily,
              ),
            ),
            content: const Text(
              '1 or 14?',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white70, fontSize: 15, fontFamily: GameVisuals.fontFamily),
            ),
            actionsAlignment: MainAxisAlignment.spaceEvenly,
            actions: [
              TextButton(
                style: TextButton.styleFrom(
                  backgroundColor: Colors.grey[900],
                  foregroundColor: const Color.fromARGB(255, 64, 182, 255),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 32, // Increased from 18
                    vertical: 16, // Increased from 8
                  ),
                  minimumSize: const Size(80, 56), // Added minimum size
                ),
                onPressed: () {
                  MenuSound.play();
                  setState(() {
                    _aceDialogOpen = false;
                  });
                  Navigator.of(context).pop(1);
                },
                child: const Text(
                  '1',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 24, // Increased from 16
                    letterSpacing: 1.2,
                    fontFamily: GameVisuals.fontFamily,
                  ),
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  backgroundColor: Colors.grey[900],
                  foregroundColor: const Color.fromARGB(255, 64, 182, 255),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 32, // Increased from 18
                    vertical: 16, // Increased from 8
                  ),
                  minimumSize: const Size(80, 56), // Added minimum size
                ),
                onPressed: () {
                  MenuSound.play();
                  setState(() {
                    _aceDialogOpen = false;
                  });
                  Navigator.of(context).pop(14);
                },
                child: const Text(
                  '14',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 24, // Increased from 16
                    letterSpacing: 1.2,
                    fontFamily: GameVisuals.fontFamily,
                  ),
                ),
              ),
            ],
          ),
        ));

        setState(() {
          _aceDialogOpen = false;
        });

        // Check if turn ended while dialog was open
        if (!isPlayerTurn || gameOver) {
          // Turn ended, return default values for remaining aces
          aceOverrides.add(14); // Default to 14
          int remainingAces =
              playedCards.where((c) => c == 'a').length - aceOverrides.length;
          for (int i = 0; i < remainingAces; i++) {
            aceOverrides.add(14);
          }
          break;
        }

        aceOverrides.add(aceValue ?? 14);
      }
    }

    // Ensure we have values for all aces
    int aceCount = playedCards.where((c) => c == 'a').length;
    while (aceOverrides.length < aceCount) {
      aceOverrides.add(14);
    }

    return aceOverrides;
  }

  void _trackPlayedCards(List<String> cards, bool isPlayer) {
    for (String card in cards) {
      playedCardCounts[card] = (playedCardCounts[card] ?? 0) + 1;
      gameHistory.add(card);
      totalCardsPlayed++;

      // Track player patterns specifically
      if (isPlayer) {
        playerPlayPatterns[card] = (playerPlayPatterns[card] ?? 0) + 1;
      }
    }
  }

  Future<void> playSelectedCards() async {
    if (!isPlayerTurn || gameOver || selectedIndices.isEmpty) return;

    // Tutorial validation for play button
    if (isTutorialActive) {
      final step = tutorialSteps[currentTutorialStep];
      if (step.requiredAction == RequiredAction.tap5And2ThenPlay) {
        if (selectedIndices.length == 2) {
          final cards = selectedIndices.map((i) => playerHand[i]).toList();
          if (cards.contains('5') && cards.contains('2')) {
            _performTutorialMultiCardPlay();
            return;
          }
        }
        return;
      } else if (step.requiredAction == RequiredAction.tap12And4ChangeToMinusThenPlay) {
        if (selectedIndices.length == 2 && selectedOps.isNotEmpty && selectedOps[0] == '-') {
          final cards = selectedIndices.map((i) => playerHand[i]).toList();
          if (cards.contains('q') && cards.contains('4')) {
            _performTutorialMultiCardPlay();
            return;
          }
        }
        return;
      } else {
        return;
      }
    }

    // Add Firebase turn validation for multiplayer
    if (gameMode == 'human' && roomCode != null) {
      try {
        final roomRef = FirebaseDatabase.instance.ref('rooms/$roomCode');
        final snapshot = await roomRef.child('turn').get();
        final currentTurn = snapshot.value as String?;

        if (currentTurn != playerId) {
          setState(() {
            message = "Not your turn!";
            clearSelections();
          });
          return;
        }
      } catch (e) {
        return;
      }
    }

    // Handle rewind modifier
    if (activePlayerModifier == 'rewind') {
      if (field.length > 1) {
        setState(() {
          field.removeLast();
          if (fieldPlayedByPlayer.isNotEmpty) fieldPlayedByPlayer.removeLast();

          // Remove the corresponding ace value from history
          if (fieldAceValueHistory.isNotEmpty) {
            fieldAceValueHistory.removeLast();
          }

          // Restore proper ace value if the new last card is an ace
          if (field.isNotEmpty && field.last == 'a') {
            if (fieldAceValueHistory.isNotEmpty) {
              fieldAceValue = fieldAceValueHistory.last;
            } else {
              fieldAceValue = null;
            }
          } else {
            fieldAceValue = null;
          }

          _markModifierUsed('rewind');
          activePlayerModifier = null;
          activePlayerModifierIndex = null;
          activityLog.add('Field rewound!');
        });
        // Continue with normal play - do NOT return here
      }
    }

    // Handle draw1 modifier
    if (activePlayerModifier == 'draw1') {
      setState(() {
        playerMaxHandSize = _baseHandSize + 1; // Temporarily increase hand size
        safeDrawCards(playerHand, playerDrawPile, 1);
        _markModifierUsed('draw1');
        activePlayerModifier = null;
        activePlayerModifierIndex = null;
        activityLog.add('Drew extra card!');
      });
      // Continue with normal play
    }

    HapticFeedback.lightImpact();

    selectedIndices.removeWhere((i) => i < 0 || i >= playerHand.length);

    if (!isSelectionValidForPlay()) {
      clearSelections();
      return;
    }

    List<String> playedCards = _resolveBinaryCards(
      selectedIndices.map((i) => playerHand[i]).toList(),
      handIndices: List<int>.from(selectedIndices),
    );
    List<int> aceOverrides = await promptForAceValues(playedCards, selectedIndices);

    // In arcade mode, don't cancel timer - it runs continuously
    if (gameMode != 'arcade') {
      turnTimer?.cancel();
    }

    if (!isPlayerTurn || gameOver) {
      clearSelections();
      return;
    }

    // Validate all indices are still valid
    List<int> originalIndices = List.from(selectedIndices);
    selectedIndices.removeWhere((i) => i < 0 || i >= playerHand.length);

    if (selectedIndices.isEmpty ||
        selectedIndices.length != originalIndices.length) {
      clearSelections();
      return;
    }

    playedCards = _resolveBinaryCards(
      selectedIndices.map((i) => playerHand[i]).toList(),
      handIndices: List<int>.from(selectedIndices),
    );

    while (selectedOps.length < selectedIndices.length - 1) {
      selectedOps.add('+');
    }
    while (selectedOps.length > selectedIndices.length - 1) {
      selectedOps.removeLast();
    }

    if (_againstAi) {
      _trackPlayedCards(playedCards, true);
    }

    // Handle hand size reset logic for 3-card hands
    if (playerMaxHandSize == _baseHandSize + 1 && selectedIndices.length == 1) {
      playerMaxHandSize = _baseHandSize;
    }

    List<String> savedSelectedOps = List.from(selectedOps);
    final appliedModifiers = _selectedPlayModifiers();
    String? appliedModifier = _selectedPlayModifierLabel();

    // Validate the move BEFORE updating local state
    bool isFirstPlay = field.isEmpty;
    bool isValidMove = false;
    FieldPlayRelation? playRelation;
    String prevFieldCard = field.isNotEmpty ? field.last : '2';
    final int? prevFieldAceValue = fieldAceValue;

    if (!isFirstPlay) {
      // FIXED: Pass the modifier to validation
      isValidMove = isValidPlay(
          playedCards, selectedOps, prevFieldCard, aceOverrides,
          fieldAceValue: fieldAceValue,
          appliedModifiers: appliedModifiers);
      if (isValidMove &&
          gameMode == 'trials' &&
          _activeTrials.any((s) =>
              s.kind == TrialKind.doublesOnly ||
              s.kind == TrialKind.halvesOnly ||
              s.kind == TrialKind.matchingOnly ||
              s.kind == TrialKind.finishByDoubling ||
              s.kind == TrialKind.finishByHalving ||
              s.kind == TrialKind.finishByMatching)) {
        playRelation = _playFieldRelation(
          playedCards,
          savedSelectedOps,
          prevFieldCard,
          aceOverrides,
          appliedModifiers: appliedModifiers,
          lastFieldAceValue: prevFieldAceValue,
        );
      }
    }

    // 3X Arcade tags on the cards about to leave the hand.
    final playedArcadeGimmicks = <ArcadeGimmick>{
      for (final i in selectedIndices) ..._playerArcadeTagsAt(i),
    };

    // Remove cards from hand
    List<int> validatedIndices = [];
    for (int index in selectedIndices) {
      if (index >= 0 && index < playerHand.length) {
        validatedIndices.add(index);
      } else {
        clearSelections();
        return;
      }
    }

    validatedIndices.sort((a, b) => b.compareTo(a));
    for (int index in validatedIndices) {
      _removeArcadeHandAt(playerHand, playerArcadeGimmicks, index);
    }
    _aceValueFromHandSwipe.clear();

    clearSelections();
    if (mounted) {
      setState(() {
        _swipingCardIndex = null;
        _swipingModifierIndex = null;
        _swipingOperatorIndex = null;
        _swipingAceIndex = null;
        _swipeTiltAmount = 0.0;
        _swipeAceAmount = 0.0;
        _swipeAceDirection = -1;
        _swipeDirection = 1;
        _swipeOperatorStartValue = null;
      });
    }

    // Add cards to field with proper reordering
    List<String> cardsToAdd = List.from(playedCards);
    if (cardsToAdd.length > 1) {
      List<double> values = [];
      int aceIdx = 0;
      for (int i = 0; i < cardsToAdd.length; i++) {
        if (cardsToAdd[i] == 'a') {
          int aceValue = 14;
          if (aceIdx < aceOverrides.length) {
            aceValue = aceOverrides[aceIdx];
          }
          values.add(cardValue('a', aceOverride: aceValue));
          aceIdx++;
        } else {
          values.add(cardValue(cardsToAdd[i]));
        }
      }

      double minValue = values.reduce(min);
      int minIdx = values.indexOf(minValue);
      if (minIdx != values.length - 1) {
        String tempCard = cardsToAdd[minIdx];
        cardsToAdd.removeAt(minIdx);
        cardsToAdd.add(tempCard);
      }
    }

    for (var card in cardsToAdd) {
      field.add(card);
      fieldPlayedByPlayer.add(true);
    }

    // Track ace values for rewind — one entry per field card (same order as cardsToAdd).
    // Every ace must store its 1/14 override, not only the last ace, so rewinding after a
    // higher card on top (e.g. ace-as-1 then king) restores the ace correctly.
    int aceIdx = 0;
    for (int i = 0; i < cardsToAdd.length; i++) {
      String card = cardsToAdd[i];
      if (card == 'a') {
        int aceValue = aceIdx < aceOverrides.length ? aceOverrides[aceIdx] : 14;
        fieldAceValueHistory.add(aceValue);
        aceIdx++;
      } else {
        fieldAceValueHistory.add(null);
      }
    }

    // Handle Ace value
    if (field.isNotEmpty && field.last == 'a') {
      if (cardsToAdd.isNotEmpty &&
          cardsToAdd.last == 'a' &&
          aceOverrides.isNotEmpty) {
        fieldAceValue = aceOverrides.last;
      } else {
        fieldAceValue = 14;
      }
    } else {
      fieldAceValue = null;
    }

    // Create play description with modifier info
    String playDescription =
        _createPlayDescription(playedCards, savedSelectedOps, aceOverrides);
    if (appliedModifiers.isNotEmpty) {
      playDescription += ' (${appliedModifier ?? appliedModifiers.join('+')})';
      _markAppliedPlayModifiers();
      if (appliedModifiers.contains('shield')) {
        _shieldUsedThisTurn = true;
        _shieldBlocksOpponentPoint = true;
      }
    }

    activityLog.add(playDescription);
    playCardSound();

// Handle scoring and special cases
    if (isFirstPlay) {
      activityLogColor = Colors.white;
      safeDrawCards(playerHand, playerDrawPile, _baseHandSize);
      // In arcade mode, reset shuffle availability for new turn
      if (gameMode == 'arcade') {
        hasShuffledThisTurn = false;
      }
    } else if (isValidMove) {
  activityLogColor = Colors.greenAccent;
  
  // Arcade mode: award points and adjust timer
  if (gameMode == 'arcade') {
    print('\n>>>>> VALID ARCADE PLAY DETECTED >>>>>');
    print('      Before _awardArcadePoints - consecutivePlayerWins = $consecutivePlayerWins');
    _noteArcadeOneSecondOutcome(scored: true);
    _awardArcadePoints(
        charmed: playedArcadeGimmicks.contains(ArcadeGimmick.charmed));
    print('      After _awardArcadePoints - consecutivePlayerWins = $consecutivePlayerWins');
    
    // Refresh player modifiers on valid play
    _refreshPlayerModifiersOnWin(
        appliedModifiers.isEmpty ? null : appliedModifiers.first);
    
    HapticFeedback.mediumImpact();
    _triggerScoreShake(); // Shake arcade score on valid play
    playerValidPlaysCount++; // Increment counter on valid play
    print('      Incremented playerValidPlaysCount to $playerValidPlaysCount');
    
    // Adjust timer FIRST to increment consecutivePlayerWins, then play sound based on new value
    print('      About to call _adjustArcadeTimer');
    _adjustArcadeTimer(
        playerWon: true,
        cardsUsed: playedCards.length,
        usedModifier: appliedModifier,
        charmed: playedArcadeGimmicks.contains(ArcadeGimmick.charmed));
    print('      After _adjustArcadeTimer - consecutivePlayerWins = $consecutivePlayerWins');
    
    // Play arcade streak sound based on consecutive valid plays (NOW consecutivePlayerWins is updated)
    print('      About to call playArcadeStreakSound, consecutivePlayerWins = $consecutivePlayerWins');
    playArcadeStreakSound();
    
    print('<<<<< VALID ARCADE PLAY COMPLETE <<<<<\n');
    
    // Trigger shine animation
    setState(() {
      _showPrizeWinShine = true;
    });
    Future.delayed(const Duration(milliseconds: 800), () {
      if (mounted) {
        setState(() {
          _showPrizeWinShine = false;
        });
      }
    });
  } else if (playerPrizeCards.isNotEmpty) {
    final grantsPrize = _trialAllowsPrize(
        appliedModifiers.isNotEmpty ? appliedModifiers.first : null,
        savedSelectedOps,
        relation: playRelation);
    if (grantsPrize) {
    final prizesBefore = playerPrizeCards.length;
    HapticFeedback.mediumImpact();
    playerPrizeCards.removeLast();
    _noteTrialPoint(
        prizesBefore,
        appliedModifiers.isNotEmpty ? appliedModifiers.first : null,
        playedCards,
        aceOverrides,
        ops: savedSelectedOps,
        relation: playRelation,
        appliedModifiers: appliedModifiers);
    _applyCharmBonus(playedCards, forPlayer: true);
    _biasSizeTrialNextDraw(prizesBefore);
    // Only play sound if not the final prize card
    if (playerPrizeCards.isNotEmpty) {
      playerValidPlaysCount++; // Increment counter on valid play
      final charmed = _activeCharmedRank;
      playPrizeCardSound(
        charmed: charmed != null && playedCards.contains(charmed),
      );
    }
    // Trigger shine animation on winning card
    setState(() {
      _showPrizeWinShine = true;
    });
        Future.delayed(const Duration(milliseconds: 800), () {
          if (mounted) {
            setState(() {
              _showPrizeWinShine = false;
            });
          }
        });
    } else {
      activityLog.add('No point');
    }
    }
      safeDrawCards(playerHand, playerDrawPile, _baseHandSize);
      playerMaxHandSize = _baseHandSize;
    } else {
      activityLogColor = Colors.white;
      safeDrawCards(playerHand, playerDrawPile, _baseHandSize);
      playerMaxHandSize = _baseHandSize;
      
      _applyHexedPenalty(playedCards, forPlayer: true);

      // Arcade mode: reset player streak on invalid play
      if (gameMode == 'arcade') {
        print('      [ARCADE] Invalid play detected - resetting consecutivePlayerWins from $consecutivePlayerWins to 0');
        // Count before Hexed can pull the clock off 1s.
        final forcedOver = _noteArcadeOneSecondOutcome(scored: false);
        setState(() {
          consecutivePlayerWins = 0;
          // Hexed miss: extra time sting (no prize stocks in Arcade).
          if (playedArcadeGimmicks.contains(ArcadeGimmick.hexed)) {
            timerSeconds = (timerSeconds - 2).clamp(0, 60);
            _floatingTextValue = '-2';
            _showFloatingText = true;
            _floatingTextController.forward(from: 0.0);
          }
        });
        // Hexed (or any clamp) can zero the clock without the 1s anti-stall path.
        if (forcedOver || timerSeconds <= 0) {
          if (!forcedOver && !gameOver) {
            turnTimer?.cancel();
            _handleArcadeGameOver();
          }
          clearSelections();
          _clearActiveModifierSelection();
          return;
        }
      }
    }

    safeDrawCards(playerHand, playerDrawPile, _baseHandSize);
    if (_trialEquipPending) {
      _trialEquipPending = false;
      _equipTrialCard();
    }

    setState(() {
      if (gameMode == 'human') {
        message = "Sending move...";
      } else {
        isPlayerTurn = false;
        message = "Opponent's turn!";
      }
    });

    // Update Firebase with modifier information
    if (gameMode == 'human') {
      this.playedCards = cardsToAdd;
      selectedOps = savedSelectedOps;
      this.appliedModifier = appliedModifier; // FIXED: Store applied modifier
      await _updateFirebaseGameState();
    } else if (!gameOver && (_againstAi || gameMode == 'arcade')) {
      turnTimer?.cancel();
      final delay = gameMode == 'arcade' ? const Duration(milliseconds: 1200) : const Duration(milliseconds: 1500);
      _scheduleOpponentTurn(delay);
    }

    if (appliedModifiers.isNotEmpty) {
      setState(() => _clearActiveModifierSelection());
    }

    checkForWin();
    // A winning play can set gameOver after the AI turn was already queued; drop it.
    if (gameOver) _invalidateOpponentTurns();
  }

  void opponentTurn() async {
    // Run opponent AI in single-player or arcade mode (not during tutorial)
    if ((!_againstAi && gameMode != 'arcade') || gameOver || isTutorialActive) return;

    // Don't run if initial overlay is showing (user exited to menu)
    if (showInitialOverlay) return;

    if (gameOver) return;

    // Wait out the opening shuffle/deal once, then play — don't re-check afterward
    // (frame clock and fake-async can disagree slightly in tests).
    if (_openingDealInProgress()) {
      final epoch = _opponentTurnEpoch;
      final count = _tactileDealCount();
      final elapsed = _tactileDealElapsedMs() ?? 0;
      final left = count <= 0 ? 48 : TactileDealTiming.totalMs(count) - elapsed;
      await Future.delayed(Duration(milliseconds: left > 0 ? left : 16));
      if (!mounted || epoch != _opponentTurnEpoch || gameOver || showInitialOverlay) return;
      if (isTutorialActive) return;
    }
    // In arcade mode, pause timer while opponent plays; in other modes, cancel timer
    if (gameMode != 'arcade') {
      turnTimer?.cancel();
    } else {
      // Pause timer in arcade mode while waiting for AI opponent
      turnTimer?.cancel();
    }
    setState(() {});

    if (!mounted || gameOver || showInitialOverlay) return;

    // CRITICAL FIX: Add recursion prevention using class variable
    if (_isOpponentTurnRunning) {
      return;
    }
    _isOpponentTurnRunning = true;

    try {
      // SAFETY: Validate opponent has cards
      if (opponentActualHand.isEmpty) {
        setState(() {
          message = "Opponent has no cards left!";
          isPlayerTurn = true;
          _trialModUsedThisTurn = false;
          _copycatUsedThisTurn = false;
          _shieldUsedThisTurn = false;
          _shieldBlocksOpponentPoint = false;
        });
        startTimer();
        return;
      }

      // BULLETPROOF AI LOGIC STARTS HERE

      // Simple difficulty-based win chance
      double winChance;
      if (aiDifficulty == 1) {
        winChance = 0.67; // Easy should still be beatable
      } else if (aiDifficulty == 2) {
        winChance = 0.70; // Medium should be challenging but fair
      } else {
        // Hard difficulty scales with win streak but starts lower
        winChance = (0.82 + (winStreak * 0.02)).clamp(0.82, 1.0);
      }
      bool shouldTryToWin = Random().nextDouble() < winChance;

      // AI MODIFIER LOGIC - Handle special modifiers before card selection
      String? aiModifierToUse;

      // Get available modifiers for AI (but skip if difficulty is 1)
      List<String> availableModifiers = [];
      if (aiDifficulty > 1) {
        // Only use modifiers on Medium (2) and Hard (3) difficulty —
        // and only the dealt slots, not the full modifier map.
        for (final key in opponentAvailableModifiers) {
          if (!(opponentModifiers[key] ?? false)) {
            availableModifiers.add(key);
          }
        }
      }

      if (availableModifiers.isNotEmpty) {
// -0.5 logic - use when AI needs a slight adjustment to hit target
        if (availableModifiers.contains('-0.5') && field.isNotEmpty) {}

        // Rewind logic - use when field target is bad for AI
        if (availableModifiers.contains('rewind') && field.length > 1) {
          double fieldValue = field.last == 'a' && fieldAceValue != null
              ? fieldAceValue!.toDouble()
              : cardValue(field.last);
          // Use rewind if current target is hard to match
          if ([1, 13, 14].contains(fieldValue.toInt()) &&
              Random().nextDouble() < 0.3) {
            setState(() {
              field.removeLast();
              if (fieldPlayedByPlayer.isNotEmpty) fieldPlayedByPlayer.removeLast();

              // Remove the corresponding ace value from history
              if (fieldAceValueHistory.isNotEmpty) {
                fieldAceValueHistory.removeLast();
              }

              // Restore proper ace value if the new last card is an ace
              if (field.isNotEmpty && field.last == 'a') {
                if (fieldAceValueHistory.isNotEmpty) {
                  fieldAceValue = fieldAceValueHistory.last;
                } else {
                  fieldAceValue = null;
                }
              } else {
                fieldAceValue = null;
              }

              opponentModifiers['rewind'] = true;
              activityLog.add('Opponent rewound the field!');
              activityLogColor = Colors.orange;
            });
          }
        }

        // Draw1 logic - use when AI has a poor hand
        if (availableModifiers.contains('draw1') &&
            opponentActualHand.length < _baseHandSize + 1) {
          // Count high-value cards (harder to play strategically)
          int highCards = 0;
          for (String card in opponentActualHand) {
            double val = cardValue(card);
            if (val >= 10) highCards++;
          }
          // Use draw1 if mostly high cards
          if (highCards >= opponentActualHand.length * 0.6 &&
              Random().nextDouble() < 0.4) {
            setState(() {
              if (opponentActualDrawPile.isNotEmpty) {
                final base = opponentActualDrawPile.removeAt(0);
                if (gameMode == 'arcade') {
                  _appendArcadeDealt(
                      opponentActualHand, opponentArcadeGimmicks, base);
                } else {
                  opponentActualHand.add(base);
                }
                opponentHand.add('cardback');
              } else if (gameMode == 'arcade') {
                // Bottomless arcade deck for opponent
                final full = _createFullDeck();
                _appendArcadeDealt(
                  opponentActualHand,
                  opponentArcadeGimmicks,
                  full[Random().nextInt(full.length)],
                );
                opponentHand.add('cardback');
              }
              opponentModifiers['draw1'] = true;
              activityLog.add('Opponent drew an extra card!');
              activityLogColor = Colors.orange;
            });
          }
        }

        // Select calculation modifier for this play
        List<String> calcModifiers =
            availableModifiers.where(isValueModifier).toList();

        if (calcModifiers.isNotEmpty &&
            shouldTryToWin &&
            Random().nextDouble() < 0.3) {
          aiModifierToUse =
              calcModifiers[Random().nextInt(calcModifiers.length)];
        }
      }

      // STEP 1–2: Collect scoring plays; Winged may mulligan first when stuck
      // (or swap an unused winged card on Medium/Hard).
      final List<Map<String, dynamic>> validPlays =
          _aiPreparePlaysWithWinged(aiModifierToUse);

      // STEP 3: Choose the best play
      Map<String, dynamic>? chosenPlay;

      if (validPlays.isNotEmpty && shouldTryToWin) {
        // Sort by score (higher is better)
        validPlays.sort((a, b) => b['score'].compareTo(a['score']));
        chosenPlay = validPlays.first;
      } else if (validPlays.isNotEmpty && !shouldTryToWin) {
        // Sometimes play suboptimally on purpose
        chosenPlay = validPlays[Random().nextInt(validPlays.length)];
      } else {
        // FALLBACK: Play first card (this should rarely happen). In a Hexed trial,
        // prefer a card that is not cursed so the AI does not hand itself a penalty.
        final hexedCursed = gameMode == 'trials' ? _activeHexedRank : null;
        final fallbackIdx = hexedCursed == null
            ? 0
            : opponentActualHand.indexWhere((c) => c != hexedCursed).clamp(0, opponentActualHand.length - 1);
        final fallbackRaw = opponentActualHand[fallbackIdx];
        final fallbackReadings = _aiCardReadings(fallbackRaw);
        final fallbackBest = fallbackRaw == 'a'
            ? fallbackReadings.firstWhere((r) => r.value == 14,
                orElse: () => fallbackReadings.last)
            : fallbackReadings.reduce((a, b) => a.value >= b.value ? a : b);
        chosenPlay = {
          'indices': [fallbackIdx],
          'cards': [fallbackBest.playCard],
          'ops': [],
          'aceOverrides': List<int>.from(fallbackBest.aceOverrides),
          'isValid': false, // Mark as fallback
          'score': 0.0,
          'modifier': null,
        };
      }

      // STEP 4: Execute the chosen play
      List<int> indicesToPlay = List<int>.from(chosenPlay['indices']);
      // Search already picked concrete Binary faces; never re-bind them to the player timer.
      List<String> cardsToPlay = List<String>.from(chosenPlay['cards']).map((c) {
        final faces = binaryAiFaces(c);
        if (faces.isEmpty) return c;
        return cardValue(faces[0]) >= cardValue(faces[1]) ? faces[0] : faces[1];
      }).toList();
      List<String> opsToPlay = List<String>.from(chosenPlay['ops']);
      List<int> aceOverrides = List<int>.from(chosenPlay['aceOverrides']);
      bool isValidPlay = chosenPlay['isValid'];
      final usedModifiers = List<String>.from(
        chosenPlay['modifiers'] as List<dynamic>? ??
            (chosenPlay['modifier'] != null
                ? [chosenPlay['modifier'] as String]
                : const <String>[]),
      );

      for (final m in usedModifiers) {
        opponentModifiers[m] = true;
      }

      // Remove cards from AI hand (in reverse order to maintain indices)
      indicesToPlay.sort((a, b) => b.compareTo(a));
      for (int index in indicesToPlay) {
        _removeArcadeHandAt(opponentActualHand, opponentArcadeGimmicks, index);
      }

      // Update display hand
      for (int i = 0; i < cardsToPlay.length && opponentHand.isNotEmpty; i++) {
        opponentHand.removeAt(0);
      }

      setState(() {
        // Add cards to field (with proper reordering if multi-card)
        if (cardsToPlay.length > 1) {
          // Reorder so largest value goes first (game rule: highest value first)
          List<double> values = [];
          int aceOverrideIdx = 0; // Separate counter for ace overrides
          for (int i = 0; i < cardsToPlay.length; i++) {
            String card = cardsToPlay[i];
            if (card == 'a' && aceOverrideIdx < aceOverrides.length) {
              values.add(aceOverrides[aceOverrideIdx].toDouble());
              aceOverrideIdx++;
            } else {
              values.add(cardValue(card));
            }
          }

          int maxIndex = 0;
          double maxValue = values[0];
          for (int i = 1; i < values.length; i++) {
            if (values[i] > maxValue) {
              maxValue = values[i];
              maxIndex = i;
            }
          }

          // Move largest to front if it's not already there
          if (maxIndex != 0) {
            String tempCard = cardsToPlay[maxIndex];
            cardsToPlay.removeAt(maxIndex);
            cardsToPlay.insert(0, tempCard);

            if (aceOverrides.length > maxIndex) {
              int tempAce = aceOverrides[maxIndex];
              aceOverrides.removeAt(maxIndex);
              aceOverrides.insert(0, tempAce);
            }
          }
        }

        // Add to field
        field.addAll(cardsToPlay);
        fieldPlayedByPlayer.addAll(List.filled(cardsToPlay.length, false));

        // Trigger splash animation for opponent
        //_showCardSplash = true;

        // Set ace value if needed
        if (field.isNotEmpty && field.last == 'a') {
          fieldAceValue = aceOverrides.isNotEmpty ? aceOverrides.last : 14;
        } else {
          fieldAceValue = null;
        }

        // Create activity log message
        String playDescription = 'Opp played ';
        int aceOverrideIdx = 0; // Separate counter for ace overrides
        for (int i = 0; i < cardsToPlay.length; i++) {
          String card = cardsToPlay[i];
          String cardDisplay;

          if (card == 'a' && aceOverrideIdx < aceOverrides.length) {
            cardDisplay = aceOverrides[aceOverrideIdx].toString();
            aceOverrideIdx++;
          } else {
            cardDisplay = cardValue(card).toString().replaceAll('.0', '');
          }

          if (i == 0) {
            playDescription += cardDisplay;
          } else {
            String op = (i - 1) < opsToPlay.length ? opsToPlay[i - 1] : '+';
            playDescription += ' $op $cardDisplay';
          }
        }

        if (usedModifiers.isNotEmpty) {
          playDescription += ' (${usedModifiers.join('+')})';
        }

        activityLog.add(playDescription);
        playCardSound();
      });
      
      Future.delayed(const Duration(milliseconds: 350), () {
        if (mounted) {
          setState(() {
            _showCardSplash = false;
          });
        }
      });

      // Handle scoring
      bool isFirstPlay = field.length == cardsToPlay.length;

      if (isFirstPlay) {
        // First play - no prize
        activityLogColor = Colors.white;
      } else if (isValidPlay) {
        // Valid strategic play - AI gets prize card
        activityLogColor = Colors.redAccent;
        
        // Arcade mode: adjust timer for opponent win
        if (gameMode == 'arcade') {
          _adjustArcadeTimer(playerWon: false);
          if (timerSeconds <= 0 && !gameOver) {
            turnTimer?.cancel();
            _handleArcadeGameOver();
            return;
          }
          _refreshOpponentModifiersOnWin(
              usedModifiers.isEmpty ? null : usedModifiers.first);
          playOpponentPrizeCardSound();
          
          // Trigger opponent win shine animation
          _showOpponentWinShine = true;
          Future.delayed(const Duration(milliseconds: 800), () {
            if (mounted) {
              setState(() {
                _showOpponentWinShine = false;
              });
            }
          });
        } else if (opponentPrizeCards.isNotEmpty) {
          final awarded = _tryAwardOpponentPrize(charmCards: cardsToPlay);
          // Only play sound / shine when a prize was actually taken.
          if (awarded) {
            if (opponentPrizeCards.isNotEmpty) {
              final charmed = _activeCharmedRank;
              playOpponentPrizeCardSound(
                charmed: charmed != null && cardsToPlay.contains(charmed),
              );
            }
            // Trigger opponent win shine animation
            _showOpponentWinShine = true;
            Future.delayed(const Duration(milliseconds: 800), () {
              if (mounted) {
                setState(() {
                  _showOpponentWinShine = false;
                });
              }
            });
          }
        }
      } else {
        // Invalid play - no prize
        activityLogColor = Colors.white;
        _applyHexedPenalty(cardsToPlay, forPlayer: false);
        // Reset player streak on opponent invalid play (they didn't win)
        if (gameMode == 'arcade') {
          consecutiveOpponentWins = 0;
        }
      }

      // Replenish AI hand
      while (opponentActualHand.length < _baseHandSize) {
        if (opponentActualDrawPile.isNotEmpty) {
          final base = opponentActualDrawPile.removeAt(0);
          if (gameMode == 'arcade') {
            _appendArcadeDealt(opponentActualHand, opponentArcadeGimmicks, base);
          } else {
            opponentActualHand.add(base);
          }
        } else if (gameMode == 'arcade') {
          // Bottomless arcade deck for opponent
          final full = _createFullDeck();
          _appendArcadeDealt(
            opponentActualHand,
            opponentArcadeGimmicks,
            full[Random().nextInt(full.length)],
          );
        } else {
          break;
        }
      }
      while (opponentHand.length < _baseHandSize) {
        opponentHand.add('cardback');
      }

      // Check win condition
      checkForWin();
      if (gameOver) return;

      // End turn
      setState(() {
        isPlayerTurn = true;
        _trialModUsedThisTurn = false;
        _copycatUsedThisTurn = false;
        _shieldUsedThisTurn = false;
        // Shield only covers this opponent turn.
        _shieldBlocksOpponentPoint = false;
        message = "Your turn!";
        // Reset arcade shuffle for new turn
        if (gameMode == 'arcade') {
          hasShuffledThisTurn = false;
        }
      });

      // Restart timer for player's turn
      startTimer();
    } catch (e) {
      if (mounted) {
        setState(() {
          isPlayerTurn = true;
          message = "Your turn!";
          // Reset arcade shuffle for new turn
          if (gameMode == 'arcade') {
            hasShuffledThisTurn = false;
          }
        });
        // Restart timer for player's turn
        startTimer();
        if (gameMode != 'arcade') {
          startTimer();
        }
      }
    } finally {
      _isOpponentTurnRunning = false;
    }
  }

  bool _playReachesWithModifiers(
    double raw,
    double target,
    List<String> modifiers,
  ) =>
      reachesFieldWithModifiers(
        raw,
        target,
        modifiers,
        allowMatch: _trialAllowsMatchingPlay,
      );

  void _addAiValidPlay(
    List<Map<String, dynamic>> validPlays, {
    required List<int> indices,
    required List<String> cards,
    required List<String> ops,
    required List<int> aceOverrides,
    required double score,
    List<String> modifiers = const [],
  }) {
    validPlays.add({
      'indices': indices,
      'cards': cards,
      'ops': ops,
      'aceOverrides': aceOverrides,
      'isValid': true,
      'score': score,
      'modifiers': modifiers,
    });
  }

  void toggleCardSelection(int index) {
    if (index < 0 || index >= playerHand.length) {
      return;
    }

    // Tutorial validation for card tapping
    if (isTutorialActive && currentTutorialStep < tutorialSteps.length) {
      final step = tutorialSteps[currentTutorialStep];
      final cardValue = playerHand[index];
      if (step.requiredAction == RequiredAction.tap5And2ThenPlay) {
        if (selectedIndices.isEmpty && cardValue == '5') { /* allow */ }
        else if (selectedIndices.length == 1 && cardValue == '2') { /* allow */ }
        else if (selectedIndices.contains(index)) { /* allow deselection */ }
        else { return; }
      } else if (step.requiredAction == RequiredAction.tap12And4ChangeToMinusThenPlay) {
        if (selectedIndices.isEmpty && cardValue == 'q') { /* allow */ }
        else if (selectedIndices.length == 1 && cardValue == '4') { /* allow */ }
        else if (selectedIndices.contains(index)) { /* allow deselection */ }
        else { return; }
      } else {
        return;
      }
    }

    // Play tap sound for both selection and deselection
    playTapSound();

    HapticFeedback.lightImpact();
    setState(() {
      if (selectedIndices.contains(index)) {
        selectedIndices.remove(index);

        selectedOps.clear();
        for (int i = 0; i < selectedIndices.length - 1; i++) {
          selectedOps.add('+');
        }
      } else {
        if (selectedIndices.length < 3) {
          selectedIndices.add(index);

          selectedOps.clear();
          for (int i = 0; i < selectedIndices.length - 1; i++) {
            selectedOps.add('+');
          }
        }
      }

      if (selectedOps.length != (selectedIndices.length - 1).clamp(0, 2)) {
        selectedOps.clear();
        for (int i = 0; i < selectedIndices.length - 1; i++) {
          selectedOps.add('+');
        }
      }
    });
  }

void handleSwipeUpToPlay(int index) {
  if (!isPlayerTurn || gameOver || index < 0 || index >= playerHand.length) {
    return;
  }

  // Tutorial validation for swipe up
  if (isTutorialActive) {
    final step = tutorialSteps[currentTutorialStep];
    final cardVal = playerHand[index];
    if (step.requiredAction == RequiredAction.swipeUpCard4 && cardVal == '4') {
      _performTutorialSwipeUp(index);
      return;
    }
    if (step.requiredAction == RequiredAction.swipeUpCard10 && cardVal == '10') {
      _performTutorialSwipeUp(index);
      return;
    }
    return;
  }

  // Add Firebase turn validation for multiplayer
  if (gameMode == 'human' && roomCode != null) {
    FirebaseDatabase.instance
        .ref('rooms/$roomCode/turn')
        .get()
        .then((snapshot) {
      final currentTurn = snapshot.value as String?;
      if (currentTurn != playerId) {
        setState(() {
          message = "Not your turn!";
        });
        return;
      }

      // Proceed with instant play
      _instantPlayCard(index);
    }).catchError((e) {
      return;
    });
  } else {
    // AI mode - play immediately
    _instantPlayCard(index);
  }
}

void _instantPlayCard(int index) async {
  HapticFeedback.lightImpact();

  // Set the selection internally WITHOUT triggering visual feedback
  selectedIndices = [index];
  selectedOps = [];

  // Play the card immediately without setState (no visual selection)
  await playSelectedCards();
}

  void toggleOperation(int opIndex) {
    if (opIndex < 0 || opIndex >= selectedOps.length) {
      return;
    }

    // Tutorial validation for operator toggle
    if (isTutorialActive) {
      final step = tutorialSteps[currentTutorialStep];
      if (step.requiredAction == RequiredAction.tap12And4ChangeToMinusThenPlay) {
        if (selectedIndices.length == 2) {
          final cards = selectedIndices.map((i) => playerHand[i]).toList();
          if (cards.contains('q') && cards.contains('4')) { /* allow */ }
          else { return; }
        } else { return; }
      } else { return; }
    }

    playTapSound();

    HapticFeedback.selectionClick();
    setState(() {
      selectedOps[opIndex] = selectedOps[opIndex] == '+' ? '-' : '+';
    });
  }

  Widget buildTimer({required bool isMobile, required bool isTablet, bool isSmallPhone = false, bool isShortScreen = false}) {
    final timerSize = isSmallPhone 
        ? 50.0 
        : (isShortScreen ? 55.0 : (isMobile ? 60.0 : (isTablet ? 75.0 : 90.0)));
    final timerTotal = _trialsUseSharedClock
        ? trialClockSeconds(_timerTrialKind!)
        : 10;
    return Padding(
      padding: EdgeInsets.only(left: isSmallPhone ? 8 : (isMobile ? 12 : 24)),
      child: SizedBox(
        width: timerSize,
        height: timerSize,
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            GameVisuals.isTactile
                ? TactileTimer(secondsLeft: timerSeconds, totalSeconds: timerTotal, size: timerSize)
                : AnalogPaperTimer(secondsLeft: timerSeconds, totalSeconds: timerTotal, size: timerSize),
            // Floating text animation for timer changes
            if (_showFloatingText)
              Positioned(
                top: -timerSize * 0.3,
                child: ScaleTransition(
                  scale: _floatingTextScale,
                  child: FadeTransition(
                    opacity: _floatingTextOpacity,
                    child: Text(
                      _floatingTextValue,
                      style: TextStyle(
                        fontSize: timerSize * 0.4,
                        fontWeight: FontWeight.bold,
                        color: _floatingTextValue.startsWith('+') ? Colors.greenAccent : Colors.redAccent,
                        fontFamily: GameVisuals.fontFamily,
                        shadows: [
                          Shadow(
                            offset: const Offset(1, 1),
                            blurRadius: 2,
                            color: Colors.black.withOpacity(0.5),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  bool _canActivateModifier(String modifier) {
    if (!isPlayerTurn || gameOver || !_hasModifierCharge(modifier)) return false;
    switch (modifier) {
      case 'copycat':
        return field.isNotEmpty && !_copycatUsedThisTurn && playerHand.length < 3;
      case 'shield':
        return !_shieldUsedThisTurn;
      case 'downscale':
        return playerHand.any(canDownscaleCard);
      case 'upscale':
        return playerHand.any(canUpscaleCard);
      default:
        return true;
    }
  }

  Widget buildModifierCards({required bool isMobile, bool isSmallPhone = false}) {
  // Only show modifiers when in an active game (not on overlay, search, or room selection)
  if (gameOver ||
      showInitialOverlay ||
      showRoomSelection ||
      isSearchingForGame ||
      waitingForOpponent ||
      isTutorialActive) {
    return const SizedBox.shrink();
  }

  if (playerAvailableModifiers.isEmpty) {
    return const SizedBox.shrink();
  }

  return Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      for (int i = 0; i < playerAvailableModifiers.length; i++) ...[
        if (i > 0) SizedBox(width: isSmallPhone ? 6 : (isMobile ? 8 : 12)),
        GestureDetector(
            onVerticalDragStart: (_) {
              setState(() {
                _swipingModifierIndex = i;
                _swipeTiltAmount = 0.0;
              });
            },
            onVerticalDragUpdate: _swipingModifierIndex == i
                ? (details) {
                    setState(() {
                      _swipeTiltAmount =
                          (_swipeTiltAmount - details.delta.dy / 60).clamp(0.0, 1.0);
                    });
                  }
                : null,
            onVerticalDragEnd: (details) {
              final willTrigger = details.primaryVelocity != null &&
                  details.primaryVelocity! < -300 &&
                  isPlayerTurn &&
                  !gameOver &&
                  selectedIndices.isNotEmpty;
              if (_swipingModifierIndex == i && !willTrigger) {
                setState(() {
                  _swipingModifierIndex = null;
                  _swipeTiltAmount = 0.0;
                });
              }
              if (willTrigger) {
                _handleSwipeUpModifier(playerAvailableModifiers[i], index: i);
              }
            },
            child: Builder(
              builder: (context) {
                final swiping = _swipingModifierIndex == i && _swipeTiltAmount > 0;
                final tilt = swiping ? _swipeTiltAmount : 0.0;
                return Transform.translate(
                  offset: Offset(0, -3 * tilt),
                  child: Transform(
                    alignment: Alignment.bottomCenter,
                    transform: Matrix4.identity()..rotateX(-0.12 * tilt),
                    child: AnimatedModifierCard(
                      key: ValueKey("mod-slot-$_gameSessionId-$i"),
                      modifierType: playerAvailableModifiers[i],
                      tooltip: _getModifierTooltip(playerAvailableModifiers[i]),
                      used: _modifierShownUsed(i),
                      onTap: !_modifierShownUsed(i) &&
                              _canActivateModifier(playerAvailableModifiers[i])
                          ? () => _useModifier(playerAvailableModifiers[i], index: i)
                          : null,
                      isMobile: isMobile,
                      isSmallPhone: isSmallPhone,
                      isSelected: _modifierSlotSelected(i),
                      selectedBorderColor: _playModifierSelectedBorder,
                      cardBackAsset: playerCardbackAssets[playerId] ??
                          CardWidget.defaultCardBackAsset,
                      flipIndex: i,
                      playEntranceFlip: !_modifierSlotsRevealed.contains(i),
                      onEntranceFlipComplete: () {
                        _modifierSlotsRevealed.add(i);
                      },
                    ),
                  ),
                );
              },
            ),
        ),
      ],
    ],
  );
}

// Add these helper methods to get modifier symbols and tooltips
  String _getModifierSymbol(String modifier) {
    switch (modifier) {
      case 'mulligan':
        return 'M';
      case '2x':
        return '2×';
      case '+3':
        return '+3';
      case '-3':
        return '-3';
      case '+1':
        return '+1';
      case '-1':
        return '-1';
      case '+11':
        return '+11';
      case 'draw1':
        return 'D';
      case '-0.5':
        return '-½';
      case 'rewind':
        return 'R';
      case 'copycat':
        return 'C';
      case 'downscale':
        return '↓';
      case 'upscale':
        return '↑';
      case '±0.5':
        return '±0.5';
      case '±1':
        return '±1';
      case '±2':
        return '±2';
      case '±4':
        return '±4';
      case 'shield':
        return 'S';
      default:
        if (modifier.startsWith('+') || modifier.startsWith('-')) return modifier;
        return '?';
    }
  }

  String _getModifierTooltip(String modifier) {
    switch (modifier) {
      case 'mulligan':
        return 'Mulligan\n(Reshuffle Hand)';
      case '2x':
        return 'Double Result';
      case '+3':
        return 'Add 3 to Result';
      case '+5':
        return 'Add 5 to Result';
      case '+1.5':
        return 'Add 1.5 to Result';
      case '-3':
        return 'Subtract 3 from Result';
      case '+1':
        return 'Add 1 to Result';
      case '-1':
        return 'Subtract 1 from Result';
      case '+11':
        return 'Add 11 to Result';
      case 'draw1':
        return 'Draw Extra Card';
      case '-0.5':
        return 'Subtract 0.5 from Result';
      case 'rewind':
        return 'Undo Last Field Card';
      case 'copycat':
        return 'Copy Field Card to Hand';
      case 'downscale':
        return 'Halve High Cards in Hand';
      case 'upscale':
        return 'Double Low Cards in Hand';
      case '±0.5':
        return 'Result ±0.5 (Double/Half)';
      case '±1':
        return 'Result ±1 (Double/Half)';
      case '±2':
        return 'Result ±2 (Double/Half)';
      case '±4':
        return 'Result ±4 (Double/Half)';
      case 'shield':
        return 'Block opponent point\nnext turn';
      default:
        if (modifier.startsWith('+')) {
          return 'Add  to Result';
        }
        if (modifier.startsWith('-')) {
          return 'Subtract  from Result';
        }
        return 'Unknown Modifier';
    }
  }

  String _getModifierAssetPath(String modifier) {
    switch (modifier) {
      case 'rewind':
        return 'assets/images/rewindmod.png';
      case 'mulligan':
        return 'assets/images/mulliganmod.png';
      case 'draw1':
        return 'assets/images/draw1mod.png';
      case '-1':
        return 'assets/images/-1mod.png';
      case '-3':
        return 'assets/images/-3mod.png';
      case '-0.5':
        return 'assets/images/-halfmod.png';
      case '+1':
        return 'assets/images/+1mod.png';
      case '+1.5':
        return 'assets/images/+1halfmod.png';
      case '+3':
        return 'assets/images/+3mod.png';
      case '+5':
        return 'assets/images/+5mod.png';
      case '+11':
        return 'assets/images/+11mod.png';
      case '2x':
        return 'assets/images/2xmod.png';
      case 'upscale':
        return 'assets/images/upsizemod_icon.png';
      case 'downscale':
        return 'assets/images/downsizemod_icon.png';
      case '±0.5':
        return 'assets/images/-halfmod.png';
      case '±1':
        return 'assets/images/+1mod.png';
      case '±2':
        return 'assets/images/+3mod.png';
      default:
        if (modifier.startsWith('+')) return 'assets/images/+11mod.png';
        if (modifier.startsWith('-')) return 'assets/images/-3mod.png';
        return 'assets/images/rewindmod.png';
    }
  }

  /// Modifier PNG with filters only when needed (never transparent×multiply "no-op").
  Widget _modifierFaceImage(
    String modifierType, {
    required bool used,
    required bool isDisabled,
  }) {
    if (GameVisuals.isTactile || tactileUsesSizeModIcon(modifierType)) {
      return TactileModifierFace(type: modifierType, used: used);
    }
    Widget face = Image.asset(
      _getModifierAssetPath(modifierType),
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
    );
    if (used) {
      face = ColorFiltered(
        colorFilter: const ColorFilter.matrix([
          0.2126, 0.7152, 0.0722, 0, 0,
          0.2126, 0.7152, 0.0722, 0, 0,
          0.2126, 0.7152, 0.0722, 0, 0,
          0, 0, 0, 1, 0,
        ]),
        child: face,
      );
    } else if (isDisabled) {
      face = ColorFiltered(
        colorFilter: ColorFilter.mode(
          Colors.grey.withOpacity(0.5),
          BlendMode.srcATop,
        ),
        child: face,
      );
    }
    return face;
  }

  Widget buildOpponentModifierDisplay({required bool isMobile}) {
  // Only show when in an active game (not on overlay, search, or room selection)
  if (gameOver ||
      showInitialOverlay ||
      showRoomSelection ||
      isSearchingForGame ||
      waitingForOpponent ||
      isTutorialActive) {
    return const SizedBox.shrink();
  }

  // Ensure we have opponent available modifiers before displaying
  if (opponentAvailableModifiers.isEmpty) {
    return const SizedBox.shrink();
  }

  return Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: List.generate(
      opponentAvailableModifiers.length,
      (index) {
        if (index >= opponentAvailableModifiers.length) {
          return SizedBox.shrink();
        }

        String modifierKey = opponentAvailableModifiers[index];
        String displaySymbol = _getModifierDisplaySymbol(modifierKey);
        bool isUsed = opponentModifiers[modifierKey] ?? false;

        return Row(
          children: [
            if (index > 0) SizedBox(width: 8),
            _buildOpponentModifierIndicator(displaySymbol, isUsed, modifierType: modifierKey),
          ],
        );
      },
    ),
  );
}

  Widget _buildModifierCard(String symbol, String tooltip, bool used,
    {VoidCallback? onTap,
    required bool isMobile,
    bool isSelected = false,
    String? modifierType}) {
  bool isDisabled = onTap == null;
  
  // ... existing code ...
  
  return Tooltip(
    message: used ? '$tooltip (Used)' : tooltip,
    child: GestureDetector(
      onTap: onTap,
      onVerticalDragEnd: (details) {
        // Check if swipe was upward and fast enough
        if (details.primaryVelocity != null &&
            details.primaryVelocity! < -300 &&
            modifierType != null &&
            !used &&
            isPlayerTurn &&
            !gameOver &&
            selectedIndices.isNotEmpty) { // Must have cards selected
          _handleSwipeUpModifier(modifierType);
        }
      },
      child: Opacity(
          opacity: used ? 0.3 : (isDisabled ? 0.6 : 0.95),
          child: Container(
            width: isMobile ? 50 : 60,
            height: isMobile ? 70 : 84,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: GameVisuals.modifierBorder,
                width: isSelected ? 3 : 2, // Thicker border when selected
              ),
              boxShadow: GameVisuals.cardShadow,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(
                  6), // Slightly smaller to account for border
              child: modifierType != null
                  ? _modifierFaceImage(
                      modifierType,
                      used: used,
                      isDisabled: isDisabled,
                    )
                  : Container(
                      color: Colors.grey[800],
                      child: Center(
                        child: Text(
                          '?',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: isMobile ? 18 : 22,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOpponentModifierIndicator(String text, bool isUsed, {String? modifierType}) {
    if (GameVisuals.isTactile) {
      // Same operation-to-colour map as the player's modifier cards.
      return TactileModChip(type: modifierType ?? text, used: isUsed);
    }
    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        color: isUsed
            ? Colors.grey.withOpacity(0.5)
            : Colors.blue.withOpacity(0.3),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(
          color: isUsed ? Colors.grey : Colors.blue,
          width: 1,
        ),
      ),
      child: Center(
        child: Text(
          text,
          style: TextStyle(
            fontFamily: GameVisuals.fontFamily,
            color: isUsed ? Colors.grey : Colors.white,
            fontSize: 10,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  Widget buildCardSelectionRow({
    required bool isMobile,
    required bool isTablet,
    bool isSmallPhone = false,
    double screenScale = 1.0,
  }) {
    if (selectedIndices.isEmpty) return const SizedBox.shrink();

    for (int index in selectedIndices) {
      if (index < 0 || index >= playerHand.length) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          setState(() => clearSelections());
        });
        return const SizedBox.shrink();
      }
    }

    int expectedOpsLength = (selectedIndices.length - 1).clamp(0, 2);
    if (selectedOps.length != expectedOpsLength) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        setState(() {
          selectedOps.clear();
          for (int i = 0; i < expectedOpsLength; i++) {
            selectedOps.add('+');
          }
        });
      });
      return const SizedBox.shrink();
    }

    // Responsive card sizing for selection row
    final selectionCardWidth = isSmallPhone 
        ? 55.0 
        : (isMobile ? (76.0 * screenScale).clamp(55.0, 80.0) : (isTablet ? 50.0 : 60.0));
    final selectionCardHeight = selectionCardWidth * 1.32;

    // Adjust spacing based on number of cards and screen size
    double cardSpacing = isSmallPhone 
        ? 0.5 
        : (selectedIndices.length >= 3 ? 1.0 : (isMobile ? 2.0 : 4.0));
    double opSpacing = isSmallPhone
        ? 0.25
        : (selectedIndices.length >= 3 ? 0.5 : (isMobile ? 1.0 : 2.0));

    List<Widget> widgets = [];

    for (int i = 0; i < selectedIndices.length; i++) {
      final handIndex = selectedIndices[i];
      final cardValue = playerHand[handIndex];
      widgets.add(
        Container(
          decoration: BoxDecoration(
            border: Border.all(
              color: _playSelectionRowBorder,
              width: isSmallPhone ? 3 : 4,
            ),
            borderRadius: BorderRadius.circular(8),
            boxShadow: GameVisuals.cardShadow,
          ),
          margin: EdgeInsets.symmetric(horizontal: cardSpacing),
          child: SizedBox(
            width: selectionCardWidth,
            height: selectionCardHeight,
            child: TactileBinaryShake(
              face: _handCardFace(cardValue, handIndex),
              enabled: isPlayerTurn &&
                  (isBinaryCard(cardValue) ||
                      _climbAppliesTo(cardValue) ||
                      _chaoticAppliesTo(cardValue, handIndex: handIndex)),
              child: CardWidget(
                value: _handCardFace(cardValue, handIndex),
                isJoker: _handCardFace(cardValue, handIndex) == 'jkr',
                wearEquip: true,
                forceChaotic:
                    _chaoticAppliesTo(cardValue, handIndex: handIndex),
                arcadeGimmicks: _playerArcadeTagsAt(handIndex),
              ),
            ),
          ),
        ),
      );

      if (i < selectedIndices.length - 1 && i < selectedOps.length) {
        final int opIndex = i; // Capture index for closure
        widgets.add(
          _OperatorButton(
            key: ValueKey('op_$opIndex'),
            operator: selectedOps[opIndex],
            onTap: () => toggleOperation(opIndex),
            onVerticalDragStart: (_) {
              setState(() {
                _swipingOperatorIndex = opIndex;
                _swipeTiltAmount = 0.0;
                _swipeDirection = 1;
                _swipeOperatorStartValue = selectedOps[opIndex];
              });
            },
            onVerticalDragUpdate: _swipingOperatorIndex == opIndex
                ? (details) {
                    setState(() {
                      _swipeDirection = details.delta.dy < 0 ? 1 : -1;
                      _swipeTiltAmount = (_swipeTiltAmount + details.delta.dy.abs() / 60).clamp(0.0, 1.0);
                    });
                  }
                : null,
            onVerticalDragEnd: (details) async {
              final willTrigger = details.primaryVelocity != null && details.primaryVelocity!.abs() > 300;
              if (_swipingOperatorIndex == opIndex && !willTrigger) {
                setState(() {
                  _swipingOperatorIndex = null;
                  _swipeTiltAmount = 0.0;
                  _swipeOperatorStartValue = null;
                });
              }
              // Check if it's player's turn and game is active
              if (!isPlayerTurn || gameOver || selectedIndices.isEmpty) return;
              
              // Add Firebase turn validation for multiplayer
              if (gameMode == 'human' && roomCode != null) {
                try {
                  final snapshot = await FirebaseDatabase.instance
                      .ref('rooms/$roomCode/turn')
                      .get();
                  final currentTurn = snapshot.value as String?;
                  
                  if (currentTurn != playerId) {
                    setState(() {
                      message = "Not your turn!";
                    });
                    return;
                  }
                } catch (e) {
                  return;
                }
              }

              // Determine swipe direction
              if (details.primaryVelocity != null && details.primaryVelocity!.abs() > 300) {
                HapticFeedback.lightImpact();
                
                if (details.primaryVelocity! < 0) {
                  // Swipe UP - keep current operator and submit
                  await playSelectedCards();
                } else {
                  // Swipe DOWN - toggle operator first, then submit
                  setState(() {
                    selectedOps[opIndex] = selectedOps[opIndex] == '+' ? '-' : '+';
                  });
                  
                  // Small delay for visual feedback
                  await Future.delayed(const Duration(milliseconds: 100));
                  
                  // Auto-submit with the new operator
                  await playSelectedCards();
                }
              }
            },
            isSwiping: _swipingOperatorIndex == opIndex,
            swipeTiltAmount: _swipingOperatorIndex == opIndex ? _swipeTiltAmount : 0.0,
            swipeDirection: _swipingOperatorIndex == opIndex ? _swipeDirection : 1,
            swipeOperatorStartValue: _swipingOperatorIndex == opIndex ? _swipeOperatorStartValue : null,
            isMobile: isMobile,
            isTablet: isTablet,
            isSmallPhone: isSmallPhone,
            spacing: opSpacing,
          ),
        );
      }
    }

    if (isPlayerTurn && !gameOver) {
      final bool canPlay = isSelectionValidForPlay();
      widgets.add(
        Padding(
          padding: EdgeInsets.only(left: isSmallPhone ? 4.0 : (isMobile ? 8.0 : 16.0)),
          child: _PlayButton(
            canPlay: canPlay,
            onPressed: canPlay ? () => playSelectedCards() : null,
            isMobile: isMobile,
            isTablet: isTablet,
            isSmallPhone: isSmallPhone,
          ),
        ),
      );
    }

    // Wrap in FittedBox for overflow protection on small screens
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: widgets),
    );
  }


  // ---- Tactile Versus / room modals ---------------------------------
  /// Tactile Settings controls: same options and handlers as Classic's Material
  /// widgets, drawn as ink-bordered cream pieces. Save is pinned by the shell.
  Widget _flexIfTactile(Widget w) => GameVisuals.isTactile ? Flexible(child: w) : w;

  Widget _settingsStatLine(String label, Widget value) {
    final ink = GameVisuals.isTactile;
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: ink ? TactilePalette.ink : Colors.white,
              fontFamily: GameVisuals.fontFamily,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        value,
      ],
    );
  }

  Widget _settingsStatBox(List<Widget> lines) {
    final ink = GameVisuals.isTactile;
    final children = <Widget>[];
    for (var i = 0; i < lines.length; i++) {
      if (i > 0) {
        children.add(Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Divider(
            height: 1,
            thickness: 1.5,
            color: ink
                ? TactilePalette.ink.withValues(alpha: 0.18)
                : Colors.white24,
          ),
        ));
      }
      children.add(lines[i]);
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: ink ? TactilePalette.cream : Colors.white10,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: ink ? TactilePalette.ink : Colors.white24,
            width: ink ? 2.5 : 1,
          ),
          boxShadow: ink
              ? const [
                  BoxShadow(
                    color: TactilePalette.ink,
                    offset: Offset(0, 3),
                    blurRadius: 0,
                  ),
                ]
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }

  Widget _settingsStatValue(String value) {
    return Text(
      value,
      style: TextStyle(
        color: GameVisuals.isTactile ? TactilePalette.sky : Colors.blueAccent,
        fontFamily: GameVisuals.fontFamily,
        fontSize: 18,
        fontWeight: FontWeight.bold,
      ),
    );
  }

  List<Widget> _buildSettingsStatsPane() {
    return [
      _settingsStatBox([
        _settingsStatLine('Sharp Wins', _settingsStatValue('$totalWins')),
        _settingsStatLine('Sharp Streak', _settingsStatValue('$highScore')),
      ]),
      _settingsStatBox([
        _settingsStatLine('Trial Wins', _settingsStatValue('$trialWins')),
        _settingsStatLine('Trial Streak', _settingsStatValue('$trialBestStreak')),
      ]),
      _settingsStatBox([
        _settingsStatLine(
            'Versus Wins', _settingsStatValue('$multiplayerWins')),
        _settingsStatLine(
            'Versus Losses', _settingsStatValue('$multiplayerLosses')),
      ]),
      _settingsStatBox([
        _settingsStatLine(
          'Arcade High Score',
          _OscillatingHighScoreText(
            value: arcadeHighScore,
            color: GameVisuals.isTactile ? TactilePalette.sky : Colors.blueAccent,
          ),
        ),
      ]),
    ];
  }

  Widget _trialGalleryCard(TrialSpec spec) {
    final id = trialCompletionId(spec);
    final done = id != null && completedTrials.contains(id);
    final fill = GameVisuals.isTactile
        ? (done ? TactilePalette.trialCompleteFill : TactilePalette.softGrey)
        : (done ? const Color(0xFF2E5E4E) : Colors.white12);
    final textColor = GameVisuals.isTactile
        ? TactilePalette.ink
        : (done ? Colors.white : Colors.white70);
    final labelStyle = TextStyle(
      color: textColor,
      fontFamily: GameVisuals.fontFamily,
      fontSize: 10,
      height: 1.1,
      fontWeight: FontWeight.w700,
    );
    final label = Text.rich(
      _trialLabelSpanFor(spec),
      textAlign: TextAlign.center,
      maxLines: 3,
      overflow: TextOverflow.ellipsis,
      style: labelStyle,
    );
    if (!done) {
      if (!GameVisuals.isTactile) {
        return Container(
          key: ValueKey('trial-gallery-${id ?? spec.label}'),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white24),
          ),
          child: Center(child: label),
        );
      }
      const depth = 3.0;
      return CustomPaint(
        key: ValueKey('trial-gallery-${id ?? spec.label}'),
        painter: _TrialGalleryTilePainter(fill: fill, depth: depth),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 5, 4, 5 + depth),
          child: Center(child: label),
        ),
      );
    }
    final n = trialWinCounts[id] ?? 1;
    return _TrialGalleryRevealTile(
      key: ValueKey('trial-gallery-${id ?? spec.label}'),
      fill: fill,
      tactile: GameVisuals.isTactile,
      label: label,
      winsLabel: n == 1 ? '1 win' : '$n wins',
      labelStyle: labelStyle,
    );
  }

  Widget _buildTrialGalleryPane({required bool isMobile}) {
    final specs = TrialSpec.allDistinct;
    return GridView.builder(
      key: const ValueKey('tactile-trial-gallery-grid'),
      itemCount: specs.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: isMobile ? 0.92 : 1.05,
      ),
      itemBuilder: (context, i) => _trialGalleryCard(specs[i]),
    );
  }

  List<Widget> _buildTactileSettingsControls() {
    Widget labelled(String label, Widget field) => Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: TactilePalette.ink,
                    fontFamily: GameVisuals.fontFamily,
                    fontSize: 14,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              field,
            ],
          ),
        );
    bool cardbackLocked(String name) => !cardbackUnlocked(name);
    Widget actionButton({
      required Key key,
      required String label,
      required Color color,
      required VoidCallback onPressed,
    }) =>
        Expanded(
          child: TactileSlabButton(
            key: key,
            label: label,
            color: color,
            height: 42,
            fontSize: 14,
            depth: 5,
            radius: 14,
            outline: 3,
            cssShine: true,
            horizontalPadding: 8,
            onPressed: onPressed,
          ),
        );
    return [
      const SizedBox(height: 6),
      TactileCheckRow(
        label: 'Volume',
        value: volumeEnabled,
        onChanged: (v) {
          setState(() {
            volumeEnabled = v;
            _applyVolumeSetting();
            _saveVolumeSetting();
          });
        },
      ),
      labelled(
        'Difficulty:',
        TactileMenuField<int>(
          key: const ValueKey('tactile-settings-difficulty'),
          value: defaultAiDifficulty,
          compact: true,
          items: const [
            TactileMenuItem(1, 'Dull'),
            TactileMenuItem(2, 'Keen'),
            TactileMenuItem(3, 'Sharp'),
          ],
          onSelected: (v) async {
            setState(() {
              defaultAiDifficulty = v;
              aiDifficulty = v; // Immediately reflect in selector
            });
            await _saveDefaultDifficulty();
          },
        ),
      ),
      labelled(
        'Cardback:',
        TactileMenuField<String>(
          key: const ValueKey('tactile-settings-cardback'),
          value: cardbackChoice,
          compact: true,
          items: [
            for (final option in kCardbackOptions)
              TactileMenuItem(option.name, option.name, locked: cardbackLocked(option.name)),
          ],
          onSelected: (v) => _selectCardback(v),
        ),
      ),
      const SizedBox(height: 14),
      Row(
        children: [
          actionButton(
            key: const ValueKey('tactile-settings-stats'),
            label: 'Stats',
            color: TactilePalette.sky,
            onPressed: () => setState(() => _settingsPane = _SettingsPane.stats),
          ),
          const SizedBox(width: 10),
          actionButton(
            key: const ValueKey('tactile-settings-gallery'),
            label: 'Trial Gallery',
            color: TactilePalette.playLavender,
            onPressed: () => setState(() => _settingsPane = _SettingsPane.gallery),
          ),
        ],
      ),
      const SizedBox(height: 10),
      Row(
        children: [
          actionButton(
            key: const ValueKey('tactile-settings-guide'),
            label: 'Player Guide',
            color: TactilePalette.unlocksBlue,
            onPressed: () async {
              _closeSettings();
              try {
                await launchUrl(
                  Uri.parse('https://anthonyraad.github.io/8XGuide/'),
                  mode: LaunchMode.externalApplication,
                  webOnlyWindowName: '_blank',
                );
              } catch (e) {
                debugPrint('Player Guide link failed: $e');
              }
            },
          ),
          const SizedBox(width: 10),
          actionButton(
            key: const ValueKey('tactile-settings-set-name'),
            label: 'Set Name',
            color: TactilePalette.trialsViolet,
            onPressed: _openSetNameFromSettings,
          ),
        ],
      ),
      const SizedBox(height: 10),
      LayoutBuilder(
        builder: (context, constraints) => TactileSlabButton(
          key: const ValueKey('tactile-settings-leaderboard'),
          label: 'Leaderboard',
          color: TactilePalette.softGrey,
          height: 42,
          fontSize: 14,
          depth: 5,
          radius: 14,
          outline: 3,
          cssShine: true,
          width: constraints.maxWidth.isFinite ? constraints.maxWidth : null,
          onPressed: _openLeaderboardFromSettings,
        ),
      ),
    ];
  }

  void _openLeaderboardFromSettings() {
    setState(() {
      // The scrim behind Settings also receives this tap and clears
      // showSettings. Swap in the same turn so that dismiss cannot
      // cancel the open while a fetch is still in flight.
      _leaderboardEntries = null;
      showSettings = false;
      _settingsPane = _SettingsPane.main;
      showLeaderboard = true;
    });
  }

  Future<void> _openSetNameFromSettings() async {
    _closeSettings();
    final newNick = await _showNicknameEntryDialog(
      initialNickname: arcadePlayerNickname ?? '',
      isEditing: true,
    );
    if (!mounted || newNick == null) return;
    final oldNick = arcadePlayerNickname ?? '';
    if (newNick.isNotEmpty) {
      await _saveArcadePlayerNickname(newNick);
      if (oldNick.isNotEmpty && newNick != oldNick) {
        await _updateNicknameInLeaderboard(oldNick, newNick);
      }
    }
  }

  Widget _settingsShell({
    required bool isMobile,
    required Widget child,
    Widget? footer,
    bool wide = false,
  }) {
    // Unlocks-style nearly full-bleed width when [wide] (Trial Gallery).
    final maxW = MediaQuery.of(context).size.width - (wide ? (isMobile ? 32.0 : 56.0) : 40.0);
    final width = (wide
            ? maxW
            : (isMobile ? 320.0 : 420.0))
        .clamp(0.0, maxW)
        .toDouble();
    final maxH = MediaQuery.of(context).size.height * (wide ? 0.9 : 0.85);
    if (GameVisuals.isTactile) {
      // The Save slab is pinned under the scrolling controls, so a small phone
      // can never push it against (or past) the bottom edge of the panel.
      // Trial Gallery expands and scrolls its own grid (title stays put).
      return TactilePanel(
        width: width,
        maxHeight: maxH,
        padding: EdgeInsets.fromLTRB(wide ? 14 : 16, 18, wide ? 14 : 16, 18),
        child: footer == null
            ? (wide
                ? SizedBox(height: maxH - 36, child: child)
                : SingleChildScrollView(child: child))
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (wide)
                    Expanded(child: child)
                  else
                    Flexible(child: SingleChildScrollView(child: child)),
                  const SizedBox(height: 14),
                  footer,
                ],
              ),
      );
    }
    return Container(
      width: width,
      constraints: BoxConstraints(maxHeight: maxH),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey[900],
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white12),
      ),
      child: wide
          ? SizedBox(
              height: maxH - 32,
              child: child,
            )
          : child,
    );
  }

  Widget _tactileModalButton({
    required String label,
    required VoidCallback onPressed,
    required Color color,
    Widget? leading,
  }) {
    return SizedBox(
      width: double.infinity,
      child: TactileSlabButton(
        label: label,
        onPressed: onPressed,
        color: color,
        textColor: TactilePalette.ink,
        height: 52,
        fontSize: 18,
        depth: 6,
        radius: 16,
        outline: 3,
        cssShine: true,
        leading: leading,
      ),
    );
  }

  Widget _tactileModalFrame({required bool isMobile, required Widget child, bool scaleIn = true, double width = 300, Color? scrim, Key? panelKey, Color? color}) {
    final modalMaxWidth = MediaQuery.of(context).size.width - 40;
    final panel = Padding(
      padding: const EdgeInsets.all(20),
      child: TactilePanel(
        key: panelKey,
        width: (isMobile ? width : width + 100).clamp(0.0, modalMaxWidth).toDouble(),
        color: color ?? TactilePalette.cream,
        child: child,
      ),
    );
    return Positioned.fill(
      child: Container(
        color: scrim ?? GameVisuals.homeScrim,
        child: Center(child: scaleIn ? _ScaleInOverlay(child: panel) : panel),
      ),
    );
  }

  Widget _tactileModalTitle(String title, {Widget? leading}) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (leading != null) ...[leading, const SizedBox(height: 12)],
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontFamily: GameVisuals.fontFamily,
            fontSize: 24,
            height: 1.15,
            color: TactilePalette.ink,
          ),
        ),
      ],
    );
  }

  Widget _tactileLinkButton(String label, VoidCallback onPressed) {
    return TextButton(
      onPressed: menuTap(onPressed),
      child: Text(
        label,
        style: const TextStyle(
          fontFamily: GameVisuals.fontFamily,
          fontSize: 16,
          color: TactilePalette.ink,
        ),
      ),
    );
  }

  Widget _tactileSearchingContent() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(
          width: 48,
          height: 48,
          child: CircularProgressIndicator(color: TactilePalette.sky, strokeWidth: 4),
        ),
        const SizedBox(height: 20),
        const Text(
          'Quick Play',
          style: TextStyle(
            color: TactilePalette.ink,
            fontFamily: GameVisuals.fontFamily,
            fontSize: 24,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          waitingForOpponent ? 'Waiting for opponent...' : 'Searching for game...',
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: TactilePalette.ink,
            fontFamily: GameVisuals.fontFamily,
            fontSize: 14,
          ),
        ),
        const SizedBox(height: 24),
        _tactileLinkButton('Cancel', _cancelQuickMatch),
      ],
    );
  }

  Widget _tactileRoomSelectionOverlay({required bool isMobile}) {
    return _tactileModalFrame(
      isMobile: isMobile,
      // The home screen is already dimmed while quick play is searching.
      scrim: (showInitialOverlay && isSearchingForGame) ? Colors.transparent : null,
      child: isSearchingForGame
          ? _tactileSearchingContent()
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _tactileModalTitle(
                  'Versus Mode',
                  leading: const TactileStrokeIcon(TactileGlyphIcon.users, color: TactilePalette.ink, size: 36),
                ),
                const SizedBox(height: 20),
                if (connectionStatus.isNotEmpty && !isSearchingForGame) ...[
                  Text(
                    connectionStatus,
                    style: TextStyle(
                      color: connectionStatus.contains('Error')
                          ? TactilePalette.coralInk
                          : TactilePalette.ink,
                      fontFamily: GameVisuals.fontFamily,
                      fontSize: 14,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                ],
                _tactileModalButton(
                  label: 'Quick Play',
                  onPressed: _searchForGame,
                  color: TactilePalette.playSeafoam,
                ),
                const SizedBox(height: 18),
                const Row(
                  children: [
                    Expanded(child: Divider(color: TactilePalette.ink, thickness: 1.5)),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: 10),
                      child: Text(
                        'or use a room code',
                        style: TextStyle(
                          color: TactilePalette.ink,
                          fontFamily: GameVisuals.fontFamily,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    Expanded(child: Divider(color: TactilePalette.ink, thickness: 1.5)),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _tactileModalButton(
                        label: 'Create',
                        onPressed: _createRoom,
                        color: TactilePalette.playLavender,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _tactileModalButton(
                        label: 'Join',
                        onPressed: () {
                          setState(() {
                            showJoinRoom = true;
                            showRoomSelection = false;
                          });
                        },
                        color: TactilePalette.sky,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TactileCheckRow(
                  key: const ValueKey('tactile-versus-lucky'),
                  label: '3X Mode',
                  value: luckyMode,
                  activeColor: TactilePalette.indigo,
                  checkColor: TactilePalette.cream,
                  speed: 1.5,
                  onChanged: (v) {
                    setState(() => luckyMode = v);
                    _saveLuckyMode();
                  },
                ),
                const SizedBox(height: 4),
                _tactileLinkButton('Cancel', _cancelRoomSelection),
              ],
            ),
    );
  }

  Widget _tactileCreateRoomOverlay({required bool isMobile}) {
    return _tactileModalFrame(
      isMobile: isMobile,
      scaleIn: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _tactileModalTitle('Create Room'),
          const SizedBox(height: 20),
          if (waitingForOpponent) ...[
            Text(
              'Room Code: $roomCode',
              style: const TextStyle(
                color: TactilePalette.ink,
                fontSize: 22,
                letterSpacing: 2,
                fontFamily: GameVisuals.fontFamily,
              ),
            ),
            const SizedBox(height: 16),
            const SizedBox(
              width: 36,
              height: 36,
              child: CircularProgressIndicator(color: TactilePalette.sky, strokeWidth: 3.5),
            ),
            const SizedBox(height: 16),
            const Text(
              'Waiting for opponent...',
              style: TextStyle(color: TactilePalette.ink, fontFamily: GameVisuals.fontFamily, fontSize: 14),
            ),
            const SizedBox(height: 20),
            _tactileLinkButton('Cancel', _leaveRoom),
          ] else ...[
            _tactileModalButton(
              label: 'Create',
              onPressed: _createRoom,
              color: TactilePalette.playLavender,
            ),
            const SizedBox(height: 8),
            _tactileLinkButton('Back', () {
              setState(() {
                showCreateRoom = false;
                showRoomSelection = true;
              });
            }),
          ],
        ],
      ),
    );
  }

  Widget _tactileJoinRoomOverlay({required bool isMobile}) {
    final field = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: TactilePalette.ink, width: 3),
    );
    return _tactileModalFrame(
      isMobile: isMobile,
      scaleIn: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _tactileModalTitle('Join Room'),
          const SizedBox(height: 20),
          TextField(
            controller: roomCodeController,
            decoration: InputDecoration(
              hintText: 'Enter room code',
              hintStyle: TextStyle(
                fontFamily: GameVisuals.fontFamily,
                color: TactilePalette.ink.withValues(alpha: 0.45),
              ),
              filled: true,
              fillColor: TactilePalette.cream,
              border: field,
              enabledBorder: field,
              focusedBorder: field,
            ),
            style: const TextStyle(
              fontFamily: GameVisuals.fontFamily,
              color: TactilePalette.ink,
              fontSize: 20,
              letterSpacing: 2,
            ),
            textCapitalization: TextCapitalization.characters,
            maxLength: 3,
          ),
          const SizedBox(height: 16),
          _tactileModalButton(
            label: 'Join',
            onPressed: () {
              if (roomCodeController.text.trim().isNotEmpty) {
                _joinRoom(roomCodeController.text.trim());
              }
            },
            color: TactilePalette.sky,
          ),
          const SizedBox(height: 8),
          _tactileLinkButton('Back', () {
            setState(() {
              showJoinRoom = false;
              showRoomSelection = true;
              roomCodeController.clear();
            });
          }),
        ],
      ),
    );
  }

  Widget _buildSearchingContent() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const _SearchingAnimation(),
        const SizedBox(height: 20),
        const Text(
          'Quick Play',
          style: TextStyle(
            color: Color.fromARGB(255, 0, 188, 212),
            fontFamily: GameVisuals.fontFamily,
            fontSize: 24,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          waitingForOpponent 
              ? 'Waiting for opponent...'
              : 'Searching for game...',
          style: const TextStyle(
            color: Colors.white70,
            fontFamily: GameVisuals.fontFamily,
            fontSize: 14,
          ),
        ),
        const SizedBox(height: 24),
        TextButton.icon(
          onPressed: menuTap(_cancelQuickMatch),
          icon: const Icon(Icons.close, size: 18),
          label: const Text('Cancel', style: TextStyle(fontFamily: GameVisuals.fontFamily)),
          style: TextButton.styleFrom(
            foregroundColor: Colors.white54,
          ),
        ),
      ],
    );
  }

  Widget buildVersusButton({required bool isMobile}) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isMobile ? 5 : 12,
        vertical: isMobile ? 3 : 8,
      ),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            const Color.fromARGB(255, 38, 97, 246).withOpacity(0.8),
            const Color.fromARGB(255, 87, 111, 251).withOpacity(0.8),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.15),
            blurRadius: 4,
            offset: const Offset(1, 2),
          ),
        ],
        border: Border.all(
          color: const Color.fromARGB(153, 78, 78, 255).withOpacity(0.7),
          width: 1,
        ),
      ),
      child: InkWell(
        onTap: menuTap(_showGameModeSelection),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: isMobile ? 6 : 12,
            vertical: isMobile ? 3 : 6,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                gameMode == 'ai' ? Icons.people : Icons.people,
                color: const Color.fromARGB(247, 226, 235, 255),
                size: isMobile ? 14 : 15,
              ),
              SizedBox(width: isMobile ? 6 : 8),
              Text(
                'Vs',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: isMobile ? 11 : 13,
                  letterSpacing: 0.8,
                  fontFamily: GameVisuals.fontFamily,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget buildRoomSelectionOverlay({required bool isMobile}) {
    if (GameVisuals.isTactile) return _tactileRoomSelectionOverlay(isMobile: isMobile);
    final modalMaxWidth = MediaQuery.of(context).size.width - 40;
    return Positioned.fill(
      child: Container(
        // Dimmed background like settings menu - content behind remains visible
        color: Colors.transparent,
        child: Center(
          child: _ScaleInOverlay(
            child: Container(
            constraints: BoxConstraints(maxWidth: (isMobile ? 300.0 : 400.0).clamp(0, modalMaxWidth)),
            padding: const EdgeInsets.all(24),
            margin: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: const Color.fromARGB(255, 24, 24, 24),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: const Color.fromARGB(255, 92, 90, 255).withOpacity(0.5),
                width: 1.5,
              ),
            ),
            child: isSearchingForGame
                ? _buildSearchingContent()
                : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.groups,
                  size: 60,
                  color: Color.fromARGB(255, 92, 96, 255),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Versus Mode',
                  style: TextStyle(
                    color: Color.fromARGB(255, 92, 96, 255),
                    fontFamily: GameVisuals.fontFamily,
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 24),
                if (connectionStatus.isNotEmpty && !isSearchingForGame) ...[
                  Text(
                    connectionStatus,
                    style: TextStyle(
                      color: connectionStatus.contains('Error')
                          ? Colors.red
                          : Colors.white70,
                      fontSize: 14,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                ],
                // Quick Play - Primary action
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color.fromARGB(255, 0, 188, 212),
                    foregroundColor: Colors.white,
                    minimumSize: const Size(double.infinity, 52),
                    elevation: 4,
                  ),
                  onPressed: menuTap(_searchForGame),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.flash_on, size: 20),
                      SizedBox(width: 8),
                      Text(
                        'Quick Play',
                        style: TextStyle(
                          fontFamily: GameVisuals.fontFamily,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                // Divider with "or"
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        height: 1,
                        color: Colors.white24,
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 12),
                      child: Text(
                        'or use a room code',
                        style: TextStyle(
                          color: Colors.white38,
                          fontFamily: GameVisuals.fontFamily,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Container(
                        height: 1,
                        color: Colors.white24,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                // Room code options in a row
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white70,
                          side: const BorderSide(color: Colors.white24),
                          minimumSize: const Size(0, 44),
                        ),
                        onPressed: menuTap(_createRoom),
                        child: const Text('Create', style: TextStyle(fontFamily: GameVisuals.fontFamily)),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white70,
                          side: const BorderSide(color: Colors.white24),
                          minimumSize: const Size(0, 44),
                        ),
                        onPressed: () {
                          MenuSound.play();
                          setState(() {
                            showJoinRoom = true;
                            showRoomSelection = false;
                          });
                        },
                        child: const Text('Join', style: TextStyle(fontFamily: GameVisuals.fontFamily)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                TextButton(
                  onPressed: menuTap(_cancelRoomSelection),
                  child: const Text(
                    'Cancel',
                    style: TextStyle(color: Colors.white54, fontFamily: GameVisuals.fontFamily),
                  ),
                ),
              ],
            ),
          ),
        ),
        ),
      ),
    );
  }

  Widget buildCreateRoomOverlay({required bool isMobile}) {
    if (GameVisuals.isTactile) return _tactileCreateRoomOverlay(isMobile: isMobile);
    final modalMaxWidth = MediaQuery.of(context).size.width - 40;
    return Positioned.fill(
      child: Container(
        color: Colors.black.withOpacity(0.8),
        child: Center(
          child: Container(
            constraints: BoxConstraints(maxWidth: (isMobile ? 300.0 : 400.0).clamp(0, modalMaxWidth)),
            padding: const EdgeInsets.all(24),
            margin: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.9),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: const Color.fromARGB(255, 255, 64, 129).withOpacity(0.5),
                width: 1.5,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.add_circle,
                  size: 60,
                  color: Color.fromARGB(255, 255, 64, 129),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Create Room',
                  style: TextStyle(
                    color: Color.fromARGB(255, 255, 64, 129),
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    fontFamily: GameVisuals.fontFamily,
                  ),
                ),
                const SizedBox(height: 24),
                if (waitingForOpponent) ...[
                  Text(
                    'Room Code: $roomCode',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 2,
                      fontFamily: GameVisuals.fontFamily,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const CircularProgressIndicator(
                    color: Color.fromARGB(255, 255, 64, 129),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Waiting for opponent...',
                    style: TextStyle(color: Color.fromARGB(179, 237, 239, 240), fontFamily: GameVisuals.fontFamily),
                  ),
                  const SizedBox(height: 24),
                  TextButton(
                    onPressed: () {
                      MenuSound.play();
                      _leaveRoom(); // This now handles cleanup properly
                    },
                    child: const Text(
                      'Cancel',
                      style: TextStyle(color: Colors.white54, fontFamily: GameVisuals.fontFamily),
                    ),
                  ),
                ] else ...[
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color.fromARGB(255, 255, 64, 129),
                      foregroundColor: Colors.white,
                      minimumSize: const Size(double.infinity, 48),
                    ),
                    onPressed: menuTap(_createRoom),
                    child: const Text('Create', style: TextStyle(fontFamily: GameVisuals.fontFamily)),
                  ),
                  const SizedBox(height: 16),
                  TextButton(
                    onPressed: () {
                      MenuSound.play();
                      setState(() {
                        showCreateRoom = false;
                        showRoomSelection = true;
                      });
                    },
                    child: const Text(
                      'Back',
                      style: TextStyle(color: Colors.white54, fontFamily: GameVisuals.fontFamily),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget buildJoinRoomOverlay({required bool isMobile}) {
    if (GameVisuals.isTactile) return _tactileJoinRoomOverlay(isMobile: isMobile);
    final modalMaxWidth = MediaQuery.of(context).size.width - 40;
    return Positioned.fill(
      child: Container(
        color: Colors.black.withOpacity(0.8),
        child: Center(
          child: Container(
            constraints: BoxConstraints(maxWidth: (isMobile ? 300.0 : 400.0).clamp(0, modalMaxWidth)),
            padding: const EdgeInsets.all(24),
            margin: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.9),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: const Color.fromARGB(255, 255, 64, 129).withOpacity(0.5),
                width: 1.5,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.login,
                  size: 60,
                  color: Color.fromARGB(255, 255, 64, 129),
                ),
                const SizedBox(height: 16),
                Text(
                  'Join Room',
                  style: const TextStyle(
                    fontFamily: GameVisuals.fontFamily,
                    color: Color.fromARGB(255, 255, 64, 129),
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 24),
                TextField(
                  controller: roomCodeController,
                  decoration: InputDecoration(
                    hintText: 'Enter room code',
                    hintStyle: const TextStyle(
                      fontFamily: GameVisuals.fontFamily,
                      color: Colors.white54,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: Colors.white54),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(
                        color: Color.fromARGB(255, 255, 64, 129),
                      ),
                    ),
                  ),
                  style: const TextStyle(
                    fontFamily: GameVisuals.fontFamily,
                    color: Colors.white,
                  ),
                  textCapitalization: TextCapitalization.characters,
                  maxLength: 3,
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color.fromARGB(244, 255, 64, 128),
                    foregroundColor: Colors.white,
                    minimumSize: const Size(double.infinity, 48),
                  ),
                  onPressed: () {
                    MenuSound.play();
                    if (roomCodeController.text.trim().isNotEmpty) {
                      _joinRoom(roomCodeController.text.trim());
                    }
                  },
                  child: const Text('Join', style: TextStyle(fontFamily: GameVisuals.fontFamily)),
                ),
                const SizedBox(height: 16),
                TextButton(
                  onPressed: () {
                    MenuSound.play();
                    setState(() {
                      showJoinRoom = false;
                      showRoomSelection = true;
                      roomCodeController.clear();
                    });
                  },
                  child: const Text(
                    'Back',
                    style: TextStyle(
                      fontFamily: GameVisuals.fontFamily,
                      color: Colors.white54,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
Widget build(BuildContext context) {
  // The deal sound belongs to a game on screen; never let it outlive that.
  if (showInitialOverlay && _dealPlayer != null) _stopDealSound();
  // Hexed trial: tell every card face which card is cursed (none on the menu).
  _closeNewRunDialogIfGameOver();
  HexedCard.rank = showInitialOverlay ? null : _activeHexedRank;
  CharmedCard.rank = showInitialOverlay ? null : _activeCharmedRank;
  ChaoticCard.rank = showInitialOverlay ? null : _activeChaoticRank;
  if (showInitialOverlay) {
    RushedCard.rank = null;
    RushedCard.allOdds = false;
    WingedCard.rank = null;
    WingedCard.allEvens = false;
  } else {
    RushedCard.allOdds = _rushedOddsActive;
    RushedCard.rank = _rushedOddsActive ? null : _activeRushedRank;
    WingedCard.allEvens = _wingedEvensActive;
    WingedCard.rank = _wingedEvensActive ? null : _activeWingedRank;
  }
  final screenSize = MediaQuery.of(context).size;
  final screenWidth = screenSize.width;
  final screenHeight = screenSize.height;
  
  // Improved responsive breakpoints
  final isSmallPhone = screenWidth < 360;
  final isMobile = screenWidth < 600;
  final isTablet = screenWidth >= 600 && screenWidth < 1024;
  final isDesktop = screenWidth >= 1024;
  final isLandscape = screenWidth > screenHeight && screenHeight < 500;
  final isShortScreen = screenHeight < 600 || isLandscape;
  
  // NEW: Detect mobile web on wide screens (browser on laptop/desktop)
  // This is when screen is wide but aspect ratio suggests mobile viewport
  final isMobileWebOnWideScreen = screenWidth >= 600 && 
                                    screenHeight < 900 && 
                                    screenWidth / screenHeight > 1.3;
  
  // Max width for desktop AND mobile web on wide screens to keep game centered and phone-like
  final maxGameWidth = (isDesktop || isMobileWebOnWideScreen) ? 500.0 : double.infinity;
  
  // Dynamic scaling factor based on screen width (normalized to Pixel 7's 412px)
  final screenScale = (screenWidth / 412).clamp(0.8, 1.3);
  
  // NEW: Reduce vertical spacing on mobile web wide screens to prevent overlap
  final verticalSpacingSmall = isMobileWebOnWideScreen 
      ? 3.0 
      : (isShortScreen ? 4.0 : (isMobile ? 8.0 : 12.0));
  final verticalSpacingMedium = isMobileWebOnWideScreen 
      ? 6.0 
      : (isShortScreen ? 8.0 : (isMobile ? 16.0 : 32.0));
  
  // Responsive card dimensions - smaller on mobile web wide screens
  final playerCardWidth = isMobileWebOnWideScreen
      ? 65.0
      : (isMobile 
          ? (isSmallPhone ? 65.0 : 80.0 * screenScale).clamp(60.0, 85.0)
          : (isTablet ? 60.0 : 75.0));
  final playerCardHeight = playerCardWidth * 1.31;
  
  final prizeCardWidth = isMobileWebOnWideScreen
      ? 42.0
      : (isMobile
          ? (isSmallPhone ? 45.0 : 55.0 * screenScale).clamp(42.0, 60.0)
          : (isTablet ? 55.0 : 70.0));
  final prizeCardHeight = prizeCardWidth * 1.4;
  
  final fieldCardWidth = isMobileWebOnWideScreen
      ? 60.0
      : (isMobile
          ? (isSmallPhone ? 60.0 : 75.0 * screenScale).clamp(55.0, 80.0)
          : (isTablet ? 65.0 : 80.0));
  final fieldCardHeight = fieldCardWidth * 1.4;
  
  final opponentCardWidth = isMobileWebOnWideScreen
      ? 42.0
      : (isMobile
          ? (isSmallPhone ? 45.0 : 55.0 * screenScale).clamp(42.0, 60.0)
          : (isTablet ? 55.0 : 70.0));
  final opponentCardHeight = opponentCardWidth * 1.4;
  
  final horizontalCardSpacing = isSmallPhone ? 2.0 : (isMobile ? 4.0 : 8.0);

  return Scaffold(
      appBar: null,
      extendBodyBehindAppBar: true,
      extendBody: true,
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
  child: Stack(
    fit: StackFit.expand,
    children: [
      // Keep a dark background behind the playmat during transitions
      Container(color: GameVisuals.tableBackdrop),
      AnimatedSwitcher(
        duration: const Duration(milliseconds: 900),
        switchInCurve: Curves.easeInOut,
        switchOutCurve: Curves.easeInOut,
        transitionBuilder: (Widget child, Animation<double> animation) {
          return FadeTransition(
            opacity: animation,
            child: RepaintBoundary(child: child),
          );
        },
        child: RepaintBoundary(
          key: ValueKey(backgrounds[currentBackgroundIndex]),
          child: Transform.scale(
            scale: GameVisuals.playmatScale,
            child: Image.asset(
              backgrounds[currentBackgroundIndex],
              fit: BoxFit.cover,
              alignment: Alignment.center,
            ),
          ),
        ),
      ),
      // Tactile: outlined clouds + readability scrim, cross-fading with the playmat.
      if (GameVisuals.isTactile)
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 900),
          switchInCurve: Curves.easeInOut,
          switchOutCurve: Curves.easeInOut,
          child: TactileSkyOverlay(
            key: ValueKey('sky_${backgrounds[currentBackgroundIndex]}'),
            playmatAsset: backgrounds[currentBackgroundIndex],
          ),
        ),
    ],
  ),
),
            // Center game content with max width on desktop
            Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxGameWidth),
                child: Padding(
                  padding: EdgeInsets.all(
                    isMobile ? 16.0 : (isTablet ? 20.0 : 24.0),
                  ),
                  child: Column(
                    children: [
                      Flexible(
                        child: SingleChildScrollView(
                          child: Padding(
                            padding: EdgeInsets.only(
                              top: isShortScreen ? 60 : (isMobile ? 85 : 95),
                              bottom: isShortScreen ? 4 : (isMobile ? 8 : 16),
                              left: 0,
                              right: 0,
                            ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
// Arcade Score (top) - only in arcade mode
                            if (gameMode == 'arcade')
                              AnimatedBuilder(
                                animation: _scoreShakeAnimation,
                                builder: (context, child) {
                                  final shakeAmount = 2.0;
                                  final shakeX = sin(_scoreShakeAnimation.value * 7) * shakeAmount;
                                  final shakeY = cos(_scoreShakeAnimation.value * 11) * shakeAmount;
                                  return Transform.translate(
                                    offset: Offset(shakeX, shakeY),
                                    child: child,
                                  );
                                },
                                child: _ArcadeScoreDisplay(
                                  score: arcadeScore,
                                  streak: consecutivePlayerWins,
                                  isMobile: isMobile,
                                ),
                              ),
                            if (gameMode == 'arcade')
                              SizedBox(height: verticalSpacingSmall),
// UPDATED: Opponent modifiers positioned above opponent prize cards - now shows randomly assigned modifiers
                            buildOpponentModifierDisplay(isMobile: isMobile),

                            SizedBox(height: verticalSpacingSmall),
// Opponent prize cards (top) - hidden in arcade mode
                            if (gameMode != 'arcade')
                              Row(
                                key: ValueKey<String>('opp_prize_${opponentPrizeCards.length}_$_gameSessionId'),
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: List.generate(
                                  opponentPrizeCards.length,
                                  (index) => TweenAnimationBuilder<double>(
                                    key: ValueKey('opp_prize_${_gameSessionId}_$index'),
                                    tween: Tween(begin: 0.8, end: 1.0),
                                    duration: Duration(milliseconds: 300 + index * 50),
                                    curve: Curves.elasticOut,
                                    builder: (context, scale, child) {
                                      return Transform.scale(
                                        scale: scale,
                                        child: child,
                                      );
                                    },
                                    child: Padding(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: horizontalCardSpacing / 2,
                                      ),
                                      child: FloatingPrizeCard(
                                        index: index,
                                        child: Container(
                                          width: prizeCardWidth,
                                          height: prizeCardHeight,
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(8),
                                            boxShadow: GameVisuals.cardShadow,
                                          ),
                                          child: _dealCard(
                                            group: 'op',
                                            index: index,
                                            cardWidth: prizeCardWidth,
                                            tilt: (index - 1) * -7.0,
                                            child: CardWidget(
                                              isCardBack: true,
                                              cardBackAsset: _againstAi
                                                  ? aiOpponentCardbackAsset
                                                  : (playerCardbackAssets[opponentId] ?? CardWidget.defaultCardBackAsset),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            SizedBox(height: verticalSpacingSmall),
// Opponent hand
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: List.generate(
                                opponentHand.length,
                                (oi) => Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: horizontalCardSpacing / 2,
                                  ),
                                  child: Container(
                                    width: opponentCardWidth,
                                    height: opponentCardHeight,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(8),
                                      boxShadow: GameVisuals.cardShadow,
                                    ),
                                    child: _dealCard(
                                      group: 'oh',
                                      index: oi,
                                      cardWidth: opponentCardWidth,
                                      tilt: oi.isOdd ? 6 : -6,
                                      child: CardWidget(
                                        isCardBack: true,
                                        cardBackAsset: _againstAi
                                            ? aiOpponentCardbackAsset
                                            : (playerCardbackAssets[opponentId] ?? CardWidget.defaultCardBackAsset),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(height: verticalSpacingMedium),
// Field area
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(
                                  flex: isMobile ? 1 : 2,
                                  child: (!showInitialOverlay && _logBoxVisible())
                                      ? Container(
                                          key: const ValueKey('match-log-box'),
                                          constraints: BoxConstraints(
                                            maxWidth: isSmallPhone
                                                ? 140
                                                : (isMobile ? 180 : (isTablet ? 200 : 250)),
                                            minHeight: isMobile ? 40 : 50,
                                            maxHeight: isShortScreen ? 60 : (isMobile ? 80 : 100),
                                          ),
                                          padding: EdgeInsets.symmetric(
                                            horizontal: isMobile ? 8 : 12,
                                            vertical: isMobile ? 6 : 8,
                                          ),
                                          margin: EdgeInsets.only(
                                            right: isMobile ? 8 : 12,
                                            // Room for the hard lip. Buttons drop twice their outline.
                                            bottom: GameVisuals.isTactile ? 5 : 0,
                                          ),
                                          decoration: BoxDecoration(
                                            color: GameVisuals.logBoxFill,
                                            borderRadius:
                                                BorderRadius.circular(8),
                                            border: Border.all(
                                              color: GameVisuals.logBoxBorder,
                                              width: GameVisuals.isTactile ? 2.5 : 0.5,
                                            ),
                                            boxShadow: GameVisuals.isTactile
                                                ? const [
                                                    BoxShadow(
                                                      color: TactilePalette.ink,
                                                      offset: Offset(0, 5),
                                                    ),
                                                  ]
                                                : null,
                                          ),
                                          alignment: Alignment.centerLeft,
                                          child: AnimatedSwitcher(
                                            duration: const Duration(milliseconds: 150),
                                            transitionBuilder: (Widget child, Animation<double> animation) {
                                              return FadeTransition(
                                                opacity: animation,
                                                child: child,
                                              );
                                            },
                                            child: activityLog.isNotEmpty
                                                ? _TypewriterText(
                                                    key: ValueKey<String>(activityLog.last + activityLog.length.toString()),
                                                    text: activityLog.last,
                                                    textAlign: TextAlign.left,
                                                    characterDuration: const Duration(milliseconds: 18),
                                                    style: TextStyle(
                                                      color: GameVisuals.logText(activityLogColor),
                                                      fontSize: isMobile
                                                          ? 14
                                                          : (isTablet ? 14 : 16),
                                                      height: 1.2,
                                                      fontWeight: FontWeight.w500,
                                                      fontFamily: GameVisuals.fontFamily,
                                                    ),
                                                  )
                                                : const SizedBox.shrink(key: ValueKey('empty')),
                                          ),
                                        )
                                      : const SizedBox.shrink(),
                                ),
                                Stack(
  clipBehavior: Clip.none,
  children: [
    // Tactile: cards resting under the top card, each at its own slight tilt.
    if (GameVisuals.isTactile && field.length > 1)
      for (var pi_ = max(0, field.length - 3); pi_ < field.length - 1; pi_++)
        Positioned.fill(
          key: ValueKey('pile_under_$pi_'),
          child: TactilePileCard(
            pose: TactilePilePose.of(pi_, field[pi_], fieldCardWidth),
            child: CardWidget(
              value: field[pi_] == 'a'
                  ? '${((pi_ < fieldAceValueHistory.length ? fieldAceValueHistory[pi_] : null) ?? 14).toInt()}'
                  : field[pi_],
              isJoker: field[pi_] == 'jkr',
              wearEquip: _playerPlayedFieldCard(pi_),
              equippedId: _remoteEquippedCard(pi_),
            ),
          ),
        ),
    AnimatedSwitcher(
      key: const ValueKey('field_switcher'),
      duration: const Duration(milliseconds: 280),
      layoutBuilder: GameVisuals.isTactile
          ? (Widget? current, List<Widget> previous) => Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: <Widget>[...previous, if (current != null) current],
              )
          : AnimatedSwitcher.defaultLayoutBuilder,
      transitionBuilder: (Widget child,
          Animation<double> animation) {
        if (GameVisuals.isTactile) {
          // The incoming card is opaque at once (it lowers itself, see
          // TactileLandingCard) and the previous top card now sits in the pile
          // underneath, so only a card leaving an emptied field fades out. The
          // structure never changes, so the card keeps its state.
          return AnimatedBuilder(
            animation: animation,
            child: child,
            builder: (context, c) => Opacity(
              opacity: animation.status == AnimationStatus.reverse ? animation.value : 1.0,
              child: c,
            ),
          );
        }
        // Subtle downward placement animation
        final slideAnimation = Tween<Offset>(
          begin: const Offset(0, -0.065), // Start slightly above
          end: Offset.zero,
        ).animate(CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        ));
        
        final scaleAnimation = Tween<double>(
          begin: 1.02, // Start slightly larger (coming from above)
          end: 1.0,
        ).animate(CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        ));
        
        return SlideTransition(
          position: slideAnimation,
          child: FadeTransition(
            opacity: CurvedAnimation(
              parent: animation,
              curve: Curves.easeOut,
            ),
            child: ScaleTransition(
              scale: scaleAnimation,
              child: child,
            ),
          ),
        );
      },
      child: field.isNotEmpty
          ? Container(
              key: ValueKey('${field.last}_${field.length}_${field.last == 'a' ? (fieldAceValue ?? 14) : ''}'), // Include ace value for correct asset when ace is on field
              width: fieldCardWidth,
              height: fieldCardHeight,
              decoration: BoxDecoration(
                borderRadius:
                    BorderRadius.circular(8),
                boxShadow: GameVisuals.cardShadow,
              ),
              child: () {
                final topCard = CardWidget(
                  value: field.last == 'a'
                      ? '${(fieldAceValue ?? 14).toInt()}'
                      : field.last,
                  isJoker: field.last == 'jkr',
                  wearEquip: _playerPlayedFieldCard(field.length - 1),
                  equippedId: _remoteEquippedCard(field.length - 1),
                );
                return GameVisuals.isTactile
                    ? TactileLandingCard(
                        pose: TactilePilePose.of(field.length - 1, field.last, fieldCardWidth),
                        child: topCard,
                      )
                    : topCard;
              }(),
            )
          : const SizedBox.shrink(),
    ),
    // Tactile opening deal: the deck at the centre of the board.
    if (_tactileDealElapsedMs() case final dealMs?)
      if (dealMs < TactileDealTiming.totalMs(_tactileDealCount()) && _tactileDealCount() > 0 && _startDealSound())
        Positioned.fill(
          key: const ValueKey('tactile_deck_slot'),
          child: OverflowBox(
            maxWidth: double.infinity,
            maxHeight: double.infinity,
            child: KeyedSubtree(
              key: _tactileDeckKey,
              child: TactileDealDeck(
                key: ValueKey('tdeck_$_tactileDealId'),
                count: _tactileDealCount(),
                startElapsedMs: dealMs,
                deckWidth: _tactileDeckWidth,
                back: CardWidget(
                  isCardBack: true,
                  cardBackAsset: playerCardbackAssets[playerId] ?? CardWidget.defaultCardBackAsset,
                ),
              ),
            ),
          ),
        ),
    // Card splash effect
    if (_showCardSplash && field.isNotEmpty)
      Positioned.fill(
        child: Center(
          child: _CardSplashEffect(
            width: fieldCardWidth,
            height: fieldCardHeight,
          ),
        ),
      ),
    // Prize win shine animation (player wins)
    // Show the shine even when the field is empty (e.g. opponent timeout prize)
    if (_showPrizeWinShine)
      Positioned.fill(
        child: _PrizeWinShine(
          width: fieldCardWidth,
          height: fieldCardHeight,
        ),
      ),
    // Opponent win shine animation (dark grey)
    if (_showOpponentWinShine)
      Positioned.fill(
        child: _OpponentWinShine(
          width: fieldCardWidth,
          height: fieldCardHeight,
        ),
      ),
  ],
),
                                Expanded(
                                  flex: isMobile ? 1 : 2,
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [
                                      if (!showInitialOverlay)
                                        buildTimer(
                                          isMobile: isMobile,
                                          isTablet: isTablet,
                                          isSmallPhone: isSmallPhone,
                                          isShortScreen: isShortScreen,
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: verticalSpacingMedium),
                            buildCardSelectionRow(
                              isMobile: isMobile,
                              isTablet: isTablet,
                              isSmallPhone: isSmallPhone,
                              screenScale: screenScale,
                            ),
// Player hand with turn indicator (key for tutorial highlight)
                            KeyedSubtree(
                              key: _playerHandKey,
                              child: _TurnIndicatorContainer(
  isPlayerTurn: isPlayerTurn && !gameOver,
  child: Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: List.generate(playerHand.length, (index) {
      String cardValue = playerHand[index];
      bool isSelected = selectedIndices.contains(index);
      bool isInteractive = isPlayerTurn && !gameOver;
      
      final handCard = KeyedSubtree(
        key: index < _playerCardKeys.length ? _playerCardKeys[index] : null,
        child: AnimatedBuilder(
        animation: _mulliganShakeAnimation,
        builder: (context, child) {
          // Calculate shake offset - only apply to the card being shuffled
          final shakeOffset = (_isMulliganAnimating && _shufflingCardIndex == index)
              ? sin(_mulliganShakeAnimation.value * pi * 4) * 2.25 
              : 0.0;
          
          return Transform.translate(
            offset: Offset(shakeOffset, 0),
            child: child,
          );
        },
        child: GestureDetector(
          onTap: isInteractive ? () => toggleCardSelection(index) : null,
          onVerticalDragStart: isInteractive
              ? (_) {
                  setState(() {
                    _swipingCardIndex = index;
                    _swipeTiltAmount = 0.0;
                  });
                }
              : null,
          onVerticalDragUpdate: isInteractive && _swipingCardIndex == index
              ? (details) {
                  setState(() {
                    // Up (negative dy) builds positive tilt; down builds negative.
                    _swipeTiltAmount =
                        (_swipeTiltAmount - details.delta.dy / 60).clamp(-1.0, 1.0);
                  });
                }
              : null,
          onVerticalDragCancel: isInteractive
              ? () {
                  if (_swipingCardIndex == index) {
                    setState(() {
                      _swipingCardIndex = null;
                      _swipeTiltAmount = 0.0;
                    });
                  }
                }
              : null,
          onVerticalDragEnd: isInteractive
              ? (details) {
                  final velocity = details.primaryVelocity;
                  final swipeUp = (velocity != null && velocity < -300) ||
                      _swipeTiltAmount > 0.55;
                  final swipeDown = (velocity != null && velocity > 300) ||
                      _swipeTiltAmount < -0.55;
                  final canWingedMulligan = swipeDown &&
                      index < playerHand.length &&
                      _handIndexIsWinged(index, forPlayer: true);
                  final willTrigger = swipeUp ||
                      (swipeDown &&
                          (gameMode == 'arcade' || canWingedMulligan));
                  // Always release the swipe latch so the next drag can re-arm,
                  // including after a successful winged mulligan.
                  if (_swipingCardIndex == index) {
                    setState(() {
                      _swipingCardIndex = null;
                      _swipeTiltAmount = 0.0;
                    });
                  }
                  if (!willTrigger) return;
                  if (swipeUp) {
                    handleSwipeUpToPlay(index);
                  } else if (canWingedMulligan) {
                    // Winged mulligan is independent of Arcade's once-per-turn
                    // swipe-down shuffle — prefer it so neither consumes the other.
                    _handleWingedCardMulligan(index);
                  } else if (swipeDown && gameMode == 'arcade') {
                    _handleArcadeCardShuffle(index);
                  }
                }
              : null,
          onHorizontalDragStart: isInteractive && cardValue == 'a' && _trialLockedAce == null
              ? (_) {
                  setState(() {
                    _swipingAceIndex = index;
                    _swipeAceAmount = 0.0;
                    _swipeAceDirection = -1;
                  });
                }
              : null,
          onHorizontalDragUpdate: isInteractive && cardValue == 'a' && _trialLockedAce == null && _swipingAceIndex == index
              ? (details) {
                  setState(() {
                    _swipeAceDirection = details.delta.dx < 0 ? -1 : 1;
                    _swipeAceAmount = (_swipeAceAmount + details.delta.dx.abs() / 60).clamp(0.0, 1.0);
                  });
                }
              : null,
          onHorizontalDragEnd: isInteractive && cardValue == 'a' && _trialLockedAce == null
              ? (details) {
                  final velocity = details.primaryVelocity ?? 0.0;
                  if (velocity.abs() > 300) {
                    HapticFeedback.lightImpact();
                    setState(() {
                      _aceValueFromHandSwipe[index] = velocity > 0 ? 14 : 1;
                    });
                  }
                  setState(() {
                    _swipingAceIndex = null;
                    _swipeAceAmount = 0.0;
                    _swipeAceDirection = -1;
                  });
                }
              : null,
          child: Transform.translate(
            offset: _swipingAceIndex == index && cardValue == 'a' && _swipeAceAmount > 0
                ? Offset(3 * _swipeAceAmount * _swipeAceDirection, 0)
                : Offset.zero,
            child: Transform(
              alignment: Alignment.center,
              transform: _swipingAceIndex == index && cardValue == 'a' && _swipeAceAmount > 0
                  ? (Matrix4.identity()
                    ..setEntry(3, 2, 0.001)
                    ..rotateY(-0.12 * _swipeAceAmount * _swipeAceDirection))
                  : Matrix4.identity(),
              child: Transform.translate(
                offset: _swipingCardIndex == index && _swipeTiltAmount != 0
                    ? Offset(0, -3 * _swipeTiltAmount)
                    : Offset.zero,
                child: Transform(
                  alignment: _swipeTiltAmount < 0
                      ? Alignment.topCenter
                      : Alignment.bottomCenter,
                  transform: _swipingCardIndex == index && _swipeTiltAmount != 0
                      ? (Matrix4.identity()
                        ..setEntry(3, 2, 0.001)
                        ..rotateX(-0.12 * _swipeTiltAmount))
                      : Matrix4.identity(),
                  child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOutCubic,
          transform: Matrix4.translationValues(
            0,
            isSelected ? -12 : 0,
            0,
          ),
          child: AnimatedScale(
            scale: isSelected ? 1.05 : 1.0,
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeOutCubic,
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 200),
              opacity: isInteractive ? 1.0 : 0.5,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isSelected
                        ? _playSelectionBorder
                        : Colors.transparent,
                    width: isSelected ? (GameVisuals.isTactile ? 3.5 : 2.5) : 0,
                  ),
                  boxShadow: (GameVisuals.isTactile && !isSelected) ? const <BoxShadow>[] : [
                    BoxShadow(
                      color: isSelected
                          ? _playSelectionGlow
                          : Colors.black.withOpacity(0.4),
                      blurRadius: isSelected ? 16 : 8,
                      offset: Offset(2, isSelected ? 8 : 4),
                      spreadRadius: isSelected ? 2 : 1,
                    ),
                  ],
                ),
                margin: EdgeInsets.symmetric(
                    horizontal: horizontalCardSpacing),
                child: SizedBox(
                  width: playerCardWidth,
                  height: playerCardHeight,
                  child: TactileBinaryShake(
                    face: _handCardFace(cardValue, index),
                    enabled: isPlayerTurn &&
                        (isBinaryCard(cardValue) ||
                            _climbAppliesTo(cardValue) ||
                            _chaoticAppliesTo(cardValue, handIndex: index)),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      switchInCurve: Curves.easeOut,
                      switchOutCurve: Curves.easeIn,
                      transitionBuilder: (Widget child, Animation<double> animation) {
                        return ScaleTransition(
                          scale: Tween<double>(begin: 0.7, end: 1.0).animate(
                            CurvedAnimation(parent: animation, curve: Curves.easeOutBack),
                          ),
                          child: child,
                        );
                      },
                      child: CardWidget(
                        key: ValueKey<String>(_handCardFace(cardValue, index)),
                        value: _handCardFace(cardValue, index),
                        isJoker: _handCardFace(cardValue, index) == 'jkr',
                        wearEquip: true,
                        forceChaotic:
                            _chaoticAppliesTo(cardValue, handIndex: index),
                        arcadeGimmicks: _playerArcadeTagsAt(index),
                      ),
                    ),
                  ),
                ),
                ),
              ),
                ),
              ),
            ),
            ),
          ),
        ),
        ),
        ),
      );
      return _dealCard(
        group: 'h',
        index: index,
        cardWidth: playerCardWidth,
        tilt: index.isOdd ? 8 : -8,
        back: GameVisuals.isTactile
            ? SizedBox(
                width: playerCardWidth,
                height: playerCardHeight,
                child: CardWidget(
                  isCardBack: true,
                  cardBackAsset: playerCardbackAssets[playerId] ?? CardWidget.defaultCardBackAsset,
                ),
              )
            : null,
        child: handCard,
      );
    }),
  ),
),
                            ),
                            SizedBox(height: verticalSpacingSmall),
// Player prize cards (hidden in arcade mode; key for tutorial highlight)
                            if (gameMode != 'arcade')
                              KeyedSubtree(
                                key: _playerPrizeCardsKey,
                                child: Row(
                                key: ValueKey<String>('player_prize_${playerPrizeCards.length}_$_gameSessionId'),
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: List.generate(
                                  playerPrizeCards.length,
                                  (index) => TweenAnimationBuilder<double>(
                                    key: ValueKey('player_prize_${_gameSessionId}_$index'),
                                    tween: Tween(begin: 0.8, end: 1.0),
                                    duration: Duration(milliseconds: 300 + index * 50),
                                    curve: Curves.elasticOut,
                                    builder: (context, scale, child) {
                                      return Transform.scale(
                                        scale: scale,
                                        child: child,
                                      );
                                    },
                                    child: Padding(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: horizontalCardSpacing / 2,
                                      ),
                                      child: FloatingPrizeCard(
                                        index: index,
                                        child: Container(
                                          width: prizeCardWidth,
                                          height: prizeCardHeight,
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(8),
                                            boxShadow: GameVisuals.cardShadow,
                                          ),
                                          child: _dealCard(
                                            group: 'mp',
                                            index: index,
                                            cardWidth: prizeCardWidth,
                                            tilt: 8,
                                            child: CardWidget(
                                              isCardBack: true,
                                              cardBackAsset: playerCardbackAssets[playerId] ?? CardWidget.defaultCardBackAsset,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(height: verticalSpacingSmall),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
            if (gameMode == 'human' &&
                opponentId != null &&
                playerId != null &&
                !showInitialOverlay &&
                !gameOver)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.7),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            '${multiplayerMatchWins[playerId] ?? 0}',
                            style: TextStyle(
                              fontFamily: GameVisuals.fontFamily,
                              fontSize: isMobile ? 13 : 15,
                              fontWeight: FontWeight.bold,
                              color: Colors.white.withOpacity(0.9),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            child: Text(
                              playerNames[opponentId] ?? 'Opponent',
                              style: TextStyle(
                                fontFamily: GameVisuals.fontFamily,
                                fontSize: isMobile ? 13 : 15,
                                fontWeight: FontWeight.bold,
                                color: Colors.white.withOpacity(0.95),
                              ),
                            ),
                          ),
                          Text(
                            '${multiplayerMatchWins[opponentId] ?? 0}',
                            style: TextStyle(
                              fontFamily: GameVisuals.fontFamily,
                              fontSize: isMobile ? 13 : 15,
                              fontWeight: FontWeight.bold,
                              color: Colors.white.withOpacity(0.9),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            if (isTutorialActive && currentTutorialStep < tutorialSteps.length)
              Positioned.fill(
                child: _TutorialOverlay(
                  step: tutorialSteps[currentTutorialStep],
                  highlightRect: _getHighlightRect(),
                  onTapAnywhere: _handleTutorialTapAnywhere,
                  onSkipTutorial: _completeTutorial,
                  isMobile: isMobile,
                  showSkipButton: _tutorialShowSkipButton,
                  isTransitioning: _tutorialStepTransitioning,
                ),
              ),
            if (gameOver && !_showNicknameDialogForHighScore)
              Positioned.fill(
                child: _GameOverOverlay(
                  winner: winner,
                  isMobile: isMobile,
                  waitingForRematch: _waitingForRematch,
                  gameMode: gameMode,
                  arcadeScore: arcadeScore,
                  arcadeHighScore: arcadeHighScore,
                  arcadeHighestStreak: arcadeHighestStreak,
                  arcadeSurvivalTime: arcadeSurvivalTime,
                  arcadeValidPlaysCount: arcadeValidPlaysCount,
                  onNextGame: () {
                    if (gameMode == 'human') {
                      setState(() {
                        _waitingForRematch = true;
                      });
                      _startRematch();
                    } else if (gameMode == 'arcade') {
                      // Restart arcade mode
                      _startArcadeMode();
                    } else if (gameMode == 'trials') {
                      _beginTrial(keepStreak: true, rotateBackground: true);
                    } else {
                      setState(() {
                        _setupGame();
                      });
                    }
                  },
                  onLeaveRoom: () {
                    // Ensure we leave the Firebase room and then
                    // fully prepare the app for multiplayer/initial overlay state
                    _leaveRoom();
                    _prepareForMultiplayer();
                    // Reinitialize underlying game state so the initial overlay shows a fresh game
                    _setupGame(rotateBackground: false);
                  },
                ),
              ),
            if (showInitialOverlay && (!waitingForOpponent || isSearchingForGame))
  Positioned.fill(
    child: Container(
      color: GameVisuals.homeScrim,
      child: Listener(
        // Full-screen so a fan swipe may begin anywhere; taps still reach buttons.
        behavior: HitTestBehavior.translucent,
        onPointerDown: GameVisuals.isTactile
            ? (e) => _tactileHomeHeroKey.currentState?.onFanPointerDown(e)
            : null,
        onPointerMove: GameVisuals.isTactile
            ? (e) => _tactileHomeHeroKey.currentState?.onFanPointerMove(e)
            : null,
        onPointerUp: GameVisuals.isTactile
            ? (e) => _tactileHomeHeroKey.currentState?.onFanPointerEnd(e)
            : null,
        onPointerCancel: GameVisuals.isTactile
            ? (e) => _tactileHomeHeroKey.currentState?.onFanPointerEnd(e)
            : null,
        child: Stack(
        children: [
          Padding(
            padding: GameVisuals.isTactile
                ? EdgeInsets.only(
                    top: kTactileHomeTopReserve,
                    bottom: tactileHomeCompact(context) ? kTactileHomeBottomReserve - 4 : kTactileHomeBottomReserve)
                : EdgeInsets.zero,
            child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (GameVisuals.isTactile)
                  Flexible(
                    child: TactileHomeHero(
                      key: _tactileHomeHeroKey,
                      isMobile: isMobile,
                      onFlipSound: playTapSound,
                    ),
                  ),
                if (GameVisuals.isTactile) SizedBox(height: tactileHomeCompact(context) ? 2 : (isMobile ? 10 : 16)),
                _LongPressGlowIcon(
                  icon: Icons.content_cut_sharp,
                  size: GameVisuals.isTactile ? 44 : 100,
                  baseColor: GameVisuals.homeAccent,
                  baseBlurRadius: 12,
                  secondaryShadow: false,
                  onLongPress: () {
                    // Delay to allow glow animation to be visible
                    Future.delayed(const Duration(milliseconds: 450), () {
                      _startArcadeMode();
                    });
                  },
                ),
                if (!GameVisuals.isTactile) const SizedBox(height: 24),
                if (!GameVisuals.isTactile)
                const Text(
                  ' ',
                  style: TextStyle(
                    color: Color.fromARGB(255, 77, 104, 255),
                    fontSize: 48,
                    fontWeight: FontWeight.bold,
                    shadows: [
                      Shadow(blurRadius: 12, color: Colors.indigo),
                    ],
                  ),
                ),
                SizedBox(height: GameVisuals.isTactile && tactileHomeCompact(context) ? 8 : (isMobile ? 16 : 32)),
                if (GameVisuals.isTactile)
                  TactileSlabButton(
                    key: const ValueKey('tactile-home-play'),
                    label: 'Play',
                    width: TactileHomeButtonSpec.width(context, isMobile: isMobile),
                    height: TactileHomeButtonSpec.primaryBody + TactileHomeButtonSpec.primaryDepth,
                    fontSize: TactileHomeButtonSpec.primaryFont,
                    depth: TactileHomeButtonSpec.primaryDepth,
                    radius: TactileHomeButtonSpec.radius,
                    outline: TactileHomeButtonSpec.outline,
                    cssShine: true,
                    letterSpacing: TactileHomeButtonSpec.letterSpacing,
                    labelTopNudge: TactileHomeButtonSpec.labelTopNudge,
                    color: GameVisuals.homePlayButton,
                    onPressed: () {
                      setState(() {
                        showInitialOverlay = false;
                      });
                      _setupGame(rotateBackground: false);
                    },
                  )
                else
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: GameVisuals.homePlayButton,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 32,
                      vertical: 16,
                    ),
                  ),
                  onPressed: () {
                    MenuSound.play();
                    setState(() {
                      showInitialOverlay = false;
                    });
                    // Fully initialize a new game when Play is pressed
                    _setupGame(rotateBackground: false);
                  },
                  child: const Text(
                    'Play',
                    style: TextStyle(
                      fontFamily: GameVisuals.fontFamily,
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (GameVisuals.isTactile) ...[
                  SizedBox(height: tactileHomeCompact(context) ? 8 : TactileHomeButtonSpec.gapPlayToRow),
                  SizedBox(
                    width: TactileHomeButtonSpec.width(context, isMobile: isMobile),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        SizedBox(
                          width: (TactileHomeButtonSpec.width(context, isMobile: isMobile) -
                                  TactileHomeButtonSpec.rowGap) /
                              2,
                          child: TactileSlabButton(
                            key: const ValueKey('tactile-home-versus'),
                            label: 'Versus',
                            color: TactilePalette.playLavender,
                            textColor: TactilePalette.ink,
                            height: TactileHomeButtonSpec.secondaryBody +
                                TactileHomeButtonSpec.secondaryDepth,
                            fontSize: TactileHomeButtonSpec.secondaryFont,
                            depth: TactileHomeButtonSpec.secondaryDepth,
                            radius: TactileHomeButtonSpec.radius,
                            outline: TactileHomeButtonSpec.outline,
                            cssShine: true,
                            letterSpacing: TactileHomeButtonSpec.letterSpacing,
                            labelTopNudge: TactileHomeButtonSpec.labelTopNudge,
                            horizontalPadding: 8,
                            // Same Vs flow the classic top-left chip opens.
                            onPressed: _showGameModeSelection,
                          ),
                        ),
                        SizedBox(
                          width: (TactileHomeButtonSpec.width(context, isMobile: isMobile) -
                                  TactileHomeButtonSpec.rowGap) /
                              2,
                          child: AnimatedBuilder(
                            animation: _arcade3xShakeController,
                            builder: (context, child) {
                              final t = _arcade3xShakeController.value;
                              final damp = (1.0 - t).clamp(0.0, 1.0);
                              final shakeX =
                                  t > 0 && t < 1 ? sin(t * pi * 5) * 1.6 * damp : 0.0;
                              return Transform.translate(
                                offset: Offset(shakeX, 0),
                                child: child,
                              );
                            },
                            child: GestureDetector(
                              onHorizontalDragEnd: (details) {
                                final v = details.primaryVelocity ?? 0;
                                if (v > 220) {
                                  _setTripledArcadeMode(true);
                                } else if (v < -220) {
                                  _setTripledArcadeMode(false);
                                }
                              },
                              child: TactileSlabButton(
                                key: const ValueKey('tactile-home-arcade'),
                                label: _tripledArcadeMode ? '3X Arcade' : 'Arcade',
                                color: _tripledArcadeMode
                                    ? TactilePalette.arcade3xOrange
                                    : TactilePalette.sky,
                                splitColor: _tripledArcadeMode
                                    ? TactilePalette.sky
                                    : null,
                                textColor: TactilePalette.ink,
                                height: TactileHomeButtonSpec.secondaryBody +
                                    TactileHomeButtonSpec.secondaryDepth,
                                fontSize: _tripledArcadeMode
                                    ? TactileHomeButtonSpec.secondaryFont - 1
                                    : TactileHomeButtonSpec.secondaryFont,
                                depth: TactileHomeButtonSpec.secondaryDepth,
                                radius: TactileHomeButtonSpec.radius,
                                outline: TactileHomeButtonSpec.outline,
                                cssShine: true,
                                letterSpacing: TactileHomeButtonSpec.letterSpacing,
                                labelTopNudge: TactileHomeButtonSpec.labelTopNudge,
                                horizontalPadding: 8,
                                // Same Arcade start as the long-press on the scissors.
                                onPressed: _startArcadeMode,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: tactileHomeCompact(context) ? 8 : TactileHomeButtonSpec.gapPlayToRow),
                  SizedBox(
                    width: TactileHomeButtonSpec.width(context, isMobile: isMobile),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        SizedBox(
                          width: (TactileHomeButtonSpec.width(context, isMobile: isMobile) -
                                  TactileHomeButtonSpec.rowGap) /
                              2,
                          child: AnimatedBuilder(
                            animation: _trials2xShakeController,
                            builder: (context, child) {
                              final t = _trials2xShakeController.value;
                              final damp = (1.0 - t).clamp(0.0, 1.0);
                              final shakeX =
                                  t > 0 && t < 1 ? sin(t * pi * 5) * 1.6 * damp : 0.0;
                              return Transform.translate(
                                offset: Offset(shakeX, 0),
                                child: child,
                              );
                            },
                            child: GestureDetector(
                              onHorizontalDragEnd: (details) {
                                final v = details.primaryVelocity ?? 0;
                                if (v > 220) {
                                  _setDoubledTrialsMode(true);
                                } else if (v < -220) {
                                  _setDoubledTrialsMode(false);
                                }
                              },
                              child: TactileSlabButton(
                                key: const ValueKey('tactile-home-trials'),
                                label: _doubledTrialsMode ? '3X Trials' : 'Trials',
                                color: _doubledTrialsMode
                                    ? TactilePalette.trials2xBlue
                                    : TactilePalette.trialsViolet,
                                splitColor: _doubledTrialsMode
                                    ? TactilePalette.trialsViolet
                                    : null,
                                textColor: TactilePalette.ink,
                                height: TactileHomeButtonSpec.secondaryBody +
                                    TactileHomeButtonSpec.secondaryDepth,
                                fontSize: _doubledTrialsMode
                                    ? TactileHomeButtonSpec.secondaryFont - 1
                                    : TactileHomeButtonSpec.secondaryFont,
                                depth: TactileHomeButtonSpec.secondaryDepth,
                                radius: TactileHomeButtonSpec.radius,
                                outline: TactileHomeButtonSpec.outline,
                                cssShine: true,
                                letterSpacing: TactileHomeButtonSpec.letterSpacing,
                                labelTopNudge: TactileHomeButtonSpec.labelTopNudge,
                                horizontalPadding: 8,
                                onPressed: () => _beginTrial(keepStreak: false),
                              ),
                            ),
                          ),
                        ),
                        SizedBox(
                          width: (TactileHomeButtonSpec.width(context, isMobile: isMobile) -
                                  TactileHomeButtonSpec.rowGap) /
                              2,
                          child: TactileSlabButton(
                            key: const ValueKey('tactile-home-unlocks'),
                            label: 'Unlocks',
                            color: TactilePalette.unlocksBlue,
                            textColor: TactilePalette.ink,
                            height: TactileHomeButtonSpec.secondaryBody +
                                TactileHomeButtonSpec.secondaryDepth,
                            fontSize: TactileHomeButtonSpec.secondaryFont,
                            depth: TactileHomeButtonSpec.secondaryDepth,
                            radius: TactileHomeButtonSpec.radius,
                            outline: TactileHomeButtonSpec.outline,
                            cssShine: true,
                            letterSpacing: TactileHomeButtonSpec.letterSpacing,
                            labelTopNudge: TactileHomeButtonSpec.labelTopNudge,
                            horizontalPadding: 8,
                            onPressed: () => setState(() => showUnlocks = true),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                SizedBox(height: GameVisuals.isTactile && tactileHomeCompact(context) ? 0 : 12),
                if (!GameVisuals.isTactile) ...[
                  _buildHowToPlayLink(),
                  _buildRulesPanel(isMobile: isMobile),
                ],
              ],
            ),
          ),
          ),
          // High score display in bottom-right
          if (!GameVisuals.isTactile)
          Positioned(
            bottom: isMobile ? 30 : 40,
            right: isMobile ? 17 : 32,
            child: buildHighScore(isMobile: isMobile),
          ),
          // Tactile: How to Play at the bottom. The best streak lives in Settings.
          if (GameVisuals.isTactile)
            Positioned(
              left: 0,
              right: 0,
              bottom: isMobile ? 26 : 40,
              child: Column(
                key: const ValueKey('tactile-home-howto'),
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildRulesPanel(isMobile: isMobile),
                  _buildHowToPlayLink(),
                ],
              ),
            ),
        ],
        ),
      ),
    ),
  ),
            if (showRoomSelection || isSearchingForGame)
              buildRoomSelectionOverlay(isMobile: isMobile),
            if (showCreateRoom) buildCreateRoomOverlay(isMobile: isMobile),
            if (showJoinRoom) buildJoinRoomOverlay(isMobile: isMobile),
            if (GameVisuals.isTactile && gameMode == 'ai' && !isTutorialActive)
              Positioned(
                // Keyed so this slot survives the home overlay leaving the
                // stack. Without it the shrink starts already finished.
                key: const ValueKey('tactile-difficulty-slot'),
                // Same corner as the Settings slab. In a match the slab shrinks
                // toward this corner so it stays out of the way.
                top: isMobile ? 18 : 28,
                right: isMobile ? 20 : 30,
                child: _MatchDifficultyScale(
                  shrunk: !showInitialOverlay,
                  value: aiDifficulty,
                  onChanged: (v) => setState(() => aiDifficulty = v),
                ),
              ),
            if (!GameVisuals.isTactile && gameMode == 'ai' && !isTutorialActive)
              Positioned(
                top: isMobile ? 20 : 30,
                right: isMobile ? 15 : 30,
                child: Material(
                  color: Colors.transparent,
                  child: buildDifficultySelector(isMobile: isMobile),
                ),
              ),
            if (GameVisuals.isTactile && gameMode == 'trials' && _trial != null && !showInitialOverlay && !isTutorialActive)
              Positioned(
                top: isMobile ? 18 : 28,
                right: isMobile ? 20 : 30,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    TactileDiceButton(onPressed: _onTrialDicePressed),
                    const SizedBox(width: 2),
                    _buildTrialChip(),
                  ],
                ),
              ),
            if (GameVisuals.isTactile &&
                gameMode == 'human' &&
                roomLucky &&
                luckyEffects.length == 2 &&
                !showInitialOverlay)
              Positioned(
                top: isMobile ? 18 : 28,
                right: isMobile ? 20 : 30,
                child: _buildLuckyChip(),
              ),
          // Settings icon (only on initial overlay)
          if (showInitialOverlay && GameVisuals.isTactile)
            Positioned(
              top: isMobile ? 18 : 28,
              left: isMobile ? 20 : 30,
              child: AnimatedScale(
                scale: (showSettings || showLeaderboard) ? 0.0 : 1.0,
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeIn,
                alignment: Alignment.center,
                child: TactileIconSlab(
                  key: const ValueKey('tactile-home-settings'),
                  mark: '&',
                  tooltip: 'Settings',
                  onPressed: (showSettings || showLeaderboard) ? null : _openSettings,
                ),
              ),
            ),
          if (showInitialOverlay && !GameVisuals.isTactile)
            Positioned(
              bottom: isMobile ? 18 : 28,
              left: isMobile ? 15 : 30,
              child: AnimatedScale(
                scale: (showSettings || showLeaderboard) ? 0.0 : 1.0,
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeIn,
                alignment: Alignment.center,
                child: IconButton(
                  icon: Icon(
                    Icons.settings,
                    shadows: [
                      Shadow(
                        color: Colors.black.withOpacity(0.6),
                        blurRadius: 4,
                        offset: Offset(1, 1),
                      ),
                    ],
                  ),
                  iconSize: 20,
                  color: GameVisuals.settingsIconColor,
                  tooltip: 'Settings',
                  onPressed: (showSettings || showLeaderboard)
                      ? null
                      : () {
                          MenuSound.play();
                          _openSettings();
                        },
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ),
            ),

          if (showUnlocks && showInitialOverlay) _buildUnlocksPage(isMobile),
          // Settings / Leaderboard modal (unified for scale animation)
          if (showSettings || showLeaderboard)
            Positioned.fill(
              child: _ScaleInOverlay(
                child: Container(
                  // No extra scrim: the home overlay underneath is already dimmed.
                  color: Colors.transparent,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (showSettings)
                        Positioned.fill(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: _closeSettings,
                          ),
                        ),
                      Center(
                        child: showSettings
                          ? KeyedSubtree(
                              key: const ValueKey<String>('settings'),
                              child: _settingsShell(
                                isMobile: isMobile,
                                wide: _settingsPane == _SettingsPane.gallery,
                                footer: GameVisuals.isTactile
                                    ? TactileSlabButton(
                                        key: ValueKey(
                                          _settingsPane == _SettingsPane.main
                                              ? 'tactile-settings-save'
                                              : 'tactile-settings-back',
                                        ),
                                        label: _settingsPane == _SettingsPane.main
                                            ? 'Save'
                                            : 'Back',
                                        onPressed: () {
                                          if (_settingsPane == _SettingsPane.main) {
                                            _closeSettings();
                                          } else {
                                            setState(() =>
                                                _settingsPane = _SettingsPane.main);
                                          }
                                        },
                                        color: _settingsPane == _SettingsPane.main
                                            ? TactilePalette.playSeafoam
                                            : TactilePalette.sky,
                                        textColor: TactilePalette.ink,
                                        height: 48,
                                        fontSize: 18,
                                        depth: 6,
                                        radius: 16,
                                        outline: 3,
                                        cssShine: true,
                                        width: 160,
                                      )
                                    : null,
                                child: Column(
                                mainAxisSize: _settingsPane == _SettingsPane.gallery
                                    ? MainAxisSize.max
                                    : MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                        Text(
                          switch (_settingsPane) {
                            _SettingsPane.main => 'Settings',
                            _SettingsPane.stats => 'Stats',
                            _SettingsPane.gallery =>
                              'Trial Gallery (${completedTrials.intersection(kTrialCompletionIds).length}/${kTrialCompletionIds.length})',
                          },
                          style: TextStyle(
                            fontFamily: GameVisuals.fontFamily,
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: GameVisuals.isTactile ? TactilePalette.ink : Colors.white,
                          ),
                        ),
                        const SizedBox(height: 16),
                        if (_settingsPane == _SettingsPane.stats) ..._buildSettingsStatsPane(),
                        if (_settingsPane == _SettingsPane.gallery)
                          Expanded(
                            child: _buildTrialGalleryPane(isMobile: isMobile),
                          ),
                        if (_settingsPane == _SettingsPane.main) ...[
                        if (GameVisuals.isTactile) ..._buildTactileSettingsControls() else ...[
                        const SizedBox(height: 16),
                        CheckboxListTile(
                          value: volumeEnabled,
                          onChanged: (v) {
                            setState(() {
                              volumeEnabled = v ?? true;
                              _applyVolumeSetting();
                              _saveVolumeSetting();
                            });
                          },
                          title: Text(
                            'Volume',
                            style: TextStyle(color: GameVisuals.isTactile ? TactilePalette.ink : Colors.white, fontFamily: GameVisuals.fontFamily),
                          ),
                          controlAffinity: ListTileControlAffinity.trailing,
                          activeColor: GameVisuals.isTactile ? TactilePalette.sky : Colors.blueAccent,
                        ),
                        const SizedBox(height: 8),
                        // Default Difficulty selection row
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Difficulty:',
                              style: TextStyle(
                                color: GameVisuals.isTactile ? TactilePalette.ink : Colors.white,
                                fontFamily: GameVisuals.fontFamily,
                                fontSize: 14,
                              ),
                            ),
                            Flexible(
                              child: Align(
                                alignment: Alignment.centerRight,
                                child: DropdownButton<int>(
                              value: defaultAiDifficulty,
                              dropdownColor: GameVisuals.isTactile ? TactilePalette.cream : Colors.grey[900],
                              underline: const SizedBox.shrink(),
                              items: [
                                DropdownMenuItem(
                                  value: 1,
                                  child: Text(
                                    'Dull',
                                    style: TextStyle(
                                      color: GameVisuals.isTactile ? TactilePalette.ink : Colors.white,
                                      fontFamily: GameVisuals.fontFamily,
                                    ),
                                  ),
                                ),
                                DropdownMenuItem(
                                  value: 2,
                                  child: Text(
                                    'Keen',
                                    style: TextStyle(
                                      color: GameVisuals.isTactile ? TactilePalette.ink : Colors.white,
                                      fontFamily: GameVisuals.fontFamily,
                                    ),
                                  ),
                                ),
                                DropdownMenuItem(
                                  value: 3,
                                  child: Text(
                                    'Sharp',
                                    style: TextStyle(
                                      color: GameVisuals.isTactile ? TactilePalette.ink : Colors.white,
                                      fontFamily: GameVisuals.fontFamily,
                                    ),
                                  ),
                                ),
                              ],
                              onChanged: (v) async {
                                if (v == null) return;
                                setState(() {
                                  defaultAiDifficulty = v;
                                  aiDifficulty = v; // Immediately reflect in selector
                                });
                                await _saveDefaultDifficulty();
                              },
                            ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Cardback:',
                              style: TextStyle(
                                color: GameVisuals.isTactile ? TactilePalette.ink : Colors.white,
                                fontFamily: GameVisuals.fontFamily,
                                fontSize: 14,
                              ),
                            ),
                            Flexible(
                              child: Align(
                                alignment: Alignment.centerRight,
                                child: DropdownButton<String>(
                              value: cardbackChoice,
                              dropdownColor: GameVisuals.isTactile ? TactilePalette.cream : Colors.grey[900],
                              underline: const SizedBox.shrink(),
                              selectedItemBuilder: (context) {
                                return [
                                  for (final option in kCardbackOptions)
                                    Align(
                                      alignment: Alignment.centerRight,
                                      child: Text(
                                        option.name,
                                        style: TextStyle(
                                          color: GameVisuals.isTactile ? TactilePalette.ink : Colors.white,
                                          fontFamily: GameVisuals.fontFamily,
                                        ),
                                      ),
                                    ),
                                ];
                              },
                              items: [
                                for (final option in kCardbackOptions)
                                  DropdownMenuItem(
                                    value: option.name,
                                    child: Align(
                                      alignment: Alignment.centerRight,
                                      child: !cardbackUnlocked(option.name)
                                          ? Row(
                                              mainAxisSize: MainAxisSize.min,
                                              mainAxisAlignment: MainAxisAlignment.end,
                                              children: [
                                                Text(
                                                  option.name,
                                                  style: TextStyle(
                                                    color: GameVisuals.isTactile ? TactilePalette.ink.withValues(alpha: 0.45) : Colors.grey,
                                                    fontFamily: GameVisuals.fontFamily,
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                                Icon(
                                                  Icons.lock,
                                                  size: 14,
                                                  color: GameVisuals.isTactile ? TactilePalette.ink.withValues(alpha: 0.45) : Colors.grey,
                                                ),
                                              ],
                                            )
                                          : Text(
                                              option.name,
                                              style: TextStyle(
                                                color: GameVisuals.isTactile ? TactilePalette.ink : Colors.white,
                                                fontFamily: GameVisuals.fontFamily,
                                              ),
                                            ),
                                    ),
                                  ),
                              ],
                              onChanged: (v) async {
                                if (v == null) return;
                                await _selectCardback(v);
                              },
                            ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          key: const ValueKey('classic-settings-stats'),
                          onPressed: () {
                            MenuSound.play();
                            setState(() => _settingsPane = _SettingsPane.stats);
                          },
                          child: Text(
                            'Stats',
                            style: TextStyle(
                              color: Colors.lightBlueAccent,
                              fontFamily: GameVisuals.fontFamily,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        TextButton(
                          key: const ValueKey('classic-settings-gallery'),
                          onPressed: () {
                            MenuSound.play();
                            setState(() => _settingsPane = _SettingsPane.gallery);
                          },
                          child: Text(
                            'Trial Gallery',
                            style: TextStyle(
                              color: Colors.purpleAccent,
                              fontFamily: GameVisuals.fontFamily,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        TextButton.icon(
                          onPressed: () async {
                            MenuSound.play();
                            _closeSettings();
                            try {
                              await launchUrl(
                                Uri.parse('https://anthonyraad.github.io/8XGuide/'),
                                mode: LaunchMode.externalApplication,
                                webOnlyWindowName: '_blank',
                              );
                            } catch (e) {}
                          },
                          label: Text(
                            'Player Guide',
                            style: TextStyle(
                              color: Colors.white70,
                              fontFamily: GameVisuals.fontFamily,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        TextButton(
                          onPressed: () async {
                            MenuSound.play();
                            await _openSetNameFromSettings();
                          },
                          child: Text(
                            'Set Name',
                            style: TextStyle(
                              color: Colors.white70,
                              fontFamily: GameVisuals.fontFamily,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        TextButton(
                          key: const ValueKey('classic-settings-leaderboard'),
                          onPressed: menuTap(_openLeaderboardFromSettings),
                          child: Text(
                            'Leaderboard',
                            style: TextStyle(
                              color: Colors.white54,
                              fontFamily: GameVisuals.fontFamily,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        ],
                        ],
                        if (!GameVisuals.isTactile) ...[
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (_settingsPane != _SettingsPane.main)
                                IconButton(
                                  onPressed: () {
                                    MenuSound.play();
                                    setState(() => _settingsPane = _SettingsPane.main);
                                  },
                                  icon: const Icon(Icons.arrow_back),
                                  color: Colors.white,
                                  tooltip: 'Back',
                                ),
                              IconButton(
                                onPressed: () {
                                  MenuSound.play();
                                  _closeSettings();
                                },
                                icon: const Icon(Icons.save),
                                color: Colors.white,
                                tooltip: 'Save',
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                )
                : KeyedSubtree(
                    key: const ValueKey<String>('leaderboard'),
                    child: _LeaderboardModal(
                      isMobile: isMobile,
                      initialEntries: _leaderboardEntries,
                      onClose: () => setState(() => showLeaderboard = false),
                      fetchLeaderboard: _fetchLeaderboard,
                      playerName: arcadePlayerNickname,
                    ),
                  ),
                      ),
                ],
              ),
              ),
            ),
            ),
            if (showInitialOverlay && !GameVisuals.isTactile)
              Positioned(
                top: isMobile ? 20 : 30,
                left: isMobile ? 15 : 30,
                child: AbsorbPointer(
                  absorbing: showSettings || showLeaderboard || showRoomSelection || isSearchingForGame,
                  child: AnimatedScale(
                    scale: (showRoomSelection || isSearchingForGame) ? 0.0 : 1.0,
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeIn,
                    alignment: Alignment.center,
                    child: Material(
                      color: Colors.transparent,
                      child: buildVersusButton(isMobile: isMobile),
                    ),
                  ),
                ),
              ),
            // Persistent Exit button (visible except when on initial overlay or tutorial)
if (!showInitialOverlay && !isTutorialActive)
  Positioned(
    // Same bottom inset as the win-streak widget so the corners stay level.
    bottom: isMobile ? 30 : 40,
    left: isMobile ? 14 : 30,
    child: GameVisuals.isTactile
        ? TactileIconSlab(
            key: const ValueKey('tactile-game-home'),
            glyph: TactileGlyphIcon.home,
            tooltip: 'Exit to Menu',
            size: 35.7,
            onPressed: _handleGlobalExit,
          )
        : IconButton(
      icon: Icon(
        Icons.home_filled,
        shadows: const [
          Shadow(
            color: Color.fromARGB(197, 8, 8, 8),
            blurRadius: 3,      // tight shadow
            offset: Offset(0, 1),
          ),
        ],
      ),
      iconSize: isMobile ? 23 : 27,
      color: const Color.fromARGB(220, 255, 255, 255),
      tooltip: 'Exit to Menu',
      onPressed: menuTap(_handleGlobalExit),
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(),
      splashRadius: isMobile ? 16 : 18,
    ),
  ),
            if ((gameMode == 'ai' || gameMode == 'human' || gameMode == 'trials') && !showInitialOverlay)
  Positioned(
    bottom: isMobile ? 30 : 40,
    right: isMobile ? 17 : 32,
    child: Material(
      color: Colors.transparent,
      child: buildWinStreak(isMobile: isMobile),
    ),
  ),
            Positioned(
              key: const ValueKey('game-modifier-row'),
              bottom: isShortScreen ? 30 : (isMobile ? 45 : 65),
              left: 0,
              right: 0,
              child: buildModifierCards(isMobile: isMobile, isSmallPhone: isSmallPhone),
            ),
            // After the board chrome so dismissing it does not remount the mod flip.
            if (_trialsBriefing && _trial != null && !showInitialOverlay)
              _buildTrialsBriefing(isMobile),
          ],
        ),
      ),
    );
  }

// Helper method to get display symbol for modifiers
  String _getModifierDisplaySymbol(String modifierKey) {
    switch (modifierKey) {
      case 'mulligan':
        return 'M';
      case '2x':
        return '2×';
      case '+3':
        return '+3';
      case '+5':
        return '+5';
      case '+1.5':
        return '+1.5';
      case '-3':
        return '-3';
      case '-1':
        return '-1';
      case '+1':
        return '+1';
      case '+11':
        return '+11';
      case 'draw1':
        return 'D';
      case '-0.5':
        return '-½';
      case 'rewind':
        return 'R';
      default:
        if (modifierKey.startsWith('+') || modifierKey.startsWith('-')) {
          return modifierKey;
        }
        return '?';
    }
  }

  Color _getModifierColor(
      String modifierType, bool used, bool isSelected, bool isDisabled) {
    if (used) return Colors.grey[800]!;
    if (isSelected) {
      return const Color.fromARGB(255, 255, 215, 0); // Gold when selected
    }
    if (isDisabled) return Colors.grey[600]!;

    // Unique colors for each modifier type
    switch (modifierType) {
      case 'mulligan':
        return const Color.fromARGB(255, 156, 39, 176); // Purple
      case '2x':
        return const Color.fromARGB(255, 239, 15, 255); // Red
      case '+3':
        return const Color.fromARGB(255, 76, 175, 80); // Green
      case '+5':
        return const Color.fromARGB(255, 34, 139, 34); // Dark green
      case '+1.5':
        return const Color.fromARGB(255, 76, 175, 80); // Medium green
      case '-3':
        return const Color.fromARGB(255, 121, 8, 0); // Orange
      case '+1':
        return const Color.fromARGB(255, 33, 150, 243); // Blue
      case '-1':
        return const Color.fromARGB(255, 24, 74, 8); // Amber
      case '+11':
        return const Color.fromARGB(255, 103, 58, 183); // Deep Purple
      case 'draw1':
        return const Color.fromARGB(255, 0, 150, 136); // Teal
      case '-0.5':
        return const Color.fromARGB(255, 121, 85, 72); // Brown
      case 'rewind':
        return const Color.fromARGB(255, 19, 73, 98); // Blue Grey
      default:
        return const Color.fromARGB(255, 77, 104, 255); // Default blue
    }
  }

  Widget _buildRuleItem(String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 4,
          height: 4,
          margin: const EdgeInsets.only(top: 8, right: 12),
          decoration: BoxDecoration(
            color: Colors.indigo.withOpacity(0.8),
            shape: BoxShape.circle,
          ),
        ),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              color: Colors.white.withOpacity(0.9),
              fontSize: 14,
              height: 1.4,
              fontFamily: GameVisuals.fontFamily,
            ),
          ),
        ),
      ],
    );
  }
}

Widget _buildRuleItemWithLink(String text, String url) {
  return Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Container(
        width: 4,
        height: 4,
        margin: const EdgeInsets.only(top: 8, right: 12),
        decoration: BoxDecoration(
          color: Colors.indigo.withOpacity(0.8),
          shape: BoxShape.circle,
        ),
      ),
      Expanded(
        child: GestureDetector(
          onTap: () async {
            MenuSound.play();
            final Uri uri = Uri.parse(url);
            try {
              await launchUrl(
                uri,
                mode: LaunchMode.externalApplication,
                webOnlyWindowName: '_blank',
              );
            } catch (e) {
            }
          },
          child: Text(
            text,
            style: TextStyle(
              color: const Color.fromARGB(255, 100, 181, 246),
              fontSize: 14,
              height: 1.4,
              fontFamily: GameVisuals.fontFamily,
              decoration: TextDecoration.underline,
            ),
          ),
        ),
      ),
    ],
  );
}

Widget _buildRuleItemWithAction(String text, VoidCallback onTap) {
  return Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Container(
        width: 4,
        height: 4,
        margin: const EdgeInsets.only(top: 8, right: 12),
        decoration: BoxDecoration(
          color: Colors.indigo.withOpacity(0.8),
          shape: BoxShape.circle,
        ),
      ),
      Expanded(
        child: GestureDetector(
          onTap: onTap,
          child: Text(
            text,
            style: TextStyle(
              color: const Color.fromARGB(255, 100, 181, 246),
              fontSize: 14,
              height: 1.4,
              fontFamily: GameVisuals.fontFamily,
              decoration: TextDecoration.underline,
            ),
          ),
        ),
      ),
    ],
  );
}

/// Displays a number with color oscillating between blueAccent and vibrant purple
/// only when the value is >= 8000; otherwise uses static blueAccent.
class _OscillatingHighScoreText extends StatefulWidget {
  final int value;
  final Color color;

  const _OscillatingHighScoreText({required this.value, this.color = Colors.blueAccent});

  @override
  State<_OscillatingHighScoreText> createState() => _OscillatingHighScoreTextState();
}

class _OscillatingHighScoreTextState extends State<_OscillatingHighScoreText>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<Color?> _colorAnimation;

  static const Color _vibrantPurple = Color(0xFFE040FB); // vibrant purple
  static const int _oscillateThreshold = 8000;

  bool get _shouldOscillate => widget.value >= _oscillateThreshold;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    _colorAnimation = ColorTween(
      begin: widget.color,
      end: _vibrantPurple,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
    if (_shouldOscillate) _controller.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(_OscillatingHighScoreText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value >= _oscillateThreshold != _shouldOscillate) {
      if (_shouldOscillate) {
        _controller.repeat(reverse: true);
      } else {
        _controller.stop();
        _controller.reset();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_shouldOscillate) {
      return Text(
        '${widget.value}',
        style: TextStyle(
          color: widget.color,
          fontFamily: GameVisuals.fontFamily,
          fontSize: 16,
          fontWeight: FontWeight.bold,
        ),
      );
    }
    return AnimatedBuilder(
      animation: _colorAnimation,
      builder: (context, child) {
        return Text(
          '${widget.value}',
          style: TextStyle(
            color: _colorAnimation.value ?? widget.color,
            fontFamily: GameVisuals.fontFamily,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        );
      },
    );
  }
}

class AnalogPaperTimer extends StatefulWidget {
  final int secondsLeft;
  final int totalSeconds;
  final double size;

  const AnalogPaperTimer({
    super.key,
    required this.secondsLeft,
    required this.totalSeconds,
    this.size = 90.0,
  });

  @override
  State<AnalogPaperTimer> createState() => _AnalogPaperTimerState();
}

class _AnalogPaperTimerState extends State<AnalogPaperTimer>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      duration: const Duration(milliseconds: 400),
      vsync: this,
    );
    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.08).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
    _updatePulseState();
  }

  @override
  void didUpdateWidget(AnalogPaperTimer oldWidget) {
    super.didUpdateWidget(oldWidget);
    _updatePulseState();
  }

  void _updatePulseState() {
    if (widget.secondsLeft <= 3 && widget.secondsLeft > 0) {
      if (!_pulseController.isAnimating) {
        _pulseController.repeat(reverse: true);
      }
    } else {
      if (_pulseController.isAnimating) {
        _pulseController.stop();
        _pulseController.reset();
      }
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool isUrgent = widget.secondsLeft <= 3 && widget.secondsLeft > 0;
    
    return AnimatedBuilder(
      animation: _pulseAnimation,
      builder: (context, child) {
        return Transform.scale(
          scale: isUrgent ? _pulseAnimation.value : 1.0,
          child: SizedBox(
            width: widget.size,
            height: widget.size,
            child: CustomPaint(
              size: Size(widget.size, widget.size),
              painter: _PaperTimerPainter(
                secondsLeft: widget.secondsLeft,
                totalSeconds: widget.totalSeconds,
                isUrgent: isUrgent,
              ),
              child: Center(
                child: AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 200),
                  style: TextStyle(
                    fontFamily: GameVisuals.fontFamily,
                    fontSize: widget.size * 0.30,
                    color: isUrgent 
                        ? const Color.fromARGB(255, 200, 60, 60)
                        : const Color.fromARGB(220, 60, 60, 63),
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.0,
                    shadows: [
                      Shadow(
                        blurRadius: isUrgent ? 8 : 2,
                        color: isUrgent 
                            ? const Color.fromARGB(100, 255, 80, 80)
                            : const Color.fromARGB(61, 90, 90, 90),
                        offset: const Offset(1, 1),
                      ),
                    ],
                  ),
                  child: Text(
                    '${widget.secondsLeft}',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class FloatingPrizeCard extends StatelessWidget {
  final Widget child;
  final int index;

  const FloatingPrizeCard({super.key, required this.child, this.index = 0});

  @override
  Widget build(BuildContext context) {
    // Floating animation removed - just return the child
    return child;
  }
}

// Animated prize card list that handles additions/removals with flair
class AnimatedPrizeCardRow extends StatelessWidget {
  final List<String> prizeCards;
  final bool isMobile;
  final bool isTablet;
  final bool isOpponent;
  final String? cardBackAsset;

  const AnimatedPrizeCardRow({
    super.key,
    required this.prizeCards,
    required this.isMobile,
    required this.isTablet,
    this.isOpponent = false,
    this.cardBackAsset,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(
        prizeCards.length,
        (index) => _AnimatedPrizeCardItem(
          key: ValueKey('prize_${isOpponent ? 'opp' : 'player'}_$index'),
          index: index,
          isMobile: isMobile,
          isTablet: isTablet,
          cardBackAsset: cardBackAsset,
        ),
      ),
    );
  }
}

class _AnimatedPrizeCardItem extends StatefulWidget {
  final int index;
  final bool isMobile;
  final bool isTablet;
  final String? cardBackAsset;

  const _AnimatedPrizeCardItem({
    super.key,
    required this.index,
    required this.isMobile,
    required this.isTablet,
    this.cardBackAsset,
  });

  @override
  State<_AnimatedPrizeCardItem> createState() => _AnimatedPrizeCardItemState();
}

class _AnimatedPrizeCardItemState extends State<_AnimatedPrizeCardItem>
    with SingleTickerProviderStateMixin {
  late AnimationController _entranceController;
  late Animation<double> _scaleAnimation;
  late Animation<double> _opacityAnimation;

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      duration: const Duration(milliseconds: 400),
      vsync: this,
    );

    _scaleAnimation = Tween<double>(begin: 0.5, end: 1.0).animate(
      CurvedAnimation(parent: _entranceController, curve: Curves.elasticOut),
    );

    _opacityAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.0, 0.5, curve: Curves.easeOut),
      ),
    );

    // Staggered entrance
    Future.delayed(Duration(milliseconds: widget.index * 80), () {
      if (mounted) {
        _entranceController.forward();
      }
    });
  }

  @override
  void dispose() {
    _entranceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _entranceController,
      builder: (context, child) {
        return Opacity(
          opacity: _opacityAnimation.value,
          child: Transform.scale(
            scale: _scaleAnimation.value,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: widget.isMobile ? 2.0 : 4.0,
              ),
              child: FloatingPrizeCard(
                index: widget.index,
                child: Container(
                  width: widget.isMobile ? 55 : (widget.isTablet ? 55 : 70),
                  height: widget.isMobile ? 77 : (widget.isTablet ? 77 : 98),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: GameVisuals.cardShadow,
                  ),
                  child: CardWidget(
                    isCardBack: true,
                    cardBackAsset: widget.cardBackAsset ?? CardWidget.defaultCardBackAsset,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class AnimatedModifierCard extends StatefulWidget {
  final String modifierType;
  final String tooltip;
  final bool used;
  final VoidCallback? onTap;
  final bool isMobile;
  final bool isSmallPhone;
  final bool isSelected;
  final Color? selectedBorderColor;
  final String? cardBackAsset;

  /// Position in the row, left to right. Staggers the opening flip.
  final int flipIndex;

  /// When false, show the face immediately (remounts must not re-play the deal flip).
  final bool playEntranceFlip;

  final VoidCallback? onEntranceFlipComplete;

  const AnimatedModifierCard({
    super.key,
    required this.modifierType,
    required this.tooltip,
    required this.used,
    this.onTap,
    required this.isMobile,
    this.isSmallPhone = false,
    this.isSelected = false,
    this.selectedBorderColor,
    this.cardBackAsset,
    this.flipIndex = 0,
    this.playEntranceFlip = true,
    this.onEntranceFlipComplete,
  });

  @override
  State<AnimatedModifierCard> createState() => _AnimatedModifierCardState();
}

class _AnimatedModifierCardState extends State<AnimatedModifierCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _flipAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 640),
      vsync: this,
    );
    // Half-turn Y flip (0→π), swap face at π/2 — no full 2π, no perspective slot.
    _flipAnimation = Tween<double>(begin: 0.0, end: pi).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
    if (!widget.playEntranceFlip) {
      _controller.value = 1.0;
      return;
    }
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        widget.onEntranceFlipComplete?.call();
      }
    });
    // Left-most card turns first; each one after follows a hair later.
    Future.delayed(Duration(milliseconds: 200 + widget.flipIndex * 70), () {
      if (mounted) _controller.forward();
    });
  }

  String _getModifierAssetPath(String modifier) {
    switch (modifier) {
      case 'rewind':
        return 'assets/images/rewindmod.png';
      case 'mulligan':
        return 'assets/images/mulliganmod.png';
      case 'draw1':
        return 'assets/images/draw1mod.png';
      case '-1':
        return 'assets/images/-1mod.png';
      case '-3':
        return 'assets/images/-3mod.png';
      case '-0.5':
        return 'assets/images/-halfmod.png';
      case '+1':
        return 'assets/images/+1mod.png';
      case '+1.5':
        return 'assets/images/+1halfmod.png';
      case '+3':
        return 'assets/images/+3mod.png';
      case '+5':
        return 'assets/images/+5mod.png';
      case '+11':
        return 'assets/images/+11mod.png';
      case '2x':
        return 'assets/images/2xmod.png';
      case 'upscale':
        return 'assets/images/upsizemod_icon.png';
      case 'downscale':
        return 'assets/images/downsizemod_icon.png';
      case '±0.5':
        return 'assets/images/-halfmod.png';
      case '±1':
        return 'assets/images/+1mod.png';
      case '±2':
        return 'assets/images/+3mod.png';
      default:
        return 'assets/images/rewindmod.png'; // fallback
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Steady state: no 3D transform (avoids residual Impeller matrix quirks).
    if (_controller.isCompleted) {
      return _buildModifierCard();
    }
    return AnimatedBuilder(
      animation: _flipAnimation,
      builder: (context, child) {
        final angle = _flipAnimation.value;
        final showBack = angle < pi / 2;
        final yAngle = showBack ? angle : pi - angle;
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()..rotateY(yAngle),
          child: showBack ? _buildBackCard() : _buildModifierCard(),
        );
      },
    );
  }

  Widget _buildBackCard() {
    final back = widget.cardBackAsset ?? CardWidget.defaultCardBackAsset;
    // Trial backs have no classic PNG — always paint the tactile gem.
    final Widget art = (GameVisuals.isTactile || !cardbackHasClassicPng(back))
        ? TactileCardBack(asset: back)
        : Image.asset(
            back,
            fit: BoxFit.cover,
            width: double.infinity,
            height: double.infinity,
          );
    return Tooltip(
      message: "Modifier Card",
      child: Container(
        width: widget.isSmallPhone ? 40 : (widget.isMobile ? 50 : 60),
        height: widget.isSmallPhone ? 56 : (widget.isMobile ? 70 : 84),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: GameVisuals.modifierDisabledBorder,
            width: 2,
          ),
          boxShadow: GameVisuals.cardShadow,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: art,
        ),
      ),
    );
  }

  Widget _buildModifierCard() {
    bool isDisabled = widget.onTap == null;

    Color borderColor = widget.used
        ? Colors.grey[600]!
        : (widget.isSelected
            ? (widget.selectedBorderColor ?? GameVisuals.modifierSelectedBorder)
            : (isDisabled
                ? GameVisuals.modifierDisabledBorder
                : GameVisuals.modifierBorder));

    // Raw image when active — do NOT use ColorFilter.mode(transparent, multiply) as a
    // "no-op": multiply×transparent is undefined; Impeller/Vulkan on some GPUs (e.g. Pixel 10)
    // can composite that as inverted or corrupted output. Only apply ColorFiltered when needed.
    Widget faceImage = Image.asset(
      _getModifierAssetPath(widget.modifierType),
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
    );
    if (widget.used) {
      faceImage = ColorFiltered(
        colorFilter: const ColorFilter.matrix([
          0.2126,
          0.7152,
          0.0722,
          0,
          0,
          0.2126,
          0.7152,
          0.0722,
          0,
          0,
          0.2126,
          0.7152,
          0.0722,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
        ]),
        child: faceImage,
      );
    } else if (isDisabled) {
      faceImage = ColorFiltered(
        colorFilter: ColorFilter.mode(
          Colors.grey.withOpacity(0.5),
          BlendMode.srcATop,
        ),
        child: faceImage,
      );
    }

    if (GameVisuals.isTactile || tactileUsesSizeModIcon(widget.modifierType)) {
      faceImage = TactileModifierFace(type: widget.modifierType, used: widget.used);
    }

    final card = Container(
      width: widget.isSmallPhone ? 40 : (widget.isMobile ? 50 : 60),
      height: widget.isSmallPhone ? 56 : (widget.isMobile ? 70 : 84),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: borderColor,
          width: widget.isSelected ? 3 : 2,
        ),
        boxShadow: GameVisuals.cardShadow,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: faceImage,
      ),
    );

    // Avoid Opacity+ColorFiltered on Impeller (log: SetInheritedOpacity / CanAcceptOpacity).
    // Full-strength modifier face: no Opacity widget.
    final Widget body = (!widget.used && !isDisabled)
        ? RepaintBoundary(child: card)
        : RepaintBoundary(
            child: Opacity(
              opacity: widget.used ? 0.3 : 0.6,
              child: card,
            ),
          );

    return Tooltip(
      message: widget.used ? '${widget.tooltip} (Used)' : widget.tooltip,
      child: GestureDetector(
        onTap: widget.onTap,
        child: body,
      ),
    );
  }
}

// Nickname entry dialog for arcade high score (dark bg, cyan borders, Balatro font)
class _NicknameEntryDialog extends StatefulWidget {
  final String initialNickname;
  final bool isEditing;
  final bool isMobile;

  const _NicknameEntryDialog({
    required this.initialNickname,
    required this.isEditing,
    required this.isMobile,
  });

  @override
  State<_NicknameEntryDialog> createState() => _NicknameEntryDialogState();
}

class _NicknameEntryDialogState extends State<_NicknameEntryDialog> {
  late TextEditingController _controller;
  static const _cyan = Color(0xFF00D9FF);

  /// Name rules, shared by both themes: A-Z, 0-9 and space, uppercased, 6 max.
  static final List<TextInputFormatter> _formatters = [
    FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9 ]')),
    TextInputFormatter.withFunction((old, new_) {
      final t = new_.text.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9 ]'), '');
      return TextEditingValue(
        text: t.substring(0, t.length.clamp(0, 6)),
        selection: TextSelection.collapsed(offset: t.length.clamp(0, 6)),
      );
    }),
  ];

  @override
  void initState() {
    super.initState();
    final init = widget.initialNickname.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9 ]'), '').substring(0, (widget.initialNickname.length).clamp(0, 6));
    _controller = TextEditingController(text: init);
    _controller.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final raw = _controller.text.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9 ]'), '');
    final text = raw.substring(0, raw.length.clamp(0, 6));
    final isValid = text.length >= 1 && text.length <= 6;

    if (GameVisuals.isTactile) {
      return TactileNameDialog(
        title: widget.isEditing ? 'Edit Name' : 'New High Score!',
        controller: _controller,
        inputFormatters: _formatters,
        isValid: isValid,
        onChanged: (_) => setState(() {}),
        onCancel: () => Navigator.of(context).pop(null),
        onOk: () => Navigator.of(context).pop(text.trim().isEmpty ? null : text.trim()),
      );
    }

    return Dialog(
      backgroundColor: Colors.transparent,
      child: Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Colors.grey[900],
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _cyan, width: 2),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.isEditing ? 'Edit Name' : 'New High Score!',
              style: const TextStyle(
                fontFamily: GameVisuals.fontFamily,
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: _cyan,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _controller,
              maxLength: 6,
              textCapitalization: TextCapitalization.characters,
              style: const TextStyle(
                fontFamily: GameVisuals.fontFamily,
                fontSize: 20,
                color: Colors.white,
              ),
              decoration: InputDecoration(
                hintText: 'Enter Name',
                hintStyle: TextStyle(color: Colors.grey[500], fontFamily: GameVisuals.fontFamily),
                counterText: '',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: _cyan),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: _cyan),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: _cyan, width: 2),
                ),
              ),
              inputFormatters: _formatters,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                TextButton(
                  onPressed: () {
                    MenuSound.play();
                    Navigator.of(context).pop(null);
                  },
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.white70,
                  ),
                  child: const Text('Cancel', style: TextStyle(fontFamily: GameVisuals.fontFamily)),
                ),
                const SizedBox(width: 16),
                ElevatedButton(
                  onPressed: isValid
                      ? () {
                          MenuSound.play();
                          Navigator.of(context).pop(text.trim().isEmpty ? null : text.trim());
                        }
                      : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _cyan,
                    foregroundColor: Colors.black,
                    disabledBackgroundColor: Colors.grey[700],
                  ),
                  child: const Text('OK', style: TextStyle(fontFamily: GameVisuals.fontFamily, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Shrinks the home difficulty slab when a match starts, and grows it back
/// on the way out. The state is kept (see its slot key) so the tween runs
/// instead of appearing already at the match size.
class _MatchDifficultyScale extends StatefulWidget {
  const _MatchDifficultyScale({required this.shrunk, required this.value, required this.onChanged});

  final bool shrunk;
  final int value;
  final ValueChanged<int> onChanged;

  @override
  State<_MatchDifficultyScale> createState() => _MatchDifficultyScaleState();
}

class _MatchDifficultyScaleState extends State<_MatchDifficultyScale> with SingleTickerProviderStateMixin {
  static const double _matchScale = 0.7;
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 120),
    value: widget.shrunk ? 1 : 0,
  );

  @override
  void didUpdateWidget(_MatchDifficultyScale oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.shrunk == oldWidget.shrunk) return;
    if (widget.shrunk) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = Curves.easeOutCubic.transform(_controller.value);
        return Material(
          color: Colors.transparent,
          child: TactileDifficultySlab(
            key: const ValueKey('tactile-home-difficulty'),
            value: widget.value,
            scale: 1 + (_matchScale - 1) * t,
            onChanged: widget.onChanged,
          ),
        );
      },
    );
  }
}

// Scale-in animation when settings/leaderboard overlay opens
class _ScaleInOverlay extends StatefulWidget {
  final Widget child;

  const _ScaleInOverlay({required this.child});

  @override
  State<_ScaleInOverlay> createState() => _ScaleInOverlayState();
}

class _ScaleInOverlayState extends State<_ScaleInOverlay>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 180),
      vsync: this,
    );
    _scale = Tween<double>(begin: 0.85, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOut),
    );
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(scale: _scale, child: widget.child);
  }
}

// Leaderboard modal overlay
class _LeaderboardModal extends StatefulWidget {
  final bool isMobile;
  final VoidCallback onClose;
  final Future<List<Map<String, dynamic>>> Function() fetchLeaderboard;
  final String? playerName;
  final List<Map<String, dynamic>>? initialEntries;

  const _LeaderboardModal({
    required this.isMobile,
    required this.onClose,
    required this.fetchLeaderboard,
    this.playerName,
    this.initialEntries,
  });

  @override
  State<_LeaderboardModal> createState() => _LeaderboardModalState();
}

class _LeaderboardModalState extends State<_LeaderboardModal> {
  late List<Map<String, dynamic>> _entries;
  late bool _loading;
  static const _cyan = Color(0xFF00D9FF);

  @override
  void initState() {
    super.initState();
    final initial = widget.initialEntries;
    if (initial != null) {
      _entries = initial;
      _loading = false;
    } else {
      _entries = [];
      _loading = true;
      _load();
    }
  }

  Future<void> _load() async {
    final entries = await widget.fetchLeaderboard();
    if (!mounted) return;
    setState(() {
      _entries = entries;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (GameVisuals.isTactile) {
      return TactileLeaderboardPanel(
        isMobile: widget.isMobile,
        entries: _entries,
        loading: _loading,
        playerName: widget.playerName,
        onClose: widget.onClose,
      );
    }
    final listMaxH = MediaQuery.of(context).size.height * 0.7 - 140;
    final Widget body;
    if (_loading) {
      body = const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: SizedBox(
            height: 36,
            width: 36,
            child: CircularProgressIndicator(color: _cyan),
          ),
        ),
      );
    } else if (_entries.isEmpty) {
      body = const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Text(
          'No scores yet',
          style: TextStyle(
            fontFamily: GameVisuals.fontFamily,
            fontSize: 16,
            color: Colors.white70,
          ),
        ),
      );
    } else {
      body = ConstrainedBox(
        constraints: BoxConstraints(maxHeight: listMaxH.clamp(120.0, double.infinity)),
        child: ListView.builder(
          shrinkWrap: true,
          itemCount: _entries.length,
          itemBuilder: (context, i) {
            final e = _entries[i];
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '#${i + 1}  ${e['playerName']}',
                    style: const TextStyle(
                      fontFamily: GameVisuals.fontFamily,
                      fontSize: 16,
                      color: Colors.white,
                    ),
                  ),
                  Text(
                    '${e['score']}',
                    style: const TextStyle(
                      fontFamily: GameVisuals.fontFamily,
                      fontSize: 16,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      );
    }
    return GestureDetector(
      onTap: () {},
      child: Container(
        color: Colors.transparent,
        child: Center(
          child: GestureDetector(
            onTap: () {},
            child: Container(
              width: widget.isMobile ? 320 : 420,
              constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.7),
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.grey[900],
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _cyan, width: 2),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'High Scores',
                    style: TextStyle(
                      fontFamily: GameVisuals.fontFamily,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: _cyan,
                    ),
                  ),
                  const SizedBox(height: 16),
                  body,
                  const SizedBox(height: 16),
                  TextButton(
                    onPressed: menuTap(widget.onClose),
                    style: TextButton.styleFrom(
                      foregroundColor: _cyan,
                    ),
                    child: const Text('Close', style: TextStyle(fontFamily: GameVisuals.fontFamily, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// Staggered game over overlay with smooth entrance animations
class _GameOverOverlay extends StatefulWidget {
  final String? winner;
  final bool isMobile;
  final bool waitingForRematch;
  final String gameMode;
  final VoidCallback onNextGame;
  final VoidCallback onLeaveRoom;
  final int arcadeScore;
  final int arcadeHighScore;
  final int arcadeHighestStreak;
  final int arcadeSurvivalTime;
  final int arcadeValidPlaysCount;

  const _GameOverOverlay({
    required this.winner,
    required this.isMobile,
    required this.waitingForRematch,
    required this.gameMode,
    required this.onNextGame,
    required this.onLeaveRoom,
    this.arcadeScore = 0,
    this.arcadeHighScore = 0,
    this.arcadeHighestStreak = 0,
    this.arcadeSurvivalTime = 0,
    this.arcadeValidPlaysCount = 0,
  });

  @override
  State<_GameOverOverlay> createState() => _GameOverOverlayState();
}

class _GameOverOverlayState extends State<_GameOverOverlay>
    with TickerProviderStateMixin {
  late AnimationController _backdropController;
  late AnimationController _iconController;
  late AnimationController _textController;
  late AnimationController _buttonController;

  late Animation<double> _backdropAnimation;
  late Animation<double> _iconScaleAnimation;
  late Animation<double> _iconOpacityAnimation;
  late Animation<Offset> _textSlideAnimation;
  late Animation<double> _textOpacityAnimation;
  late Animation<double> _buttonOpacityAnimation;
  late Animation<Offset> _buttonSlideAnimation;

  @override
  void initState() {
    super.initState();

    // Backdrop fade
    _backdropController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );
    _backdropAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _backdropController, curve: Curves.easeOut),
    );

    // Icon scale with subtle bounce
    _iconController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );
    _iconScaleAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _iconController, curve: Curves.elasticOut),
    );
    _iconOpacityAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _iconController,
        curve: const Interval(0.0, 0.3, curve: Curves.easeOut),
      ),
    );

    // Text slide up with fade
    _textController = AnimationController(
      duration: const Duration(milliseconds: 400),
      vsync: this,
    );
    _textSlideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.3),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _textController, curve: Curves.easeOutCubic));
    _textOpacityAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _textController, curve: Curves.easeOut),
    );

    // Button fade and slide
    _buttonController = AnimationController(
      duration: const Duration(milliseconds: 350),
      vsync: this,
    );
    _buttonOpacityAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _buttonController, curve: Curves.easeOut),
    );
    _buttonSlideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.2),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _buttonController, curve: Curves.easeOutCubic));

    // Start staggered animation sequence
    _startAnimationSequence();
  }

  void _startAnimationSequence() async {
    if (!mounted) return;
    _backdropController.forward();
    await Future.delayed(const Duration(milliseconds: 100));
    if (!mounted) return;
    _iconController.forward();
    await Future.delayed(const Duration(milliseconds: 200));
    if (!mounted) return;
    _textController.forward();
    await Future.delayed(const Duration(milliseconds: 150));
    if (!mounted) return;
    _buttonController.forward();
  }

  @override
  void dispose() {
    _backdropController.dispose();
    _iconController.dispose();
    _textController.dispose();
    _buttonController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Arcade mode has different game over display
    if (widget.gameMode == 'arcade') {
      return _buildArcadeGameOver();
    }
    
    final isWin = widget.winner == 'player';
    final accentColor = isWin ? GameVisuals.victoryAccent : GameVisuals.defeatAccent;

    return AnimatedBuilder(
      animation: Listenable.merge([
        _backdropAnimation,
        _iconScaleAnimation,
        _textSlideAnimation,
        _buttonOpacityAnimation,
      ]),
      builder: (context, child) {
        final result = Container(
          color: Colors.black.withOpacity(_backdropAnimation.value * GameVisuals.resultsBackdropOpacity),
          child: Stack(
            children: [
              if (GameVisuals.isTactile && isWin)
                const Positioned.fill(child: TactileConfetti()),
              Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Animated Icon
                    Opacity(
                      opacity: _iconOpacityAnimation.value,
                      child: Transform.scale(
                        scale: _iconScaleAnimation.value,
                        child: GameVisuals.isTactile
                            ? (isWin
                                ? const SizedBox(
                                    height: 120,
                                    child: AspectRatio(
                                      aspectRatio: kTactileGemWidgetAspect,
                                      child: TactilePixelGem(),
                                    ),
                                  )
                                : Icon(
                                    Icons.heart_broken,
                                    size: 110,
                                    color: accentColor,
                                    shadows: TactilePalette.outline(3, drop: 4),
                                  ))
                            : _LongPressGlowIcon(
                          icon: isWin ? Icons.diamond_sharp : Icons.heart_broken,
                          size: 120,
                          baseColor: accentColor,
                          baseBlurRadius: 16,
                          secondaryShadow: true,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    // Animated Text
                    SlideTransition(
                      position: _textSlideAnimation,
                      child: FadeTransition(
                        opacity: _textOpacityAnimation,
                        child: GameVisuals.isTactile
                            ? TactileResultBanner(
                                isWin: isWin,
                                fontSize: widget.isMobile ? 40 : 48,
                              )
                            : Text(
                          isWin ? 'Victory!' : 'Game Over!',
                          style: TextStyle(
                            color: accentColor,
                            fontFamily: GameVisuals.fontFamily,
                            fontSize: 48,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.5,
                            shadows: [
                              Shadow(blurRadius: 12, color: accentColor),
                            ],
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: widget.isMobile ? 16 : 32),
                    // Animated Button
                    SlideTransition(
                      position: _buttonSlideAnimation,
                      child: FadeTransition(
                        opacity: _buttonOpacityAnimation,
                        child: _AnimatedPressButton(
                          waitingForRematch: widget.waitingForRematch,
                          readyLabel: widget.gameMode == 'trials' ? 'Next' : 'Next Game',
                          onPressed: widget.waitingForRematch ? null : widget.onNextGame,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
        // Tactile: a Material ancestor (and a no-decoration text style) keeps
        // every label here free of Flutter's yellow missing-Material underline.
        return GameVisuals.isTactile
            ? Material(
                type: MaterialType.transparency,
                child: DefaultTextStyle.merge(
                  style: const TextStyle(decoration: TextDecoration.none),
                  child: result,
                ),
              )
            : result;
      },
    );
  }

  Widget _buildTactileArcadeGameOver() {
    final isNewHighScore = widget.arcadeScore >= widget.arcadeHighScore && widget.arcadeScore > 0;
    return AnimatedBuilder(
      animation: Listenable.merge([
        _backdropAnimation,
        _iconScaleAnimation,
        _textSlideAnimation,
        _buttonOpacityAnimation,
      ]),
      builder: (context, child) {
        return Material(
          type: MaterialType.transparency,
          child: DefaultTextStyle.merge(
            style: const TextStyle(decoration: TextDecoration.none),
            child: Container(
              color: Colors.black.withOpacity(_backdropAnimation.value * GameVisuals.resultsBackdropOpacity),
              child: Center(
                child: SingleChildScrollView(
                  child: Opacity(
                    opacity: _iconOpacityAnimation.value,
                    child: Transform.scale(
                      scale: _iconScaleAnimation.value,
                      child: TactileArcadeResult(
                        score: widget.arcadeScore,
                        highScore: widget.arcadeHighScore,
                        isNewHighScore: isNewHighScore,
                        time: widget.arcadeSurvivalTime,
                        streak: widget.arcadeHighestStreak,
                        plays: widget.arcadeValidPlaysCount,
                        fontSize: widget.isMobile ? 32 : 44,
                        onTryAgain: widget.onNextGame,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildArcadeGameOver() {
    if (GameVisuals.isTactile) return _buildTactileArcadeGameOver();
    final isNewHighScore = widget.arcadeScore >= widget.arcadeHighScore && widget.arcadeScore > 0;
    final accentColor = const Color(0xFF00D9FF);
    
    return AnimatedBuilder(
      animation: Listenable.merge([
        _backdropAnimation,
        _iconScaleAnimation,
        _textSlideAnimation,
        _buttonOpacityAnimation,
      ]),
      builder: (context, child) {
        return Container(
          // Match regular game over backdrop opacity to show playmat through
          color: Colors.black.withOpacity(_backdropAnimation.value * GameVisuals.resultsBackdropOpacity),
          child: Center(
            child: SingleChildScrollView(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Animated Icon
                  Opacity(
                    opacity: _iconOpacityAnimation.value,
                    child: Transform.scale(
                      scale: _iconScaleAnimation.value,
                      child: _LongPressGlowIcon(
                        icon: Icons.timer_off,
                        size: 100,
                        baseColor: accentColor,
                        baseBlurRadius: 16,
                        secondaryShadow: true,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  // Time's Up Text
                  SlideTransition(
                    position: _textSlideAnimation,
                    child: FadeTransition(
                      opacity: _textOpacityAnimation,
                      child: Text(
                        "Time's Up!",
                        style: TextStyle(
                          color: accentColor,
                          fontFamily: GameVisuals.fontFamily,
                          fontSize: widget.isMobile ? 36 : 48,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.5,
                          shadows: [
                            Shadow(blurRadius: 12, color: accentColor),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  // Stats container
                  FadeTransition(
                    opacity: _textOpacityAnimation,
                    child: Container(
                      padding: EdgeInsets.all(widget.isMobile ? 16 : 24),
                      margin: const EdgeInsets.symmetric(horizontal: 24),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.7),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: accentColor.withOpacity(0.5),
                          width: 2,
                        ),
                      ),
                      child: Column(
                        children: [
                          // Final Score
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${widget.arcadeScore}',
                                style: TextStyle(
                                  fontFamily: GameVisuals.fontFamily,
                                  color: accentColor,
                                  fontSize: widget.isMobile ? 32 : 40,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                          if (isNewHighScore)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                'NEW HIGH SCORE!',
                                style: TextStyle(
                                  fontFamily: GameVisuals.fontFamily,
                                  color: Colors.amber,
                                  fontSize: widget.isMobile ? 14 : 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          const SizedBox(height: 16),
                          // Stats row
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _buildArcadeStat('Time', '${widget.arcadeSurvivalTime}s'),
                              SizedBox(width: widget.isMobile ? 16 : 24),
                              _buildArcadeStat('Streak', '${widget.arcadeHighestStreak}'),
                              SizedBox(width: widget.isMobile ? 16 : 24),
                              _buildArcadeStat('Plays', '${widget.arcadeValidPlaysCount}'),
                            ],
                          ),
                          const SizedBox(height: 12),
                          // High score display
                          Text(
                            'High Score: ${widget.arcadeHighScore}',
                            style: TextStyle(
                              fontFamily: GameVisuals.fontFamily,
                              color: Colors.white54,
                              fontSize: widget.isMobile ? 12 : 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(height: widget.isMobile ? 20 : 32),
                  // Buttons
                  SlideTransition(
                    position: _buttonSlideAnimation,
                    child: FadeTransition(
                      opacity: _buttonOpacityAnimation,
                      child: Column(
                        children: [
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color.fromARGB(255, 255, 140, 0),
                              foregroundColor: Colors.white,
                              padding: EdgeInsets.symmetric(
                                horizontal: widget.isMobile ? 24 : 32,
                                vertical: widget.isMobile ? 12 : 16,
                              ),
                            ),
                            onPressed: menuTap(widget.onNextGame),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Try Again',
                                  style: TextStyle(
                                    fontFamily: GameVisuals.fontFamily,
                                    fontSize: widget.isMobile ? 16 : 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildArcadeStat(String label, String value) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontFamily: GameVisuals.fontFamily,
            color: Colors.white,
            fontSize: widget.isMobile ? 18 : 22,
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          label,
          style: TextStyle(
            fontFamily: GameVisuals.fontFamily,
            color: Colors.white54,
            fontSize: widget.isMobile ? 10 : 12,
          ),
        ),
      ],
    );
  }
}

// Animated press button with micro-interaction
class _AnimatedPressButton extends StatefulWidget {
  final bool waitingForRematch;
  final VoidCallback? onPressed;
  final String readyLabel;

  const _AnimatedPressButton({
    required this.waitingForRematch,
    this.onPressed,
    this.readyLabel = 'Next Game',
  });

  @override
  State<_AnimatedPressButton> createState() => _AnimatedPressButtonState();
}

class _AnimatedPressButtonState extends State<_AnimatedPressButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _pressController;
  late Animation<double> _scaleAnimation;
  bool _isPressed = false;

  @override
  void initState() {
    super.initState();
    _pressController = AnimationController(
      duration: const Duration(milliseconds: 100),
      vsync: this,
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.95).animate(
      CurvedAnimation(parent: _pressController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _pressController.dispose();
    super.dispose();
  }

  void _handleTapDown(TapDownDetails details) {
    if (widget.onPressed != null) {
      setState(() => _isPressed = true);
      _pressController.forward();
    }
  }

  void _handleTapUp(TapUpDetails details) {
    if (_isPressed) {
      _pressController.reverse();
      setState(() => _isPressed = false);
    }
  }

  void _handleTapCancel() {
    if (_isPressed) {
      _pressController.reverse();
      setState(() => _isPressed = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (GameVisuals.isTactile) {
      return TactileSlabButton(
        key: widget.readyLabel == 'Next' ? const ValueKey('trial-next') : null,
        label: widget.waitingForRematch ? 'Waiting for opponent...' : widget.readyLabel,
        onPressed: widget.onPressed,
        color: widget.waitingForRematch ? const Color(0xFFB9B3C6) : GameVisuals.primaryButton,
        width: widget.waitingForRematch ? 300 : 240,
        height: 60,
        fontSize: widget.waitingForRematch ? 18 : 24,
      );
    }
    return GestureDetector(
      onTapDown: _handleTapDown,
      onTapUp: _handleTapUp,
      onTapCancel: _handleTapCancel,
      child: AnimatedBuilder(
        animation: _scaleAnimation,
        builder: (context, child) {
          return Transform.scale(
            scale: _scaleAnimation.value,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: widget.waitingForRematch
                    ? Colors.grey[700]
                    : GameVisuals.primaryButton,
                foregroundColor: Colors.white,
                disabledBackgroundColor: const Color.fromARGB(240, 97, 97, 97),
                disabledForegroundColor: const Color.fromARGB(255, 230, 230, 230),
                padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                elevation: _isPressed ? 2 : 6,
              ),
              onPressed: menuTap(widget.onPressed),
              child: Text(
                widget.waitingForRematch ? 'Waiting for opponent...' : widget.readyLabel,
                style: const TextStyle(
                  fontFamily: GameVisuals.fontFamily,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

// Turn indicator with subtle pulsing glow
class _TurnIndicatorContainer extends StatefulWidget {
  final bool isPlayerTurn;
  final Widget child;

  const _TurnIndicatorContainer({
    required this.isPlayerTurn,
    required this.child,
  });

  @override
  State<_TurnIndicatorContainer> createState() => _TurnIndicatorContainerState();
}

class _TurnIndicatorContainerState extends State<_TurnIndicatorContainer>
    with SingleTickerProviderStateMixin {
  late AnimationController _glowController;
  late Animation<double> _glowAnimation;

  @override
  void initState() {
    super.initState();
    _glowController = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    );
    _glowAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _glowController, curve: Curves.easeInOut),
    );
    
    if (widget.isPlayerTurn) {
      _glowController.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(_TurnIndicatorContainer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isPlayerTurn && !oldWidget.isPlayerTurn) {
      // Just became player's turn - start glow
      _glowController.forward(from: 0.0);
      _glowController.repeat(reverse: true);
    } else if (!widget.isPlayerTurn && oldWidget.isPlayerTurn) {
      // No longer player's turn - fade out
      _glowController.stop();
      _glowController.reverse();
    }
  }

  @override
  void dispose() {
    _glowController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _glowAnimation,
      builder: (context, child) {
        final glowOpacity = widget.isPlayerTurn ? 0.04 + (_glowAnimation.value * 0.08) : 0.0;
        final blurRadius = widget.isPlayerTurn ? 16 + (_glowAnimation.value * 12) : 0.0;
        
        return Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            boxShadow: widget.isPlayerTurn
                ? [
                    BoxShadow(
                      color: const Color.fromARGB(255, 100, 180, 255)
                          .withOpacity(glowOpacity),
                      blurRadius: blurRadius,
                      spreadRadius: 2 + (_glowAnimation.value * 4),
                    ),
                  ]
                : null,
          ),
          child: widget.child,
        );
      },
    );
  }
}

// Animated play button with press effect
class _PlayButton extends StatefulWidget {
  final bool canPlay;
  final VoidCallback? onPressed;
  final bool isMobile;
  final bool isTablet;
  final bool isSmallPhone;

  const _PlayButton({
    required this.canPlay,
    this.onPressed,
    required this.isMobile,
    required this.isTablet,
    this.isSmallPhone = false,
  });

  @override
  State<_PlayButton> createState() => _PlayButtonState();
}

class _PlayButtonState extends State<_PlayButton>
    with TickerProviderStateMixin {
  late AnimationController _pressController;
  late AnimationController _entranceController;
  late Animation<double> _pressScaleAnimation;
  late Animation<double> _entranceScaleAnimation;
  bool _isPressed = false;

  @override
  void initState() {
    super.initState();
    // Press animation controller
    _pressController = AnimationController(
      duration: const Duration(milliseconds: 100),
      vsync: this,
    );
    _pressScaleAnimation = Tween<double>(begin: 1.0, end: 0.92).animate(
      CurvedAnimation(parent: _pressController, curve: Curves.easeInOut),
    );
    
    // Entrance animation controller - grows from nothing
    _entranceController = AnimationController(
      duration: const Duration(milliseconds: 180),
      vsync: this,
    );
    _entranceScaleAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _entranceController, curve: Curves.easeOutBack),
    );
    
    // Start entrance animation
    _entranceController.forward();
  }

  @override
  void dispose() {
    _pressController.dispose();
    _entranceController.dispose();
    super.dispose();
  }

  void _handleTapDown(TapDownDetails details) {
    if (widget.canPlay) {
      setState(() => _isPressed = true);
      _pressController.forward();
    }
  }

  void _handleTapUp(TapUpDetails details) {
    if (_isPressed) {
      _pressController.reverse();
      setState(() => _isPressed = false);
    }
  }

  void _handleTapCancel() {
    if (_isPressed) {
      _pressController.reverse();
      setState(() => _isPressed = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final double imageSize = widget.isSmallPhone ? 40 : (widget.isMobile ? 55 : (widget.isTablet ? 50 : 60));
    
    return AnimatedBuilder(
      animation: Listenable.merge([_pressController, _entranceController]),
      builder: (context, child) {
        return Transform.scale(
          scale: _entranceScaleAnimation.value * _pressScaleAnimation.value,
          child: GestureDetector(
            onTapDown: _handleTapDown,
            onTapUp: _handleTapUp,
            onTapCancel: _handleTapCancel,
            onTap: widget.canPlay ? widget.onPressed : null,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                // Same shadow style as field cards
                boxShadow: GameVisuals.isTactile ? const <BoxShadow>[] : [
                  BoxShadow(
                    color: Colors.black.withOpacity(_isPressed ? 0.25 : 0.4),
                    blurRadius: _isPressed ? 4 : 8,
                    offset: Offset(_isPressed ? 1 : 2, _isPressed ? 2 : 4),
                    spreadRadius: _isPressed ? 0 : 1,
                  ),
                ],
              ),
              child: Opacity(
                opacity: widget.canPlay ? 1.0 : 0.4,
                child: tactileOrAssetOp(
                  'assets/images/equal.png',
                  imageSize,
                  press: _isPressed ? 1 : 0,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

// Animated operator button (+/-) with grow-in effect
class _OperatorButton extends StatefulWidget {
  final String operator;
  final VoidCallback onTap;
  final void Function(DragStartDetails)? onVerticalDragStart;
  final void Function(DragUpdateDetails)? onVerticalDragUpdate;
  final Future<void> Function(DragEndDetails) onVerticalDragEnd;
  final bool isSwiping;
  final double swipeTiltAmount;
  final int swipeDirection;
  final String? swipeOperatorStartValue;
  final bool isMobile;
  final bool isTablet;
  final bool isSmallPhone;
  final double spacing;

  const _OperatorButton({
    super.key,
    required this.operator,
    required this.onTap,
    this.onVerticalDragStart,
    this.onVerticalDragUpdate,
    required this.onVerticalDragEnd,
    this.isSwiping = false,
    this.swipeTiltAmount = 0.0,
    this.swipeDirection = 1,
    this.swipeOperatorStartValue,
    required this.isMobile,
    required this.isTablet,
    required this.isSmallPhone,
    required this.spacing,
  });

  @override
  State<_OperatorButton> createState() => _OperatorButtonState();
}

class _OperatorButtonState extends State<_OperatorButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _entranceController;
  late Animation<double> _entranceScaleAnimation;

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      duration: const Duration(milliseconds: 180),
      vsync: this,
    );
    _entranceScaleAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _entranceController, curve: Curves.easeOutBack),
    );
    _entranceController.forward();
  }

  @override
  void dispose() {
    _entranceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final double imageSize = widget.isSmallPhone ? 40 : (widget.isMobile ? 55 : (widget.isTablet ? 50 : 60));
    
    return AnimatedBuilder(
      animation: _entranceController,
      builder: (context, child) {
        return Transform.scale(
          scale: _entranceScaleAnimation.value,
          child: GestureDetector(
            onTap: widget.onTap,
            onVerticalDragStart: widget.onVerticalDragStart,
            onVerticalDragUpdate: widget.onVerticalDragUpdate,
            onVerticalDragEnd: widget.onVerticalDragEnd,
            child: Transform.translate(
              offset: widget.isSwiping && widget.swipeTiltAmount > 0
                  ? Offset(0, -3 * widget.swipeTiltAmount * widget.swipeDirection)
                  : Offset.zero,
              child: Transform(
                alignment: Alignment.bottomCenter,
                transform: widget.isSwiping && widget.swipeTiltAmount > 0
                    ? (Matrix4.identity()
                      ..setEntry(3, 2, 0.001)
                      ..rotateX(-0.12 * widget.swipeTiltAmount * widget.swipeDirection))
                    : Matrix4.identity(),
                child: Container(
              margin: EdgeInsets.symmetric(horizontal: widget.spacing),
              padding: EdgeInsets.symmetric(
                horizontal: widget.isSmallPhone ? 4 : (widget.isMobile ? 6 : 8),
                vertical: widget.isSmallPhone ? 4 : (widget.isMobile ? 6 : 8),
              ),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                boxShadow: GameVisuals.cardShadow,
              ),
              child: (widget.isSwiping && widget.swipeDirection == -1 && widget.swipeTiltAmount > 0 && widget.swipeOperatorStartValue != null)
                  ? Stack(
                      alignment: Alignment.center,
                      children: [
                        Opacity(
                          opacity: 1 - widget.swipeTiltAmount,
                          child: tactileOrAssetOp(
                            widget.swipeOperatorStartValue == '+' ? 'assets/images/plus.png' : 'assets/images/minus.png',
                            imageSize,
                          ),
                        ),
                        Opacity(
                          opacity: widget.swipeTiltAmount,
                          child: tactileOrAssetOp(
                            widget.swipeOperatorStartValue == '+' ? 'assets/images/minus.png' : 'assets/images/plus.png',
                            imageSize,
                          ),
                        ),
                      ],
                    )
                  : tactileOrAssetOp(
                      widget.operator == '+' ? 'assets/images/plus.png' : 'assets/images/minus.png',
                      imageSize,
                    ),
            ),
            ),
          ),
        ),
        );
      },
    );
  }
}

// Searching animation for quick match
class _SearchingAnimation extends StatefulWidget {
  const _SearchingAnimation();

  @override
  State<_SearchingAnimation> createState() => _SearchingAnimationState();
}

class _SearchingAnimationState extends State<_SearchingAnimation>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _rotationAnimation;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 2000),
      vsync: this,
    )..repeat();

    _rotationAnimation = Tween<double>(begin: 0, end: 2 * pi).animate(
      CurvedAnimation(parent: _controller, curve: Curves.linear),
    );

    _pulseAnimation = Tween<double>(begin: 0.9, end: 1.1).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.5, curve: Curves.easeInOut),
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return SizedBox(
          width: 80,
          height: 80,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Outer rotating ring
              Transform.rotate(
                angle: _rotationAnimation.value,
                child: Container(
                  width: 70,
                  height: 70,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color.fromARGB(255, 0, 188, 212).withOpacity(0.3),
                      width: 3,
                    ),
                  ),
                  child: CustomPaint(
                    painter: _SearchArcPainter(
                      progress: _rotationAnimation.value / (2 * pi),
                    ),
                  ),
                ),
              ),
              // Center icon with pulse
              Transform.scale(
                scale: _pulseAnimation.value,
                child: const Icon(
                  Icons.flash_on,
                  size: 32,
                  color: Color.fromARGB(255, 0, 188, 212),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// Shine animation that plays when a prize card is won
class _PrizeWinShine extends StatefulWidget {
  final double width;
  final double height;

  const _PrizeWinShine({
    required this.width,
    required this.height,
  });

  @override
  State<_PrizeWinShine> createState() => _PrizeWinShineState();
}

class _PrizeWinShineState extends State<_PrizeWinShine>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _shinePosition;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 800), // Slightly slower for visibility
      vsync: this,
    );

    _shinePosition = Tween<double>(begin: -0.5, end: 1.5).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOut),
    );

    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            width: widget.width,
            height: widget.height,
            child: CustomPaint(
              painter: _ShinePainter(position: _shinePosition.value),
            ),
          ),
        );
      },
    );
  }
}

/// Completed gallery tile: press like a slab, then shrink the label out and
/// scale the win count in (tap again to flip back).
class _TrialGalleryRevealTile extends StatefulWidget {
  const _TrialGalleryRevealTile({
    super.key,
    required this.fill,
    required this.tactile,
    required this.label,
    required this.winsLabel,
    required this.labelStyle,
  });

  final Color fill;
  final bool tactile;
  final Widget label;
  final String winsLabel;
  final TextStyle labelStyle;

  @override
  State<_TrialGalleryRevealTile> createState() => _TrialGalleryRevealTileState();
}

class _TrialGalleryRevealTileState extends State<_TrialGalleryRevealTile>
    with TickerProviderStateMixin {
  static const _depth = 3.0;

  late final AnimationController _press = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
  );
  late final AnimationController _textScale = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 90),
    value: 1,
  );

  bool _showingWins = false;
  bool _busy = false;
  bool _down = false;

  @override
  void dispose() {
    _press.dispose();
    _textScale.dispose();
    super.dispose();
  }

  Future<void> _onTap() async {
    if (_busy) return;
    _busy = true;
    MenuSound.play();
    _press.forward(from: 0);
    try {
      await _textScale.animateTo(0, curve: Curves.easeIn);
      if (!mounted) return;
      setState(() => _showingWins = !_showingWins);
      await _textScale.animateTo(1, curve: Curves.easeOutBack);
    } finally {
      if (mounted) _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final wins = Text(
      widget.winsLabel,
      textAlign: TextAlign.center,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: widget.labelStyle.copyWith(fontSize: 12),
    );
    final face = AnimatedBuilder(
      animation: _textScale,
      builder: (context, _) {
        return Transform.scale(
          scale: _textScale.value.clamp(0.0, 1.2),
          child: _showingWins ? wins : widget.label,
        );
      },
    );

    if (!widget.tactile) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _onTap,
        child: AnimatedBuilder(
          animation: _press,
          builder: (context, child) {
            final pose = _press.isAnimating
                ? tactilePressPose(_press.value)
                : (sx: 1.0, sy: 1.0, press: _down ? 0.5 : 0.0, lift: 0.0);
            return Transform.translate(
              offset: Offset(0, -pose.lift),
              child: Transform(
                alignment: Alignment.center,
                transform: Matrix4.diagonal3Values(pose.sx, pose.sy, 1),
                child: child,
              ),
            );
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            decoration: BoxDecoration(
              color: widget.fill,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white24),
            ),
            child: Center(child: face),
          ),
        ),
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) => setState(() => _down = false),
      onTap: _onTap,
      child: AnimatedBuilder(
        animation: Listenable.merge([_press, _textScale]),
        builder: (context, _) {
          final pose = _press.isAnimating
              ? tactilePressPose(_press.value)
              : (sx: 1.0, sy: 1.0, press: _down ? 0.55 : 0.0, lift: 0.0);
          return Transform.translate(
            offset: Offset(0, -pose.lift),
            child: Transform(
              alignment: Alignment.bottomCenter,
              transform: Matrix4.diagonal3Values(pose.sx, pose.sy, 1),
              child: CustomPaint(
                painter: _TrialGalleryTilePainter(
                  fill: widget.fill,
                  depth: _depth,
                  press: pose.press,
                ),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    4,
                    5 + _depth * pose.press,
                    4,
                    5 + _depth * (1 - pose.press),
                  ),
                  child: Center(
                    child: Transform.scale(
                      scale: _textScale.value.clamp(0.0, 1.2),
                      child: _showingWins ? wins : widget.label,
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Glossed trial-gallery tile: same slab + cel bands as Unlocks faces.
class _TrialGalleryTilePainter extends CustomPainter {
  _TrialGalleryTilePainter({required this.fill, this.depth = 3, this.press = 0});

  final Color fill;
  final double depth;
  final double press;

  @override
  void paint(Canvas canvas, Size size) {
    TactilePalette.paintSlab(
      canvas,
      size,
      fill: fill,
      radius: 12,
      outline: 2.5,
      depth: depth,
      press: press,
      cssAngle: true,
    );
  }

  @override
  bool shouldRepaint(covariant _TrialGalleryTilePainter old) =>
      old.fill != fill || old.depth != depth || old.press != press;
}

class _ShinePainter extends CustomPainter {
  final double position;

  _ShinePainter({required this.position});

  @override
  void paint(Canvas canvas, Size size) {
    final shineWidth = size.width * 0.6; // Wider shine
    final shineCenter = size.width * position;

    final paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [
          Colors.transparent,
          Colors.white.withOpacity(0.1),
          Colors.white.withOpacity(0.8),  // Brighter
          Colors.yellow.withOpacity(0.6), // More golden
          Colors.white.withOpacity(0.8),  // Brighter
          Colors.white.withOpacity(0.1),
          Colors.transparent,
        ],
        stops: const [0.0, 0.15, 0.4, 0.5, 0.6, 0.85, 1.0],
      ).createShader(Rect.fromLTWH(
        shineCenter - shineWidth / 2,
        0,
        shineWidth,
        size.height,
      ));

    // Draw the shine as a rotated rectangle
    canvas.save();
    canvas.translate(shineCenter, size.height / 2);
    canvas.rotate(-0.3); // Slight angle for the shine
    canvas.drawRect(
      Rect.fromCenter(
        center: Offset.zero,
        width: shineWidth,
        height: size.height * 1.8, // Taller to cover full card
      ),
      paint,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ShinePainter oldDelegate) =>
      oldDelegate.position != position;
}

// Dark shine animation that plays when opponent wins a prize (doubles/halves successfully)
class _OpponentWinShine extends StatefulWidget {
  final double width;
  final double height;

  const _OpponentWinShine({
    required this.width,
    required this.height,
  });

  @override
  State<_OpponentWinShine> createState() => _OpponentWinShineState();
}

class _OpponentWinShineState extends State<_OpponentWinShine>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _shinePosition;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 675), // 10% faster than player shine
      vsync: this,
    );

    _shinePosition = Tween<double>(begin: -0.5, end: 1.5).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOut),
    );

    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            width: widget.width,
            height: widget.height,
            child: CustomPaint(
              painter: _OpponentShinePainter(position: _shinePosition.value),
            ),
          ),
        );
      },
    );
  }
}

class _OpponentShinePainter extends CustomPainter {
  final double position;

  _OpponentShinePainter({required this.position});

  @override
  void paint(Canvas canvas, Size size) {
    final shineWidth = size.width * 0.6;
    final shineCenter = size.width * position;

    final paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [
          Colors.transparent,
          Colors.grey.shade800.withOpacity(0.2),
          Colors.grey.shade600.withOpacity(0.7),
          Colors.grey.shade400.withOpacity(0.5), // Dark grey center
          Colors.grey.shade600.withOpacity(0.7),
          Colors.grey.shade800.withOpacity(0.2),
          Colors.transparent,
        ],
        stops: const [0.0, 0.15, 0.4, 0.5, 0.6, 0.85, 1.0],
      ).createShader(Rect.fromLTWH(
        shineCenter - shineWidth / 2,
        0,
        shineWidth,
        size.height,
      ));

    // Draw the shine as a rotated rectangle
    canvas.save();
    canvas.translate(shineCenter, size.height / 2);
    canvas.rotate(-0.3);
    canvas.drawRect(
      Rect.fromCenter(
        center: Offset.zero,
        width: shineWidth,
        height: size.height * 1.8,
      ),
      paint,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _OpponentShinePainter oldDelegate) =>
      oldDelegate.position != position;
}

class _SearchArcPainter extends CustomPainter {
  final double progress;

  _SearchArcPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color.fromARGB(255, 0, 188, 212)
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: size.width / 2 - 2,
    );

    // Draw arc that represents searching progress
    canvas.drawArc(rect, -pi / 2, pi * 0.7, false, paint);
  }

  @override
  bool shouldRepaint(covariant _SearchArcPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

// Pixelated 8-bit splash animation
class _CardSplashEffect extends StatefulWidget {
  final double width;
  final double height;

  const _CardSplashEffect({
    required this.width,
    required this.height,
  });

  @override
  State<_CardSplashEffect> createState() => _CardSplashEffectState();
}

class _CardSplashEffectState extends State<_CardSplashEffect>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;
  late Animation<double> _opacityAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 350),
      vsync: this,
    );

    _scaleAnimation = Tween<double>(begin: 0.3, end: 1.8).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOut),
    );

    _opacityAnimation = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.3, 1.0, curve: Curves.easeOut),
      ),
    );

    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Opacity(
          opacity: _opacityAnimation.value,
          child: CustomPaint(
            size: Size(widget.width * 2, widget.height * 2),
            painter: _PixelSplashPainter(
              progress: _scaleAnimation.value,
            ),
          ),
        );
      },
    );
  }
}

// Custom painter for pixelated 8-bit splash
class _PixelSplashPainter extends CustomPainter {
  final double progress;

  _PixelSplashPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final pixelSize = 8.0; // Size of each "pixel" block
    final maxRadius = size.width * 0.4 * progress;
    
    // Create pixelated rings
    final colors = [
      const Color.fromARGB(255, 255, 255, 255),
      const Color.fromARGB(255, 100, 180, 255),
      const Color.fromARGB(255, 64, 150, 255),
      const Color.fromARGB(255, 40, 120, 230),
    ];

    // Draw 4 expanding pixelated rings
    for (int ring = 0; ring < 4; ring++) {
      final ringRadius = maxRadius * (0.4 + ring * 0.2);
      final ringColor = colors[ring % colors.length];
      
      // Calculate number of pixels around the ring
      final circumference = 2 * pi * ringRadius;
      final pixelCount = (circumference / (pixelSize * 1.5)).floor();
      
      for (int i = 0; i < pixelCount; i++) {
        final angle = (i / pixelCount) * 2 * pi;
        final x = center.dx + ringRadius * cos(angle);
        final y = center.dy + ringRadius * sin(angle);
        
        // Add some randomness to make it more 8-bit style
        final offset = (i % 3 == 0) ? pixelSize * 0.3 : 0.0;
        
        final paint = Paint()
          ..color = ringColor.withOpacity(1.0 - progress * 0.5)
          ..style = PaintingStyle.fill;
        
        // Draw square "pixels"
        canvas.drawRect(
          Rect.fromCenter(
            center: Offset(x + offset, y),
            width: pixelSize,
            height: pixelSize,
          ),
          paint,
        );
      }
    }
    
    // Add central bright pixel cluster
    final centralPixels = [
      Offset(0, 0),
      Offset(-pixelSize, 0),
      Offset(pixelSize, 0),
      Offset(0, -pixelSize),
      Offset(0, pixelSize),
      Offset(-pixelSize, -pixelSize),
      Offset(pixelSize, -pixelSize),
      Offset(-pixelSize, pixelSize),
      Offset(pixelSize, pixelSize),
    ];
    
    final centralPaint = Paint()
      ..color = Colors.white.withOpacity((1.0 - progress) * 0.8)
      ..style = PaintingStyle.fill;
    
    for (var offset in centralPixels) {
      canvas.drawRect(
        Rect.fromCenter(
          center: center + offset,
          width: pixelSize,
          height: pixelSize,
        ),
        centralPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PixelSplashPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _PaperTimerPainter extends CustomPainter {
  final int secondsLeft;
  final int totalSeconds;
  final bool isUrgent;

  _PaperTimerPainter({
    required this.secondsLeft,
    required this.totalSeconds,
    this.isUrgent = false,
  });


  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = isUrgent 
          ? const Color.fromARGB(120, 200, 60, 60)
          : const Color.fromARGB(47, 67, 67, 71)
      ..strokeWidth = isUrgent ? 5 : 4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    double progress = (totalSeconds - secondsLeft) / totalSeconds;
    double sweepAngle = 2 * pi * progress;
    canvas.drawArc(
      Rect.fromCircle(
        center: size.center(Offset.zero),
        radius: size.width / 2 - 8,
      ),
      -pi / 2,
      sweepAngle,
      false,
      paint,
    );
  }


  @override
  bool shouldRepaint(covariant _PaperTimerPainter oldDelegate) => 
      oldDelegate.secondsLeft != secondsLeft || 
      oldDelegate.isUrgent != isUrgent;
}

// Generic icon that glows brighter when long-pressed
class _LongPressGlowIcon extends StatefulWidget {
  final IconData icon;
  final double size;
  final Color baseColor;
  final double baseBlurRadius;
  final bool secondaryShadow;
  final VoidCallback? onLongPress;

  const _LongPressGlowIcon({
    required this.icon,
    required this.size,
    required this.baseColor,
    this.baseBlurRadius = 12,
    this.secondaryShadow = false,
    this.onLongPress,
  });

  @override
  State<_LongPressGlowIcon> createState() => _LongPressGlowIconState();
}

class _LongPressGlowIconState extends State<_LongPressGlowIcon>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _luminosityAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 600),
      reverseDuration: const Duration(milliseconds: 220),
      vsync: this,
    );

    _luminosityAnimation = Tween<double>(begin: 0.0, end: 0.4).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onLongPressStart(LongPressStartDetails details) {
    _controller.forward();
    widget.onLongPress?.call();
  }

  void _onLongPressEnd(LongPressEndDetails details) {
    _controller.reverse();
  }

  Color _adjustLuminosity(Color color, double amount) {
    final hsl = HSLColor.fromColor(color);
    final newLightness = (hsl.lightness + amount).clamp(0.0, 1.0);
    return hsl.withLightness(newLightness).toColor();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onLongPressStart: _onLongPressStart,
      onLongPressEnd: _onLongPressEnd,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final glowColor = _adjustLuminosity(widget.baseColor, _luminosityAnimation.value);
          final List<Shadow> shadows = [
            Shadow(
              blurRadius: widget.baseBlurRadius + (_luminosityAnimation.value * 20),
              color: glowColor.withOpacity(0.8),
            ),
          ];
          if (widget.secondaryShadow) {
            shadows.add(Shadow(
              blurRadius: (widget.baseBlurRadius * 2) + (_luminosityAnimation.value * 30),
              color: glowColor.withOpacity(0.5),
            ));
          }
          return Icon(
            widget.icon,
            size: widget.size,
            color: glowColor,
            shadows: shadows,
          );
        },
      ),
    );
  }
}

// ==================== TUTORIAL OVERLAY WIDGET ====================

class _TutorialOverlay extends StatefulWidget {
  final TutorialStep step;
  final Rect? highlightRect;
  final VoidCallback onTapAnywhere;
  final VoidCallback onSkipTutorial;
  final bool isMobile;
  final bool showSkipButton;
  final bool isTransitioning;

  const _TutorialOverlay({
    required this.step,
    this.highlightRect,
    required this.onTapAnywhere,
    required this.onSkipTutorial,
    required this.isMobile,
    this.showSkipButton = true,
    this.isTransitioning = false,
  });

  @override
  State<_TutorialOverlay> createState() => _TutorialOverlayState();
}

class _TutorialOverlayState extends State<_TutorialOverlay> {
  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.of(context).size;

    final requiresGameInteraction =
        widget.step.requiredAction != RequiredAction.tapAnywhere &&
            widget.step.requiredAction != RequiredAction.triggerVictory;

    return Stack(
      children: [
        // Full-screen tap catcher for tap-to-advance steps. Instruction chrome
        // below uses IgnorePointer so taps on the bubble still advance.
        if (!requiresGameInteraction)
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                if (widget.step.requiredAction == RequiredAction.tapAnywhere ||
                    widget.step.requiredAction == RequiredAction.triggerVictory) {
                  widget.onTapAnywhere();
                }
              },
              child: CustomPaint(
                painter: _SpotlightPainter(
                  highlightRect: widget.highlightRect,
                  overlayColor: GameVisuals.isTactile ? TactilePalette.ink.withOpacity(0.72) : Colors.black.withOpacity(0.7),
                ),
              ),
            ),
          ),
        // Spotlight only (no hit target) when the player must use the cards.
        if (requiresGameInteraction && widget.highlightRect != null)
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _SpotlightPainter(
                  highlightRect: widget.highlightRect,
                  overlayColor: GameVisuals.isTactile ? TactilePalette.ink.withOpacity(0.72) : Colors.black.withOpacity(0.7),
                ),
              ),
            ),
          ),
        // Decorative chrome must not steal swipes/taps meant for the board or
        // the full-screen tap catcher underneath.
        IgnorePointer(
          child: Stack(
            children: [
              Positioned(
                top: widget.isMobile ? 8 : 12,
                left: 0,
                right: 0,
                child: Center(
                  child: RepaintBoundary(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Image.asset(
                          'assets/images/rust.gif',
                          width: widget.isMobile ? 108 : 132,
                          height: widget.isMobile ? 108 : 132,
                          fit: BoxFit.contain,
                        ),
                        Transform.translate(
                          offset: const Offset(0, -30),
                          child: Container(
                            constraints: BoxConstraints(maxWidth: screenSize.width * 0.85),
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: GameVisuals.tutorialBubbleFill,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: GameVisuals.tutorialBubbleBorder,
                                width: GameVisuals.isTactile ? 3 : 1,
                              ),
                              boxShadow: [
                                if (GameVisuals.isTactile)
                                  const BoxShadow(color: TactilePalette.ink, offset: Offset(0, 5))
                                else
                                  BoxShadow(
                                    color: GameVisuals.tutorialBubbleBorder.withOpacity(0.3),
                                    blurRadius: 12,
                                    spreadRadius: 2,
                                  ),
                              ],
                            ),
                            child: widget.isTransitioning
                                ? Text(
                                    widget.step.instructionText,
                                    style: TextStyle(
                                      fontFamily: GameVisuals.fontFamily,
                                      fontSize: widget.isMobile ? 14 : 16,
                                      color: GameVisuals.tutorialText,
                                      height: 1.4,
                                    ),
                                    textAlign: TextAlign.center,
                                  )
                                : _TypewriterText(
                                    key: ValueKey(widget.step.stepNumber),
                                    text: widget.step.instructionText,
                                    stepNumber: widget.step.stepNumber,
                                    style: TextStyle(
                                      fontFamily: GameVisuals.fontFamily,
                                      fontSize: widget.isMobile ? 14 : 16,
                                      color: GameVisuals.tutorialText,
                                      height: 1.4,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: widget.isMobile ? 16 : 24,
                left: 0,
                right: 0,
                child: Center(
                  child: Text(
                    '${widget.step.stepNumber} / ${tutorialSteps.length}',
                    style: TextStyle(
                      fontFamily: GameVisuals.fontFamily,
                      fontSize: 12,
                      color: GameVisuals.isTactile ? TactilePalette.cream : const Color.fromARGB(96, 0, 0, 0),
                      shadows: GameVisuals.isTactile ? TactilePalette.outline(1.5) : null,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        // Subtle fast-forward: skips the whole tutorial to the main menu.
        Positioned(
          bottom: widget.isMobile ? 4 : 12,
          right: widget.isMobile ? 4 : 12,
          child: SafeArea(
            child: Semantics(
              button: true,
              label: 'Skip tutorial',
              child: GestureDetector(
                key: const ValueKey('tutorial-fast-forward'),
                behavior: HitTestBehavior.opaque,
                onTap: menuTap(widget.onSkipTutorial),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: CustomPaint(
                    size: widget.isMobile ? const Size(18, 13.5) : const Size(21, 15),
                    painter: _FastForwardPainter(tactile: GameVisuals.isTactile),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (widget.showSkipButton)
          Positioned(
            top: widget.isMobile ? 8 : 12,
            right: widget.isMobile ? 8 : 12,
            child: SafeArea(
              child: TextButton(
                onPressed: menuTap(widget.onSkipTutorial),
                style: TextButton.styleFrom(
                  backgroundColor: GameVisuals.isTactile ? TactilePalette.cream : Colors.black38,
                  side: GameVisuals.isTactile ? const BorderSide(color: TactilePalette.ink, width: 3) : null,
                  padding: const EdgeInsets.all(8),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: Icon(Icons.skip_next, color: GameVisuals.isTactile ? TactilePalette.ink : const Color.fromARGB(125, 255, 255, 255), size: 20),
              ),
            ),
          ),
      ],
    );
  }
}

/// Fast-forward glyph drawn by hand (two chevron triangles) so it never
/// depends on the icon font. Cream with an ink outline in Tactile, white with a
/// soft shadow otherwise, like the tutorial step counter.
class _FastForwardPainter extends CustomPainter {
  final bool tactile;

  _FastForwardPainter({required this.tactile});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final tri = w * 0.46;
    final path = Path();
    for (final x in [0.0, w - tri]) {
      path
        ..moveTo(x, 0)
        ..lineTo(x + tri, h / 2)
        ..lineTo(x, h)
        ..close();
    }
    if (tactile) {
      canvas.drawPath(
        path,
        Paint()
          ..color = TactilePalette.ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.5
          ..strokeJoin = StrokeJoin.round,
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = TactilePalette.cream
          ..style = PaintingStyle.fill,
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = TactilePalette.cream
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..strokeJoin = StrokeJoin.round,
      );
    } else {
      canvas.drawPath(
        path.shift(const Offset(1, 1.5)),
        Paint()
          ..color = Colors.black54
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
      );
      canvas.drawPath(path, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(covariant _FastForwardPainter old) => old.tactile != tactile;
}

class _SpotlightPainter extends CustomPainter {
  final Rect? highlightRect;
  final Color overlayColor;

  _SpotlightPainter({
    this.highlightRect,
    required this.overlayColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = overlayColor;

    if (highlightRect != null) {
      final path = Path()
        ..addRect(Rect.fromLTWH(0, 0, size.width, size.height))
        ..addRRect(RRect.fromRectAndRadius(
          highlightRect!.inflate(4),
          const Radius.circular(12),
        ))
        ..fillType = PathFillType.evenOdd;

      canvas.drawPath(path, paint);
    } else {
      canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SpotlightPainter oldDelegate) {
    return highlightRect != oldDelegate.highlightRect ||
        overlayColor != oldDelegate.overlayColor;
  }
}

/// A text widget that animates like it's being quickly typed out
class _TypewriterText extends StatefulWidget {
  final String text;
  final TextStyle? style;
  final TextAlign textAlign;
  final Duration characterDuration;
  final int? stepNumber;

  const _TypewriterText({
    super.key,
    required this.text,
    this.style,
    this.textAlign = TextAlign.left,
    this.characterDuration = const Duration(milliseconds: 25),
    this.stepNumber,
  });

  @override
  State<_TypewriterText> createState() => _TypewriterTextState();
}

class _TypewriterTextState extends State<_TypewriterText>
    with TickerProviderStateMixin {
  late AnimationController _controller;
  late AnimationController _colorController;
  late Animation<Color?> _colorAnimation;
  String _displayedText = '';
  int _currentIndex = 0;
  bool _step4PulseTriggered = false;
  AnimationController? _step4PulseController;
  Animation<Color?>? _step4PulseAnimation;

  static const Color _vibrantPurple = Color(0xFFE040FB);
  static const Color _step4LightBlue = Color(0xFF64B6FF);
  static const String _step4Phrase = 'Swipe up on the 10.';

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.characterDuration,
    );
    _colorController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
    _colorAnimation = ColorTween(
      begin: Colors.blueAccent,
      end: _vibrantPurple,
    ).animate(CurvedAnimation(parent: _colorController, curve: Curves.easeInOut));
    if (widget.stepNumber == 4) {
      _step4PulseController = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 165),
      );
      _step4PulseAnimation = ColorTween(
        begin: GameVisuals.isTactile ? TactilePalette.ink : Colors.white,
        end: GameVisuals.isTactile ? TactilePalette.hintBlue : _step4LightBlue,
      ).animate(CurvedAnimation(parent: _step4PulseController!, curve: Curves.easeInOut));
    }
    _startTyping();
  }

  @override
  void didUpdateWidget(_TypewriterText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      _currentIndex = 0;
      _displayedText = '';
      _step4PulseTriggered = false;
      _startTyping();
    }
  }

  void _startTyping() {
    if (_currentIndex < widget.text.length) {
      Future.delayed(widget.characterDuration, () {
        if (mounted && _currentIndex < widget.text.length) {
          setState(() {
            _currentIndex++;
            _displayedText = widget.text.substring(0, _currentIndex);
            if (widget.stepNumber == 4 &&
                !_step4PulseTriggered &&
                _displayedText.contains(_step4Phrase) &&
                _step4PulseController != null) {
              _step4PulseTriggered = true;
              _step4PulseController!.forward().then((_) {
                if (mounted) _step4PulseController!.reverse();
              });
            }
          });
          _startTyping();
        }
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _colorController.dispose();
    _step4PulseController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final baseStyle = widget.style ?? const TextStyle();
    final int ix = widget.text.indexOf('8X');
    if (_displayedText.isEmpty) {
      return Text('', style: baseStyle, textAlign: widget.textAlign);
    }
    final int ixTap = widget.text.indexOf('(tap to continue)');
    const String tapPhrase = '(tap to continue)';
    const Color tapToContinueGrey = Color(0xFFB0B0B0);
    final int ixStep4 = widget.text.indexOf(_step4Phrase);

    List<TextSpan> buildSpans(Color oscillatingColor, {Color? step4PulseColor}) {
      List<TextSpan> spans = [];
      int pos = 0;
      while (pos < _displayedText.length) {
        if (ix >= 0 && pos <= ix && ix + 2 <= _displayedText.length) {
          if (pos < ix) spans.add(TextSpan(text: _displayedText.substring(pos, ix), style: baseStyle));
          spans.add(TextSpan(
            text: _displayedText.substring(ix, ix + 2),
            style: baseStyle.copyWith(color: oscillatingColor, fontWeight: FontWeight.bold),
          ));
          pos = ix + 2;
          continue;
        }
        if (ixTap >= 0 && pos <= ixTap && ixTap < _displayedText.length) {
          final tapEnd = (ixTap + tapPhrase.length).clamp(0, _displayedText.length);
          if (pos < ixTap) spans.add(TextSpan(text: _displayedText.substring(pos, ixTap), style: baseStyle));
          spans.add(TextSpan(
            text: _displayedText.substring(ixTap, tapEnd),
            style: baseStyle.copyWith(color: tapToContinueGrey),
          ));
          pos = tapEnd;
          continue;
        }
        if (widget.stepNumber == 4 &&
            ixStep4 >= 0 &&
            pos <= ixStep4 &&
            ixStep4 < _displayedText.length &&
            step4PulseColor != null) {
          final step4End = (ixStep4 + _step4Phrase.length).clamp(0, _displayedText.length);
          if (pos < ixStep4) spans.add(TextSpan(text: _displayedText.substring(pos, ixStep4), style: baseStyle));
          spans.add(TextSpan(
            text: _displayedText.substring(ixStep4, step4End),
            style: baseStyle.copyWith(color: step4PulseColor),
          ));
          pos = step4End;
          continue;
        }
        spans.add(TextSpan(text: _displayedText.substring(pos), style: baseStyle));
        break;
      }
      return spans;
    }

    final hasStep4Phrase = widget.stepNumber == 4 && ixStep4 >= 0 && _displayedText.contains(_step4Phrase);
    final needsStep4Builder = hasStep4Phrase && _step4PulseAnimation != null;

    if (ix < 0 && ixTap < 0 && !needsStep4Builder) {
      return Text(_displayedText, style: baseStyle, textAlign: widget.textAlign);
    }
    if (ix < 0 && !needsStep4Builder) {
      return Text.rich(
        TextSpan(children: buildSpans(Colors.blueAccent)),
        textAlign: widget.textAlign,
      );
    }
    if (needsStep4Builder) {
      return AnimatedBuilder(
        animation: _step4PulseAnimation!,
        builder: (context, child) {
          final step4Color = _step4PulseAnimation!.value ??
              (GameVisuals.isTactile ? TactilePalette.ink : Colors.white);
          final oscillatingColor = ix >= 0 ? (_colorAnimation.value ?? Colors.blueAccent) : Colors.blueAccent;
          final spans = buildSpans(oscillatingColor, step4PulseColor: step4Color);
          if (spans.isEmpty) {
            return Text(_displayedText, style: baseStyle, textAlign: widget.textAlign);
          }
          return Text.rich(
            TextSpan(children: spans),
            textAlign: widget.textAlign,
          );
        },
      );
    }
    return AnimatedBuilder(
      animation: _colorAnimation,
      builder: (context, child) {
        final oscillatingColor = _colorAnimation.value ?? Colors.blueAccent;
        final spans = buildSpans(oscillatingColor);
        if (spans.isEmpty) {
          return Text(_displayedText, style: baseStyle, textAlign: widget.textAlign);
        }
        return Text.rich(
          TextSpan(children: spans),
          textAlign: widget.textAlign,
        );
      },
    );
  }
}

// Arcade Score Display Widget
class _ArcadeScoreDisplay extends StatefulWidget {
  final int score;
  final int streak;
  final bool isMobile;

  const _ArcadeScoreDisplay({
    required this.score,
    required this.streak,
    required this.isMobile,
  });

  @override
  State<_ArcadeScoreDisplay> createState() => _ArcadeScoreDisplayState();
}

class _ArcadeScoreDisplayState extends State<_ArcadeScoreDisplay>
    with SingleTickerProviderStateMixin {
  late AnimationController _colorPulseController;
  late Animation<Color?> _colorPulseAnimation;

  static const Color _originalColor = Color(0xFF00D9FF);
  static const Color _lightPurple = Color(0xFFE040FB);

  @override
  void initState() {
    super.initState();
    _colorPulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
    _colorPulseAnimation = ColorTween(
      begin: _originalColor,
      end: _lightPurple,
    ).animate(CurvedAnimation(parent: _colorPulseController, curve: Curves.easeInOut));
  }

  @override
  void didUpdateWidget(_ArcadeScoreDisplay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.score < widget.score) {
      _colorPulseController.forward().then((_) {
        if (mounted) _colorPulseController.reverse();
      });
    }
  }

  @override
  void dispose() {
    _colorPulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: widget.isMobile ? 16 : 24,
        vertical: widget.isMobile ? 8 : 12,
      ),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.6),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFF00D9FF).withOpacity(0.5),
          width: 2,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF00D9FF).withOpacity(0.3),
            blurRadius: 12,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Score
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TweenAnimationBuilder<double>(
                key: ValueKey(widget.score),
                tween: Tween(begin: 0.9, end: 1.0),
                duration: const Duration(milliseconds: 200),
                curve: Curves.elasticOut,
                builder: (context, scale, child) {
                  return Transform.scale(scale: scale, child: child);
                },
                child: AnimatedBuilder(
                  animation: _colorPulseAnimation,
                  builder: (context, child) {
                    return Text(
                      '${widget.score}',
                      style: TextStyle(
                        fontFamily: GameVisuals.fontFamily,
                        color: _colorPulseAnimation.value ?? _originalColor,
                        fontSize: widget.isMobile ? 24 : 28,
                        fontWeight: FontWeight.bold,
                        shadows: [
                          Shadow(
                            color: (_colorPulseAnimation.value ?? _originalColor).withOpacity(0.5),
                            blurRadius: 8,
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
          // Streak indicator (only show if streak > 0)
          if (widget.streak > 0)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.content_cut_sharp,
                    color: const Color.fromARGB(246, 207, 226, 226),
                    size: 15,
                    shadows: [
                      Shadow(
                        color: Colors.black.withOpacity(0.6),
                        blurRadius: 4,
                        offset: const Offset(1, 1),
                      ),
                    ],
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'x${widget.streak}',
                    style: TextStyle(
                      fontFamily: GameVisuals.fontFamily,
                      color: Colors.orangeAccent,
                      fontSize: widget.isMobile ? 14 : 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// The +, - and = tiles: the classic PNG, or the Tactile slab with a pixel symbol.
Widget tactileOrAssetOp(String asset, double size, {double press = 0}) {
  if (GameVisuals.isTactile) {
    final symbol = asset.contains('plus') ? '+' : (asset.contains('minus') ? '-' : '=');
    return TactileSymbolTile(symbol: symbol, size: size, press: press);
  }
  return Image.asset(
    asset,
    width: size,
    height: size,
    fit: BoxFit.contain,
  );
}
