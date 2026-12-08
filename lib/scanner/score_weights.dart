/// Weight ceilings for the sub-checks of the 100-point technical score.
///
/// Keeping the numbers in one place lets the scorer run more than one profile
/// on the same candles: the default is the live, rebalanced scale that includes
/// the setup-quality block, and [ScoreWeights.legacy] is the scale that shipped
/// before that block existed. The backtest compares the two.
class ScoreWeights {
  const ScoreWeights({
    this.trendEmaShort = 6,
    this.trendEmaMedium = 5,
    this.trendEmaLong = 5,
    this.trendSlope = 4,
    this.rsShort = 8,
    this.rsLong = 7,
    this.breakoutConfirmed = 15,
    this.breakoutNear = 9,
    this.volumeConfirmed = 12,
    this.volumeAverage = 6,
    this.momentumRsi = 3,
    this.momentumMacd = 3,
    this.momentumAdx = 2,
    this.qualityContractionAtr = 4,
    this.qualityContractionRange = 4,
    this.qualityVolumeDryUp = 3,
    this.qualityCloseLocation = 3,
    this.qualityExtensionLevel = 3,
    this.qualityExtensionEma = 3,
    this.rewardRiskStrong = 10,
    this.rewardRiskMinimum = 7,
    this.rewardRiskAny = 3,
  });

  /// The pre-setup-quality scale: trend 25, RS 20, breakout 20, volume 15,
  /// momentum 10, reward-to-risk 10, and no setup-quality block.
  static const ScoreWeights legacy = ScoreWeights(
    trendEmaShort: 7,
    trendEmaMedium: 7,
    trendEmaLong: 6,
    trendSlope: 5,
    rsShort: 10,
    rsLong: 10,
    breakoutConfirmed: 20,
    breakoutNear: 12,
    volumeConfirmed: 15,
    volumeAverage: 8,
    momentumRsi: 4,
    momentumMacd: 3,
    momentumAdx: 3,
    qualityContractionAtr: 0,
    qualityContractionRange: 0,
    qualityVolumeDryUp: 0,
    qualityCloseLocation: 0,
    qualityExtensionLevel: 0,
    qualityExtensionEma: 0,
  );

  final int trendEmaShort;
  final int trendEmaMedium;
  final int trendEmaLong;
  final int trendSlope;
  final int rsShort;
  final int rsLong;
  final int breakoutConfirmed;
  final int breakoutNear;
  final int volumeConfirmed;
  final int volumeAverage;
  final int momentumRsi;
  final int momentumMacd;
  final int momentumAdx;
  final int qualityContractionAtr;
  final int qualityContractionRange;
  final int qualityVolumeDryUp;
  final int qualityCloseLocation;
  final int qualityExtensionLevel;
  final int qualityExtensionEma;
  final int rewardRiskStrong;
  final int rewardRiskMinimum;
  final int rewardRiskAny;

  int get trendMax =>
      trendEmaShort + trendEmaMedium + trendEmaLong + trendSlope;

  int get relativeStrengthMax => rsShort + rsLong;

  int get breakoutMax => breakoutConfirmed;

  int get volumeMax => volumeConfirmed;

  int get momentumMax => momentumRsi + momentumMacd + momentumAdx;

  int get qualityMax =>
      qualityContractionAtr +
      qualityContractionRange +
      qualityVolumeDryUp +
      qualityCloseLocation +
      qualityExtensionLevel +
      qualityExtensionEma;

  int get rewardRiskMax => rewardRiskStrong;

  /// True when this profile scores the setup-quality block at all.
  bool get hasSetupQuality => qualityMax > 0;

  /// Points available from a profile whose every check passes.
  int get totalMax =>
      trendMax +
      relativeStrengthMax +
      breakoutMax +
      volumeMax +
      momentumMax +
      qualityMax +
      rewardRiskMax;
}
