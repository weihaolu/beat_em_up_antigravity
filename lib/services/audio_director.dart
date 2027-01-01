import 'dart:async';

import 'package:flame_audio/flame_audio.dart';
import 'package:flutter/foundation.dart';

/// Serialized music & preloaded SFX director built on FlameAudio.
/// Every audio call is guarded so headless tests and muted browsers never throw.
class SoundService {
  SoundService({this.enabled = true});

  static const List<String> sfxFiles = [
    'boss.wav',
    'energy_blast.mp3',
    'energy_charge.mp3',
    'energy_enemy_blast.mp3',
    'energy_hit.mp3',
    'energy_reflect.mp3',
    'gameover.wav',
    'hit_heavy.wav',
    'hit_light.wav',
    'hit_special.wav',
    'hurt.wav',
    'jump.wav',
    'ko.wav',
    'land.wav',
    'move.wav',
    'pickup.wav',
    'select.wav',
    'special.wav',
    'start.wav',
    'tape.wav',
    'telegraph_counter.mp3',
    'telegraph_dodge.mp3',
    'victory.wav',
    'whoosh.wav',
  ];

  bool enabled;
  String? _track;
  double _volume = 0.45;
  bool _pausedByGame = false;
  bool _canResumeFromPause = false;
  int _musicSeq = 0;
  Future<void> _musicChain = Future<void>.value();

  String? get currentTrack => _track;

  void _enqueue(Future<void> Function() action) {
    _musicChain = _musicChain.then((_) async {
      try {
        await action();
      } catch (error) {
        debugPrint('STREET FURY audio: $error');
      }
    });
  }

  Future<void> playMusic(String file, {double volume = 0.45}) async {
    _track = file;
    _volume = volume;
    _pausedByGame = false;
    _canResumeFromPause = false;
    final seq = ++_musicSeq;
    if (!enabled) return;
    _enqueue(() async {
      if (seq != _musicSeq || !enabled) return;
      await FlameAudio.bgm.play(file, volume: volume);
    });
    await _musicChain;
  }

  Future<void> stopMusic() async {
    _track = null;
    _pausedByGame = false;
    _canResumeFromPause = false;
    _musicSeq++;
    if (!enabled) return;
    _enqueue(() async {
      await FlameAudio.bgm.stop();
    });
    await _musicChain;
  }

  Future<void> pauseMusic() async {
    _pausedByGame = true;
    _canResumeFromPause = false;
    if (!enabled) return;
    _enqueue(() async {
      await FlameAudio.bgm.pause();
      _canResumeFromPause = true;
    });
    await _musicChain;
  }

  Future<void> resumeMusic() async {
    _pausedByGame = false;
    if (!enabled) return;
    final track = _track;
    if (track == null) return;
    if (!_canResumeFromPause) {
      await playMusic(track, volume: _volume);
      return;
    }
    final seq = _musicSeq;
    _enqueue(() async {
      if (seq != _musicSeq || !enabled) return;
      await FlameAudio.bgm.resume();
      _canResumeFromPause = false;
    });
    await _musicChain;
  }

  Future<void> setEnabled(bool value) async {
    if (enabled == value) return;
    enabled = value;
    final track = _track;
    if (track == null) return;
    if (!value) {
      _canResumeFromPause = false;
      _musicSeq++;
      _enqueue(() async {
        await FlameAudio.bgm.stop();
      });
      await _musicChain;
      return;
    }
    if (!_pausedByGame) {
      await playMusic(track, volume: _volume);
    }
  }

  /// Fire-and-forget SFX. Never blocks the game loop: playback is handed to a
  /// pre-warmed voice pool instead of spinning up a fresh platform player.
  void sfx(String file, {double volume = 1.0}) {
    if (!enabled) return;
    _bank.play(file, volume);
  }

  final SfxBank _bank = SfxBank();
  Future<void>? _preload;

  /// Idempotent: decodes every clip once and warms one or more voices per clip.
  Future<void> preloadSfx() {
    if (!enabled) return Future<void>.value();
    return _preload ??= _doPreload();
  }

  Future<void> _doPreload() async {
    try {
      await FlameAudio.audioCache.loadAll(sfxFiles);
      await _bank.warm(sfxFiles);
    } catch (error) {
      _preload = null;
      debugPrint('STREET FURY audio preload skipped: $error');
    }
  }
}

/// Fixed pool of reusable [AudioPlayer] voices per SFX clip.
///
/// `FlameAudio.play` creates (and later disposes) a brand-new native player on
/// every call. On desktop/web that costs tens of milliseconds, causes audible
/// latency, frame hitches during busy fights, and drops sounds entirely when
/// many overlap. Here every clip keeps its source loaded in a small set of
/// voices that are simply rewound and restarted.
class SfxBank {
  /// Clips that fire rapidly during combat get more simultaneous voices.
  static const Map<String, int> maxVoices = {
    'hit_light.wav': 4,
    'hit_heavy.wav': 4,
    'whoosh.wav': 4,
    'hurt.wav': 3,
    'energy_hit.mp3': 3,
    'energy_blast.mp3': 3,
    'energy_enemy_blast.mp3': 3,
    'land.wav': 3,
    'move.wav': 3,
  };
  static const int defaultMaxVoices = 2;

  /// Identical clip retriggers closer than this are merged (inaudible anyway,
  /// and they would only steal voices from each other).
  static const int dedupeMicros = 30000;

  final Map<String, List<_Voice>> _voices = {};
  final Map<String, int> _lastStart = {};
  final Stopwatch _clock = Stopwatch()..start();

  Future<void> warm(List<String> files) async {
    for (final file in files) {
      final list = _voices.putIfAbsent(file, () => []);
      final target = (maxVoices[file] ?? defaultMaxVoices) >= 3 ? 2 : 1;
      while (list.length < target) {
        final voice = _Voice(file);
        list.add(voice);
        await voice.ready;
      }
    }
  }

  void play(String file, double volume) {
    final now = _clock.elapsedMicroseconds;
    final last = _lastStart[file];
    if (last != null && now - last < dedupeMicros) return;
    _lastStart[file] = now;

    final list = _voices.putIfAbsent(file, () => []);
    list.removeWhere((v) => v.broken);
    _Voice? pick;
    for (final v in list) {
      if (!v.busy(now)) {
        pick = v;
        break;
      }
    }
    if (pick == null && list.length < (maxVoices[file] ?? defaultMaxVoices)) {
      pick = _Voice(file);
      list.add(pick);
    }
    // All voices busy: steal the one that started longest ago.
    pick ??= list.reduce((a, b) => a.startedAt <= b.startedAt ? a : b);
    pick.start(volume, now);
  }
}

class _Voice {
  _Voice(this.file) {
    ready = _enqueue(_init);
  }

  final String file;
  final AudioPlayer _player = AudioPlayer();
  late final Future<void> ready;
  Future<void> _chain = Future<void>.value();
  bool broken = false;
  int startedAt = -1 << 40;
  int _durationMicros = 400000;
  double _volume = -1;

  bool busy(int now) => now - startedAt < _durationMicros;

  Future<void> _enqueue(Future<void> Function() action) {
    return _chain = _chain.then((_) async {
      if (broken) return;
      try {
        await action();
      } catch (error) {
        broken = true;
        debugPrint('STREET FURY audio voice failed ($file): $error');
        unawaited(_player.dispose().catchError((_) {}));
      }
    });
  }

  Future<void> _init() async {
    _player.audioCache = FlameAudio.audioCache;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      await _player.setPlayerMode(PlayerMode.lowLatency);
    }
    await _player.setReleaseMode(ReleaseMode.stop);
    await _player.setSource(AssetSource(file));
    try {
      final d = await _player.getDuration();
      if (d != null && d.inMicroseconds > 0) {
        _durationMicros = d.inMicroseconds;
      }
    } catch (_) {}
  }

  void start(double volume, int now) {
    startedAt = now;
    unawaited(
      _enqueue(() async {
        if (_player.state == PlayerState.playing ||
            _player.state == PlayerState.paused) {
          await _player.stop();
        }
        if (volume != _volume) {
          _volume = volume;
          await _player.setVolume(volume);
        }
        await _player.resume();
      }),
    );
  }
}
