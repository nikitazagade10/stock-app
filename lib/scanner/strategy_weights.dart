/// Point ceilings for the V6 100-point daily score.
///
/// Mirrors the strategy tables exactly:
/// trend 25, relative strength 15, setup quality 20, volume 10,
/// momentum 15, reward-to-risk 15.
class StrategyWeights {
  const StrategyWeights._();

  // A. Trend strength (25)
  static const int trendAboveEmaShort = 4;
  static const int trendAboveEmaMedium = 5;
  static const int trendAboveEmaLong = 4;
  static const int trendShortAboveMedium = 5;
  static const int trendMediumRising = 3;
  static const int trendShortRising = 4;

  // B. Relative strength (15)
  static const int rsShortStrong = 7;
  static const int rsShortModerate = 5;
  static const int rsShortWeak = 2;
  static const int rsLongStrong = 8;
  static const int rsLongModerate = 6;
  static const int rsLongWeak = 3;

  // C. Setup quality (20)
  static const int breakoutAboveLevel = 8;
  static const int breakoutNearLevel = 6;
  static const int breakoutStrongClose = 6;
  static const int pullbackAboveEma = 6;
  static const int pullbackNearEma = 6;
  static const int pullbackReversal = 8;

  // D. Volume and liquidity (10)
  static const int volumeStrong = 6;
  static const int volumeGood = 4;
  static const int volumeAboveAverage = 2;
  static const int volumeLiquidity = 2;
  static const int volumeExpansion = 2;

  // E. Momentum (15)
  static const int momentumRsi = 4;
  static const int momentumRsiPartial = 2;
  static const int momentumAdx = 3;
  static const int momentumAdxPartial = 2;
  static const int momentumDi = 3;
  static const int momentumMacd = 3;
  static const int momentumRsiRising = 2;

  // F. Reward-to-risk and stop distance (15)
  static const int rewardRiskExcellent = 10;
  static const int rewardRiskGood = 8;
  static const int rewardRiskMinimum = 6;
  static const int rewardRiskLow = 3;
  static const int stopTight = 5;
  static const int stopModerate = 3;
  static const int stopWide = 1;

  static const int trendMax = trendAboveEmaShort +
      trendAboveEmaMedium +
      trendAboveEmaLong +
      trendShortAboveMedium +
      trendMediumRising +
      trendShortRising;

  static const int relativeStrengthMax = rsShortStrong + rsLongStrong;

  /// The higher of the breakout setup (14) and the pullback setup (20).
  static const int setupQualityMax = pullbackAboveEma + pullbackNearEma + pullbackReversal;
  static const int breakoutMax =
      breakoutAboveLevel + breakoutStrongClose;

  static const int volumeMax = volumeStrong + volumeLiquidity + volumeExpansion;
  static const int momentumMax = momentumRsi +
      momentumAdx +
      momentumDi +
      momentumMacd +
      momentumRsiRising;
  static const int rewardRiskMax = rewardRiskExcellent + stopTight;

  static const int totalMax = trendMax +
      relativeStrengthMax +
      setupQualityMax +
      volumeMax +
      momentumMax +
      rewardRiskMax;
}
