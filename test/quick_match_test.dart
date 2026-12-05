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
}
