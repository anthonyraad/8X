/// Quick-play matchmaking helpers shared by the game screen.
///
/// Mirrors the Irodoku / Graffiti approach: scan recent quick-match lobbies,
/// re-read each candidate, seat with a direct player write. Timestamps use the
/// RTDB server offset so phone / emulator / browser clocks cannot reject each
/// other.
class QuickMatchRules {
  QuickMatchRules._();

  /// Same scan window Irodoku uses (`maxQuickMatchScan`).
  static const int scanLimit = 120;

  /// Soft TTL so months-old abandoned `waiting` rooms are skipped. Irodoku has
  /// no age filter; we keep a generous one because this RTDB is shared with
  /// old 8X lobbies that never cleaned up.
  static const int lobbyTtlMs = 10 * 60 * 1000;

  static int nowMs(int serverTimeOffsetMs) =>
      DateTime.now().millisecondsSinceEpoch + serverTimeOffsetMs;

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
}
