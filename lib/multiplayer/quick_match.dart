/// Quick-play matchmaking helpers shared by the game screen.
///
/// Mirrors the Irodoku / Graffiti approach: scan recent quick-match lobbies,
/// re-read each candidate, seat with a direct player write. Timestamps use the
/// RTDB server offset so phone / emulator / browser clocks cannot reject each
/// other.
///
/// The scan is filtered in memory from the query snapshot first, so only real
/// open lobbies (usually none, sometimes one) are re-read from the server.
/// Re-reading every scanned room one by one made each search attempt take
/// about 9 seconds against the shared RTDB, and nobody hosted a lobby for
/// about a minute.
class QuickMatchRules {
  QuickMatchRules._();

  /// Same scan window Irodoku uses (`maxQuickMatchScan`).
  static const int scanLimit = 120;

  /// Soft TTL so months-old abandoned `waiting` rooms are skipped. Irodoku has
  /// no age filter; we keep a generous one because this RTDB is shared with
  /// old 8X lobbies that never cleaned up.
  static const int lobbyTtlMs = 10 * 60 * 1000;

  /// Search passes before hosting. Each pass is one query plus re-reads of
  /// the few open lobbies it finds, so this stays well under a few seconds.
  static const int searchAttempts = 3;

  /// While hosting, how often to look for an older lobby to merge into, and
  /// for how long. Two players who host at the same moment still meet.
  static const Duration mergePollInterval = Duration(milliseconds: 1500);
  static const int mergePolls = 40;

  static int nowMs(int serverTimeOffsetMs) =>
      DateTime.now().millisecondsSinceEpoch + serverTimeOffsetMs;

  /// Lower bound for the server-side `createdAt` range query. Twice the TTL
  /// so a device whose clock (or offset) is a few minutes off still sees live
  /// lobbies; [isFreshLobby] makes the exact call afterwards.
  static int recentWindowStart(int now) => now - 2 * lobbyTtlMs;

  /// True when [createdAt] is recent enough to be a live lobby.
  ///
  /// [now] must already include the server time offset. A missing timestamp is
  /// treated as joinable (Irodoku never age-filters). Mild clock noise after
  /// offset sync is allowed; only absurd future values are rejected.
  static bool isFreshLobby(num? createdAt, int now, {int ttlMs = lobbyTtlMs}) {
    if (createdAt == null) return true;
    final age = now - createdAt.toInt();
    if (age > ttlMs) return false;
    if (age < -ttlMs) return false;
    return true;
  }

  /// Sort key: newest first (descending createdAt).
  static int createdAtOf(dynamic value) {
    if (value is! Map) return 0;
    final raw = value['createdAt'];
    return raw is num ? raw.toInt() : 0;
  }

  /// A quick-match room still in `waiting`, with exactly one seated player who
  /// is not [selfPlayerId], created within the TTL.
  static bool isOpenLobby(dynamic room, {required int now, String? selfPlayerId}) {
    if (room is! Map) return false;
    if (room['isQuickMatch'] != true) return false;
    if (room['gameState']?.toString() != 'waiting') return false;
    final players = room['players'];
    if (players is! Map || players.length != 1) return false;
    if (selfPlayerId != null && players.containsKey(selfPlayerId)) return false;
    final createdAt = room['createdAt'];
    return isFreshLobby(createdAt is num ? createdAt : null, now);
  }

  /// Codes of the open lobbies in a `rooms` snapshot, newest first (or oldest
  /// first when [oldestFirst]), skipping [excludeCode] (our own lobby).
  static List<String> openLobbyCodes(
    Map<dynamic, dynamic> rooms, {
    required int now,
    String? selfPlayerId,
    String? excludeCode,
    bool oldestFirst = false,
  }) {
    final open = rooms.entries
        .where((e) => e.key.toString() != excludeCode)
        .where((e) => isOpenLobby(e.value, now: now, selfPlayerId: selfPlayerId))
        .toList()
      ..sort((a, b) {
        final byAge = createdAtOf(b.value).compareTo(createdAtOf(a.value));
        return byAge != 0 ? byAge : a.key.toString().compareTo(b.key.toString());
      });
    final codes = open.map((e) => e.key.toString()).toList();
    return oldestFirst ? codes.reversed.toList() : codes;
  }

  /// Whether a hosting player should leave [mine] for [theirs]: the newer
  /// lobby always yields to the older one (room code breaks a tie), so two
  /// simultaneous hosts end up in one room instead of both yielding.
  static bool shouldYieldTo({
    required String mine,
    required int myCreatedAt,
    required String theirs,
    required int theirCreatedAt,
  }) {
    if (theirs == mine) return false;
    if (theirCreatedAt != myCreatedAt) return theirCreatedAt < myCreatedAt;
    return theirs.compareTo(mine) < 0;
  }
}
