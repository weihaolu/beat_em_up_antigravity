import 'package:shared_preferences/shared_preferences.dart';

import '../game/hud_state.dart';

class SavedSettings {
  const SavedSettings({
    this.highScore = 0,
    this.bestRank,
    this.difficulty = Difficulty.hardcore,
    this.soundOn = true,
    this.showTouchControls = false,
  });

  final int highScore;
  final StageRank? bestRank;
  final Difficulty difficulty;
  final bool soundOn;
  final bool showTouchControls;
}

class SettingsStore {
  static const _kHighScore = 'sf_antigravity_high_score';
  static const _kBestRank = 'sf_antigravity_best_rank';
  static const _kDifficulty = 'sf_antigravity_difficulty';
  static const _kSoundOn = 'sf_antigravity_sound_on';
  static const _kTouchControls = 'sf_antigravity_touch_controls';

  static Future<SavedSettings> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final rankIdx = prefs.getInt(_kBestRank);
      final diffIdx = prefs.getInt(_kDifficulty);
      return SavedSettings(
        highScore: prefs.getInt(_kHighScore) ?? 0,
        bestRank: rankIdx != null &&
                rankIdx >= 0 &&
                rankIdx < StageRank.values.length
            ? StageRank.values[rankIdx]
            : null,
        difficulty: diffIdx != null &&
                diffIdx >= 0 &&
                diffIdx < Difficulty.values.length
            ? Difficulty.values[diffIdx]
            : Difficulty.hardcore,
        soundOn: prefs.getBool(_kSoundOn) ?? true,
        showTouchControls: prefs.getBool(_kTouchControls) ?? false,
      );
    } catch (_) {
      return const SavedSettings();
    }
  }

  static Future<void> saveHighScore(int score) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_kHighScore, score);
    } catch (_) {}
  }

  static Future<void> saveBestRank(StageRank rank) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_kBestRank, rank.index);
    } catch (_) {}
  }

  static Future<void> saveDifficulty(Difficulty difficulty) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_kDifficulty, difficulty.index);
    } catch (_) {}
  }

  static Future<void> saveSoundOn(bool value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kSoundOn, value);
    } catch (_) {}
  }

  static Future<void> saveTouchControls(bool value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kTouchControls, value);
    } catch (_) {}
  }
}
