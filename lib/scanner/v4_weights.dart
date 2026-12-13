/// Point ceilings for the V4 100-point daily score.
///
/// Mirrors the strategy tables exactly:
/// trend 20, relative strength 15, breakout 15, volume 12, momentum 12,
/// setup quality 16, reward-to-risk 10.
class V4Weights {
  const V4Weights();

  // A. Trend strength (20)
  static const int trendAboveEmaShort = 3;
  static const int trendAboveEmaMedium = 3;
  static const int trendAboveEmaLong = 3;
  static const int trendEmaShortAboveMedium = 4;
  static const int trendEmaMediumAboveLong = 3;
  static const int trendEmaShortRising = 2;
  static const int trendEmaMediumRising = 2;

  // B. Relative strength (15)
  static const int rsShortStrong = 7;
  static const int rsShortModerate = 5;
  static const int rsShortWeak = 2;
  static const int rsLongStrong = 8;
  static const int rsLongModerate = 6;
  static const int rsLongWeak = 3;

  // C. Breakout / breakdown quality (15)
  static const int breakoutConfirmed = 7;
  static const int breakoutAtrBuffer = 3;
  static const int breakoutCloseLocation = 3;
  static const int breakoutEntryNearLevel = 2;

  // D. Volume and liquidity (12)
  static const int volumeStrong = 8;
  static const int volumeGood = 6;
  static const int volumeMild = 3;
  static const int volumeLiquidity = 2;
  static const int volumeHealthyExpansion = 2;

  // E. Momentum (12)
  static const int momentumRsi = 3;
  static const int momentumAdx = 3;
  static const int momentumDi = 3;
  static const int momentumMacd = 3;

  // F. Setup quality (16)
  static const int qualityVolatilityContraction = 4;
  static const int qualityVolumeContraction = 3;
  static const int qualityCloseLocation = 3;
  static const int qualityEntryNearLevel = 3;
  static const int qualityEntryNearEma = 3;

  // G. Reward-to-risk (10)
  static const int rewardRiskExcellent = 10;
  static const int rewardRiskGood = 9;
  static const int rewardRiskFair = 8;
  static const int rewardRiskMinimum = 6;

  static const int trendMax = trendAboveEmaShort +
      trendAboveEmaMedium +
      trendAboveEmaLong +
      trendEmaShortAboveMedium +
      trendEmaMediumAboveLong +
      trendEmaShortRising +
      trendEmaMediumRising;

  static const int relativeStrengthMax = rsShortStrong + rsLongStrong;
  static const int breakoutMax = breakoutConfirmed +
      breakoutAtrBuffer +
      breakoutCloseLocation +
      breakoutEntryNearLevel;
  static const int volumeMax = volumeStrong + volumeLiquidity + volumeHealthyExpansion;
  static const int momentumMax =
      momentumRsi + momentumAdx + momentumDi + momentumMacd;
  static const int qualityMax = qualityVolatilityContraction +
      qualityVolumeContraction +
      qualityCloseLocation +
      qualityEntryNearLevel +
      qualityEntryNearEma;
  static const int rewardRiskMax = rewardRiskExcellent;

  static const int totalMax = trendMax +
      relativeStrengthMax +
      breakoutMax +
      volumeMax +
      momentumMax +
      qualityMax +
      rewardRiskMax;
}
