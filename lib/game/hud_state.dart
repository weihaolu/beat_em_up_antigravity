import 'dart:math' as math;

enum GamePhase { intro, active, victory, gameOver }

enum Difficulty {
  brawler(
    label: 'BRAWLER',
    tagline: 'CLASSIC ARCADE FLOW',
    enemyHpScale: 0.88,
    enemyDamageScale: 0.82,
    enemySpeedScale: 0.94,
    parryWindow: 0.22,
    maxAttackers: 2,
    scoreMultiplier: 1.0,
  ),
  hardcore(
    label: 'HARDCORE',
    tagline: 'TACTICAL STREET BRAWL',
    enemyHpScale: 1.0,
    enemyDamageScale: 1.0,
    enemySpeedScale: 1.0,
    parryWindow: 0.175,
    maxAttackers: 2,
    scoreMultiplier: 1.15,
  ),
  furious(
    label: 'FURIOUS',
    tagline: 'RELENTLESS SYNDICATE',
    enemyHpScale: 1.16,
    enemyDamageScale: 1.22,
    enemySpeedScale: 1.12,
    parryWindow: 0.14,
    maxAttackers: 3,
    scoreMultiplier: 1.35,
  );

  const Difficulty({
    required this.label,
    required this.tagline,
    required this.enemyHpScale,
    required this.enemyDamageScale,
    required this.enemySpeedScale,
    required this.parryWindow,
    required this.maxAttackers,
    required this.scoreMultiplier,
  });

  final String label;
  final String tagline;
  final double enemyHpScale;
  final double enemyDamageScale;
  final double enemySpeedScale;
  final double parryWindow;
  final int maxAttackers;
  final double scoreMultiplier;
}

enum StyleGrade {
  none('', '', 1.0),
  d('D', 'SCRAPPER', 1.05),
  c('C', 'BRAWLER', 1.15),
  b('B', 'SAVAGE', 1.30),
  a('A', 'RELENTLESS', 1.50),
  s('S', 'STREET KING', 1.80),
  sss('SSS', 'UNSTOPPABLE!', 2.20);

  const StyleGrade(this.letter, this.title, this.multiplier);

  final String letter;
  final String title;
  final double multiplier;
}

enum StageRank {
  c('C', 'ROOKIE SCRAPPER'),
  b('B', 'DOCKSIDE FIGHTER'),
  a('A', 'HARBOR ENFORCER'),
  s('S', 'NEON CHAMPION'),
  sPlus('S+', 'FIST OF HARBOR STREET');

  const StageRank(this.badge, this.title);

  final String badge;
  final String title;
}

class BonusLine {
  const BonusLine(this.label, this.points);

  final String label;
  final int points;
}

class StageResult {
  const StageResult({
    required this.victory,
    required this.difficulty,
    required this.baseScore,
    required this.timeSeconds,
    required this.defeated,
    required this.maxCombo,
    required this.parries,
    required this.reflections,
    required this.lives,
    required this.hp,
    required this.maxHp,
    required this.damageTaken,
    required this.bonuses,
    required this.highScore,
    required this.newRecord,
    required this.rank,
  });

  final bool victory;
  final Difficulty difficulty;
  final int baseScore;
  final int timeSeconds;
  final int defeated;
  final int maxCombo;
  final int parries;
  final int reflections;
  final int lives;
  final int hp;
  final int maxHp;
  final int damageTaken;
  final List<BonusLine> bonuses;
  final int highScore;
  final bool newRecord;
  final StageRank rank;

  int get bonusTotal => bonuses.fold(0, (sum, line) => sum + line.points);
  int get totalScore => baseScore + bonusTotal;
  int get bestScore => math.max(highScore, totalScore);
}

/// Immutable snapshot of all values rendered by the Flutter HUD overlay.
/// Quantized equality suppresses unnecessary widget rebuilds on sub-pixel decay.
class HudData {
  static const int comboBarSegments = 16;
  static const int plasmaSteps = 12;

  const HudData({
    this.hp = 120,
    this.trailingHp = 120,
    this.maxHp = 120,
    this.rage = 0,
    this.plasmaCharges = 10,
    this.plasmaRecharge = 0,
    this.maxPlasmaCharges = 10,
    this.guarding = false,
    this.score = 0,
    this.lives = 3,
    this.combo = 0,
    this.comboFraction = 0,
    this.style = StyleGrade.none,
    this.wave = 1,
    this.waveCount = 5,
    this.district = 'HARBOR GATE',
    this.difficulty = Difficulty.hardcore,
    this.timeSeconds = 0,
    this.advance = false,
    this.banner = '',
    this.bannerSub = '',
    this.bannerToken = 0,
    this.bossName = '',
    this.bossHp = 0,
    this.bossTrailingHp = 0,
    this.bossMaxHp = 0,
    this.bossEnraged = false,
    this.phase = GamePhase.intro,
    this.flashToken = 0,
    this.specialToken = 0,
    this.fightToken = 0,
    this.parryToken = 0,
    this.breakToken = 0,
  });

  final int hp;
  final int trailingHp;
  final int maxHp;
  final int rage;
  final int plasmaCharges;
  final double plasmaRecharge;
  final int maxPlasmaCharges;
  final bool guarding;
  final int score;
  final int lives;
  final int combo;
  final double comboFraction;
  final StyleGrade style;
  final int wave;
  final int waveCount;
  final String district;
  final Difficulty difficulty;
  final int timeSeconds;
  final bool advance;
  final String banner;
  final String bannerSub;
  final int bannerToken;
  final String bossName;
  final int bossHp;
  final int bossTrailingHp;
  final int bossMaxHp;
  final bool bossEnraged;
  final GamePhase phase;
  final int flashToken;
  final int specialToken;
  final int fightToken;
  final int parryToken;
  final int breakToken;

  double get hpFraction => maxHp <= 0 ? 0 : (hp / maxHp).clamp(0.0, 1.0);
  double get trailingHpFraction =>
      maxHp <= 0 ? 0 : (trailingHp / maxHp).clamp(0.0, 1.0);
  double get rageFraction => (rage / 100).clamp(0.0, 1.0);
  double get bossFraction =>
      bossMaxHp <= 0 ? 0 : (bossHp / bossMaxHp).clamp(0.0, 1.0);
  double get bossTrailingFraction =>
      bossMaxHp <= 0 ? 0 : (bossTrailingHp / bossMaxHp).clamp(0.0, 1.0);

  bool get specialReady => rage >= 100;
  bool get breakReady => rage >= 50;
  bool get plasmaReady => plasmaCharges > 0;
  bool get bossVisible => bossMaxHp > 0 && bossHp > 0;

  int get _comboSeg => (comboFraction * comboBarSegments).ceil();
  int get _plasmaSeg => (plasmaRecharge * plasmaSteps).floor();

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is HudData &&
            other.hp == hp &&
            other.trailingHp == trailingHp &&
            other.maxHp == maxHp &&
            other.rage == rage &&
            other.plasmaCharges == plasmaCharges &&
            other._plasmaSeg == _plasmaSeg &&
            other.maxPlasmaCharges == maxPlasmaCharges &&
            other.guarding == guarding &&
            other.score == score &&
            other.lives == lives &&
            other.combo == combo &&
            other._comboSeg == _comboSeg &&
            other.style == style &&
            other.wave == wave &&
            other.waveCount == waveCount &&
            other.district == district &&
            other.difficulty == difficulty &&
            other.timeSeconds == timeSeconds &&
            other.advance == advance &&
            other.banner == banner &&
            other.bannerSub == bannerSub &&
            other.bannerToken == bannerToken &&
            other.bossName == bossName &&
            other.bossHp == bossHp &&
            other.bossTrailingHp == bossTrailingHp &&
            other.bossMaxHp == bossMaxHp &&
            other.bossEnraged == bossEnraged &&
            other.phase == phase &&
            other.flashToken == flashToken &&
            other.specialToken == specialToken &&
            other.fightToken == fightToken &&
            other.parryToken == parryToken &&
            other.breakToken == breakToken;
  }

  @override
  int get hashCode => Object.hashAll([
    hp,
    trailingHp,
    maxHp,
    rage,
    plasmaCharges,
    _plasmaSeg,
    guarding,
    score,
    lives,
    combo,
    _comboSeg,
    style,
    wave,
    district,
    difficulty,
    timeSeconds,
    advance,
    banner,
    bannerSub,
    bannerToken,
    bossName,
    bossHp,
    bossTrailingHp,
    bossMaxHp,
    bossEnraged,
    phase,
    flashToken,
    specialToken,
    fightToken,
    parryToken,
    breakToken,
  ]);
}
