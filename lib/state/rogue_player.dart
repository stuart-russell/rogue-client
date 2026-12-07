import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

/// A subtitle track exposed to the player UI, independent of the engine.
class RogueSubtitleTrack {
  const RogueSubtitleTrack({required this.id, required this.label});

  final String id;
  final String label;
}

/// Playback interface used by the player screen.
///
/// Android uses ExoPlayer/Media3 so the decoder can render directly to a
/// SurfaceView; desktop keeps media_kit/libmpv.
abstract class RoguePlayer {
  Stream<bool> get playing;
  Stream<bool> get buffering;
  Stream<Duration> get position;
  Stream<Duration> get duration;
  Stream<double> get volume;
  Stream<String?> get error;
  Stream<bool> get completed;
  Stream<List<RogueSubtitleTrack>> get subtitleTracks;
  Stream<String?> get activeSubtitleId;

  Future<void> open(String url, {Duration? start, bool play = true});
  Future<void> play();
  Future<void> pause();
  Future<void> playOrPause();
  Future<void> seek(Duration position);
  Future<void> setVolume(double volume);
  Future<void> setSubtitleTrack(String? id);
  Future<void> stop();
  Future<void> dispose();

  Widget buildVideo(BuildContext context);
}

/// media_kit/libmpv implementation (Windows, and the preview player).
class MediaKitRoguePlayer implements RoguePlayer {
  MediaKitRoguePlayer() {
    _controller = VideoController(_player);
    _tracksSubscription = _player.stream.tracks.listen((tracks) {
      _currentSubtitles = tracks.subtitle
          .where((track) => track.id != 'no' && track.id != 'auto')
          .toList(growable: false);
    });
  }

  final Player _player = Player(
    configuration: const PlayerConfiguration(
      title: 'Rogue',
      logLevel: MPVLogLevel.error,
    ),
  );
  late final VideoController _controller;
  late final StreamSubscription<Tracks> _tracksSubscription;
  List<SubtitleTrack> _currentSubtitles = const [];

  @override
  Stream<bool> get playing => _player.stream.playing;

  @override
  Stream<bool> get buffering => _player.stream.buffering;

  @override
  Stream<Duration> get position => _player.stream.position;

  @override
  Stream<Duration> get duration => _player.stream.duration;

  @override
  Stream<double> get volume => _player.stream.volume;

  @override
  Stream<String?> get error => _player.stream.error;

  @override
  Stream<bool> get completed => _player.stream.completed;

  @override
  Stream<List<RogueSubtitleTrack>> get subtitleTracks =>
      _player.stream.tracks.map((tracks) {
        final result = <RogueSubtitleTrack>[];
        for (final track in tracks.subtitle) {
          if (track.id == 'no' || track.id == 'auto') continue;
          result.add(
            RogueSubtitleTrack(
              id: track.id,
              label: _trackLabel(track, result.length),
            ),
          );
        }
        return result;
      });

  @override
  Stream<String?> get activeSubtitleId =>
      _player.stream.track.map((track) => track.subtitle.id);

  @override
  Future<void> open(String url, {Duration? start, bool play = true}) {
    return _player.open(Media(url, start: start), play: play);
  }

  @override
  Future<void> play() => _player.play();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> playOrPause() => _player.playOrPause();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> setVolume(double volume) => _player.setVolume(volume);

  @override
  Future<void> setSubtitleTrack(String? id) async {
    if (id == null) {
      await _player.setSubtitleTrack(SubtitleTrack.no());
      return;
    }
    for (final track in _currentSubtitles) {
      if (track.id == id) {
        await _player.setSubtitleTrack(track);
        return;
      }
    }
  }

  @override
  Future<void> stop() => _player.stop();

  @override
  Future<void> dispose() async {
    await _tracksSubscription.cancel();
    await _player.dispose();
  }

  @override
  Widget buildVideo(BuildContext context) {
    return Video(
      controller: _controller,
      controls: NoVideoControls,
      fit: BoxFit.contain,
      fill: Colors.black,
      subtitleViewConfiguration: const SubtitleViewConfiguration(
        padding: EdgeInsets.fromLTRB(28, 0, 28, 96),
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 20,
          height: 1.35,
          fontWeight: FontWeight.w600,
          color: Colors.white,
          shadows: [
            Shadow(blurRadius: 10, color: Colors.black87),
            Shadow(blurRadius: 2, color: Colors.black),
          ],
        ),
      ),
    );
  }

  String _trackLabel(SubtitleTrack track, int index) {
    final title = (track.title ?? '').trim();
    final language = (track.language ?? '').trim();
    if (title.isNotEmpty &&
        language.isNotEmpty &&
        title.toLowerCase() != language.toLowerCase()) {
      return '$title ($language)';
    }
    if (title.isNotEmpty) return title;
    if (language.isNotEmpty) return language;
    return 'Track ${index + 1}';
  }
}

/// ExoPlayer/Media3 implementation (Android).
class Media3RoguePlayer implements RoguePlayer {
  Media3RoguePlayer();

  static const MethodChannel _channel = MethodChannel(
    'app.rogue.client/media3',
  );

  final _playing = StreamController<bool>.broadcast();
  final _buffering = StreamController<bool>.broadcast();
  final _position = StreamController<Duration>.broadcast();
  final _duration = StreamController<Duration>.broadcast();
  final _volume = StreamController<double>.broadcast();
  final _error = StreamController<String?>.broadcast();
  final _completed = StreamController<bool>.broadcast();
  final _subtitleTracks =
      StreamController<List<RogueSubtitleTrack>>.broadcast();
  final _activeSubtitle = StreamController<String?>.broadcast();

  Timer? _timer;
  bool _polling = false;
  bool _completedSent = false;
  double _currentVolume = 100;
  List<RogueSubtitleTrack> _lastTracks = const [];
  String? _lastActive;
  String? _lastError;

  @override
  Stream<bool> get playing => _playing.stream;

  @override
  Stream<bool> get buffering => _buffering.stream;

  @override
  Stream<Duration> get position => _position.stream;

  @override
  Stream<Duration> get duration => _duration.stream;

  @override
  Stream<double> get volume => _volume.stream;

  @override
  Stream<String?> get error => _error.stream;

  @override
  Stream<bool> get completed => _completed.stream;

  @override
  Stream<List<RogueSubtitleTrack>> get subtitleTracks => _subtitleTracks.stream;

  @override
  Stream<String?> get activeSubtitleId => _activeSubtitle.stream;

  @override
  Future<void> open(String url, {Duration? start, bool play = true}) async {
    _completedSent = false;
    _lastError = null;
    _lastTracks = const [];
    _lastActive = null;
    _subtitleTracks.add(_lastTracks);
    _activeSubtitle.add(null);
    await _channel.invokeMethod<void>('open', {
      'url': url,
      'start': start?.inMilliseconds ?? 0,
      'play': play,
      'volume': _currentVolume,
    });
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 250), (_) => _poll());
  }

  @override
  Future<void> play() => _channel.invokeMethod<void>('play');

  @override
  Future<void> pause() => _channel.invokeMethod<void>('pause');

  @override
  Future<void> playOrPause() => _channel.invokeMethod<void>('playOrPause');

  @override
  Future<void> seek(Duration position) {
    return _channel.invokeMethod<void>('seek', {
      'position': position.inMilliseconds,
    });
  }

  @override
  Future<void> setVolume(double volume) async {
    _currentVolume = volume.clamp(0, 100);
    _volume.add(_currentVolume);
    await _channel.invokeMethod<void>('setVolume', {
      'volume': _currentVolume / 100,
    });
  }

  @override
  Future<void> setSubtitleTrack(String? id) {
    return _channel.invokeMethod<void>('setSubtitleTrack', {'id': id});
  }

  @override
  Future<void> stop() async {
    _timer?.cancel();
    _timer = null;
    await _channel.invokeMethod<void>('stop');
  }

  @override
  Future<void> dispose() async {
    _timer?.cancel();
    await _channel.invokeMethod<void>('stop');
    await _playing.close();
    await _buffering.close();
    await _position.close();
    await _duration.close();
    await _volume.close();
    await _error.close();
    await _completed.close();
    await _subtitleTracks.close();
    await _activeSubtitle.close();
  }

  @override
  Widget buildVideo(BuildContext context) {
    return PlatformViewLink(
      viewType: 'app.rogue.client/media3_view',
      surfaceFactory: (context, controller) {
        return AndroidViewSurface(
          controller: controller as AndroidViewController,
          gestureRecognizers: const <Factory<OneSequenceGestureRecognizer>>{},
          hitTestBehavior: PlatformViewHitTestBehavior.opaque,
        );
      },
      onCreatePlatformView: (params) {
        return PlatformViewsService.initSurfaceAndroidView(
            id: params.id,
            viewType: 'app.rogue.client/media3_view',
            layoutDirection: TextDirection.ltr,
            creationParams: const <String, dynamic>{},
            creationParamsCodec: const StandardMessageCodec(),
            onFocus: () => params.onFocusChanged(true),
          )
          ..addOnPlatformViewCreatedListener(params.onPlatformViewCreated)
          ..create();
      },
    );
  }

  Future<void> _poll() async {
    if (_polling) return;
    _polling = true;
    try {
      final state = await _channel.invokeMapMethod<String, dynamic>('getState');
      if (state == null) return;

      _playing.add(state['playing'] == true);
      _buffering.add(state['buffering'] == true);
      _position.add(
        Duration(milliseconds: (state['position'] as num?)?.toInt() ?? 0),
      );
      _duration.add(
        Duration(milliseconds: (state['duration'] as num?)?.toInt() ?? 0),
      );

      final nativeVolume = (state['volume'] as num?)?.toDouble();
      if (nativeVolume != null && nativeVolume != _currentVolume) {
        _currentVolume = nativeVolume;
        _volume.add(_currentVolume);
      }

      final error = state['error'] as String?;
      if (error != _lastError) {
        _lastError = error;
        _error.add(error);
      }

      final rawTracks = state['tracks'];
      final tracks = <RogueSubtitleTrack>[];
      if (rawTracks is List) {
        for (final raw in rawTracks) {
          if (raw is Map) {
            final id = raw['id']?.toString();
            if (id == null) continue;
            tracks.add(
              RogueSubtitleTrack(
                id: id,
                label: raw['label']?.toString() ?? 'Track ${tracks.length + 1}',
              ),
            );
          }
        }
      }
      if (!_sameTracks(tracks, _lastTracks)) {
        _lastTracks = tracks;
        _subtitleTracks.add(tracks);
      }

      final active = state['activeSubtitle'] as String?;
      if (active != _lastActive) {
        _lastActive = active;
        _activeSubtitle.add(active);
      }

      if (state['completed'] == true && !_completedSent) {
        _completedSent = true;
        _completed.add(true);
      }
    } catch (_) {
      // The native side may be detaching during a lifecycle change.
    } finally {
      _polling = false;
    }
  }

  bool _sameTracks(List<RogueSubtitleTrack> a, List<RogueSubtitleTrack> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id || a[i].label != b[i].label) return false;
    }
    return true;
  }
}

/// Creates the engine-appropriate player. Android uses Media3; everything else
/// keeps media_kit.
RoguePlayer createRoguePlayer() {
  if (Platform.isAndroid) return Media3RoguePlayer();
  return MediaKitRoguePlayer();
}
