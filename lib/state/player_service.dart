import 'rogue_player.dart';

/// One player for the whole app lifetime.
///
/// Android uses ExoPlayer/Media3 with a direct SurfaceView; desktop keeps
/// media_kit/libmpv. Reusing the player means navigation only attaches/detaches
/// the video surface, and closing the Activity keeps the cached engine and
/// player callbacks alive.
class PlayerService {
  RoguePlayer? _player;
  bool _closed = false;

  RoguePlayer get player {
    assert(!_closed, 'PlayerService used after dispose');
    return _player ??= createRoguePlayer();
  }

  bool get initialised => _player != null;

  /// Stops playback but keeps the player and its surface usable between visits.
  Future<void> stop() async {
    try {
      await _player?.stop();
    } catch (_) {
      // A failed stop must not break navigation.
    }
  }

  Future<void> dispose() async {
    _closed = true;
    try {
      await _player?.dispose();
    } catch (_) {
      // Best effort at shutdown.
    }
    _player = null;
  }
}
