import 'dart:math';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// Click sound for menu and modal buttons. Plays menu1/2/3 in a shuffled
/// round-robin: each sound plays once per cycle in random order, and the same
/// sound never plays twice in a row across cycles.
class MenuSound {
  MenuSound._();

  static const List<String> _sounds = [
    'sounds/menu1.mp3',
    'sounds/menu2.mp3',
    'sounds/menu3.mp3',
  ];

  static final List<String> _queue = [];
  static final Random _random = Random();
  static String? _last;
  static AudioPlayer? _player;
  static bool _enabled = true;
  static const double _volume = 1.0;

  /// Mirrors the in-game volume setting.
  static void setEnabled(bool enabled) {
    _enabled = enabled;
    try {
      _player?.setVolume(enabled ? _volume : 0.0);
    } catch (_) {}
  }

  static String _next() {
    if (_queue.isEmpty) {
      _queue.addAll(_sounds);
      _queue.shuffle(_random);
      if (_queue.first == _last) {
        _queue.add(_queue.removeAt(0));
      }
    }
    return _last = _queue.removeAt(0);
  }

  static Future<void> play() async {
    if (!_enabled) return;
    try {
      var player = _player;
      if (player == null) {
        player = _player = AudioPlayer();
        await player.setPlayerMode(PlayerMode.lowLatency);
        await player.setReleaseMode(ReleaseMode.stop);
        await player.setVolume(_volume);
      }
      await player.stop();
      await player.play(AssetSource(_next()));
    } catch (_) {}
  }
}

/// Wraps a button callback so it plays the menu click first. Null stays null,
/// which keeps disabled buttons disabled.
VoidCallback? menuTap(VoidCallback? callback) {
  if (callback == null) return null;
  return () {
    MenuSound.play();
    callback();
  };
}
