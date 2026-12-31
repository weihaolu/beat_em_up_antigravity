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

  void sfx(String file, {double volume = 1.0}) {
    if (!enabled) return;
    unawaited(_playSfx(file, volume));
  }

  Future<void> preloadSfx() async {
    if (!enabled) return;
    try {
      await FlameAudio.audioCache.loadAll(sfxFiles);
    } catch (error) {
      debugPrint('STREET FURY audio preload skipped: $error');
    }
  }

  Future<void> _playSfx(String file, double volume) async {
    try {
      await FlameAudio.play(file, volume: volume);
    } catch (error) {
      debugPrint('STREET FURY audio sfx skipped ($file): $error');
    }
  }
}
