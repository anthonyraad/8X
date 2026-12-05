import 'package:flutter_test/flutter_test.dart';
import 'package:scssrs/multiplayer/quick_match.dart';

void main() {
  group('QuickMatchRules', () {
    test('nowMs applies the RTDB server offset', () {
      final before = DateTime.now().millisecondsSinceEpoch;
      final stamped = QuickMatchRules.nowMs(2500);
      final after = DateTime.now().millisecondsSinceEpoch;
      expect(stamped, greaterThanOrEqualTo(before + 2500));
      expect(stamped, lessThanOrEqualTo(after + 2500));
    });

    test('fresh lobbies stay joinable across mild clock noise', () {
      const now = 1700000000000;
      expect(QuickMatchRules.isFreshLobby(now, now), isTrue);
      expect(QuickMatchRules.isFreshLobby(now - 60 * 1000, now), isTrue);
      expect(QuickMatchRules.isFreshLobby(now + 30 * 1000, now), isTrue);
      expect(QuickMatchRules.isFreshLobby(null, now), isTrue);
    });

    test('stale and absurd-future lobbies are rejected', () {
      const now = 1700000000000;
      final stale = now - QuickMatchRules.lobbyTtlMs - 1;
      final absurdFuture = now + QuickMatchRules.lobbyTtlMs + 1;
      expect(QuickMatchRules.isFreshLobby(stale, now), isFalse);
      expect(QuickMatchRules.isFreshLobby(absurdFuture, now), isFalse);
    });

    test('the old local-clock rule that broke cross-device play is gone', () {
      // Previously: age < -60000 rejected the lobby. A phone one minute ahead
      // of an emulator made each side invisible to the other.
      const emulatorNow = 1700000000000;
      final phoneCreatedAt = emulatorNow + 90 * 1000; // phone 90s ahead
      expect(QuickMatchRules.isFreshLobby(phoneCreatedAt, emulatorNow), isTrue);
    });

    test('createdAtOf sorts maps newest-first safely', () {
      expect(QuickMatchRules.createdAtOf({'createdAt': 9}), 9);
      expect(QuickMatchRules.createdAtOf({'createdAt': 9.0}), 9);
      expect(QuickMatchRules.createdAtOf({}), 0);
      expect(QuickMatchRules.createdAtOf('x'), 0);
      final rooms = [
        {'createdAt': 1},
        {'createdAt': 5},
        {'createdAt': 3},
      ]..sort((a, b) =>
          QuickMatchRules.createdAtOf(b).compareTo(QuickMatchRules.createdAtOf(a)));
      expect(rooms.map((r) => r['createdAt']).toList(), [5, 3, 1]);
    });

    test('scan limit matches Irodoku', () {
      expect(QuickMatchRules.scanLimit, 120);
    });
  });

  group('QuickMatchRules lobby scan', () {
    const now = 1800000000000;
    Map<String, dynamic> lobby({
      int? createdAt,
      Map<String, dynamic>? players,
      String state = 'waiting',
      bool quick = true,
    }) =>
        {
          'isQuickMatch': quick,
          'gameState': state,
          'createdAt': createdAt ?? now - 5000,
          'players': players ?? {'host_a': true},
        };

    test('only open, fresh, one-seat quick lobbies survive the snapshot filter', () {
      final rooms = <dynamic, dynamic>{
        'OPN': lobby(),
        'FUL': lobby(players: {'a': true, 'b': true}),
        'PLY': lobby(state: 'playing'),
        'END': lobby(state: 'gameOver'),
        'CODE': lobby(quick: false), // room-code lobby, not quick play
        'OLD': lobby(createdAt: now - QuickMatchRules.lobbyTtlMs - 1),
        'EMP': {'isQuickMatch': true, 'gameState': 'waiting', 'createdAt': now},
        'BAD': 'not a room',
      };
      expect(QuickMatchRules.openLobbyCodes(rooms, now: now), ['OPN']);
    });

    test('our own lobby and our own seat are never candidates', () {
      final rooms = <dynamic, dynamic>{
        'MIN': lobby(players: {'me': true}),
        'OTH': lobby(players: {'them': true}),
      };
      expect(
        QuickMatchRules.openLobbyCodes(rooms, now: now, selfPlayerId: 'me'),
        ['OTH'],
      );
      expect(
        QuickMatchRules.openLobbyCodes(rooms, now: now, excludeCode: 'OTH'),
        ['MIN'],
      );
    });

    test('candidates come newest first, or oldest first for merging', () {
      final rooms = <dynamic, dynamic>{
        'AAA': lobby(createdAt: now - 3000),
        'BBB': lobby(createdAt: now - 1000),
        'CCC': lobby(createdAt: now - 2000),
      };
      expect(QuickMatchRules.openLobbyCodes(rooms, now: now), ['BBB', 'CCC', 'AAA']);
      expect(
        QuickMatchRules.openLobbyCodes(rooms, now: now, oldestFirst: true),
        ['AAA', 'CCC', 'BBB'],
      );
    });

    test('a shared RTDB full of stale rooms yields no re-reads', () {
      // Mirrors the live DB: 120 scanned rooms, none open. The old scan
      // re-read all 120 one by one (~9 s per pass, six passes before hosting).
      final rooms = <dynamic, dynamic>{
        for (var i = 0; i < 120; i++)
          'R$i': lobby(
            createdAt: now - QuickMatchRules.lobbyTtlMs * 100,
            state: i.isEven ? 'gameOver' : 'waiting',
          ),
      };
      expect(QuickMatchRules.openLobbyCodes(rooms, now: now), isEmpty);
    });

    test('the recent window reaches back twice the TTL', () {
      expect(QuickMatchRules.recentWindowStart(now), now - 2 * QuickMatchRules.lobbyTtlMs);
    });

    test('a fresh lobby from a skewed clock is still inside the recent window', () {
      final skewed = now - 3 * 60 * 1000; // host clock 3 minutes behind
      expect(skewed, greaterThan(QuickMatchRules.recentWindowStart(now)));
      expect(QuickMatchRules.isOpenLobby(lobby(createdAt: skewed), now: now), isTrue);
    });

    test('simultaneous hosts: exactly one side yields', () {
      bool yields(String mine, int mineAt, String theirs, int theirsAt) =>
          QuickMatchRules.shouldYieldTo(
            mine: mine,
            myCreatedAt: mineAt,
            theirs: theirs,
            theirCreatedAt: theirsAt,
          );
      // Different timestamps: the newer lobby yields.
      expect(yields('ZW1', 2000, '78W', 1000), isTrue);
      expect(yields('78W', 1000, 'ZW1', 2000), isFalse);
      // Same timestamp: room code breaks the tie, never both, never neither.
      expect(yields('ZW1', 1000, '78W', 1000), isTrue);
      expect(yields('78W', 1000, 'ZW1', 1000), isFalse);
      expect(yields('ABC', 1000, 'ABC', 1000), isFalse);
    });

    test('searching is short and merging keeps trying for a while', () {
      expect(QuickMatchRules.searchAttempts, lessThanOrEqualTo(3));
      final mergeWindow = QuickMatchRules.mergePollInterval * QuickMatchRules.mergePolls;
      expect(mergeWindow, greaterThanOrEqualTo(const Duration(seconds: 30)));
    });
  });
}
