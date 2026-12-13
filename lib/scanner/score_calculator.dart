import '../models/scan_result.dart';
import '../models/scanner_settings.dart';
import 'indicator_calculator.dart';
import 'v4_weights.dart';

/// A rating of one 0-1 ratio into a named tier, used for testable thresholds.
String describeRatio(double? value, {int decimals = 2}) =>
    value == null ? 'n/a' : '${value.toStringAsFixed(decimals)}x';

/// Score plus its mandatory filters, setup and explanation for one direction.
class ScoreEvaluation {
  const ScoreEvaluation({
    required this.direction,
    required this.score,
    required this.factors,
    required this.filters,
    this.setup,
  });

  final ScanDirection direction;
  final int score;
  final List<ScoreFactor> factors;
  final List<FilterCheck> filters;
  final TradeSetup? setup;

  bool get passesFilters => filters.every((FilterCheck f) => f.passed);

  List<FilterCheck> get failedFilters =>
      filters.where((FilterCheck f) => !f.passed).toList();

  List<String> get failedFilterDetails =>
      failedFilters.map((FilterCheck f) => '${f.label}: ${f.detail}').toList();

  /// Score factors ordered by weight, for display.
  List<ScoreFactor> get sortedFactors => List<ScoreFactor>.of(factors)
    ..sort((ScoreFactor a, ScoreFactor b) => b.max.compareTo(a.max));
}

/// V4 daily BUY/SELL scorer.
///
/// Every rule is computed from completed daily candles only. The scorer is pure:
/// the same call produces the live signal and the backtest decision.
///
/// BUY blocks (total 100): trend 20, relative strength 15, breakout 15,
/// volume and liquidity 12, momentum 12, setup quality 16, reward-to-risk 10.
/// The SELL model mirrors the evidence and is never `100 - buyScore`.
class ScoreCalculator {
  const ScoreCalculator._();

  static ScoreEvaluation evaluate({
    required IndicatorSnapshot snapshot,
    required ScannerSettings settings,
    required ScanDirection direction,
    double? entryOverride,
    double? sectorStrength,
  }) {
    final bool isBuy = direction == ScanDirection.buy;
    final List<FilterCheck> filters = <FilterCheck>[];
    final List<ScoreFactor> factors = <ScoreFactor>[];

    final double? emaShort = snapshot.emaShort;
    final double? emaMedium = snapshot.emaMedium;
    final double? emaLong = snapshot.emaLong;
    final double? atr = snapshot.atr;
    final double? priorHigh = snapshot.priorHigh;
    final double? priorLow = snapshot.priorLow;
    final double? relVolume = snapshot.relativeVolume;
    final double? rsi = snapshot.rsi;
    final MacdValues? macd = snapshot.macd;
    final AdxValues? adx = snapshot.adx;

    // ---- A. Trend strength (20) ------------------------------------------
    final bool aboveShort = emaShort != null &&
        (isBuy ? snapshot.close > emaShort : snapshot.close < emaShort);
    final bool aboveMedium = emaMedium != null &&
        (isBuy ? snapshot.close > emaMedium : snapshot.close < emaMedium);
    final bool aboveLong = emaLong != null &&
        (isBuy ? snapshot.close > emaLong : snapshot.close < emaLong);
    final bool shortAboveMedium = emaShort != null &&
        emaMedium != null &&
        (isBuy ? emaShort > emaMedium : emaShort < emaMedium);
    final bool mediumAboveLong = emaMedium != null &&
        emaLong != null &&
        (isBuy ? emaMedium > emaLong : emaMedium < emaLong);
    final bool shortSlopeOk =
        isBuy ? snapshot.emaShortRising : snapshot.emaShortFalling;
    final bool mediumSlopeOk =
        isBuy ? snapshot.emaMediumRising : snapshot.emaMediumFalling;

    int trendPoints = 0;
    if (aboveShort) trendPoints += V4Weights.trendAboveEmaShort;
    if (aboveMedium) trendPoints += V4Weights.trendAboveEmaMedium;
    if (aboveLong) trendPoints += V4Weights.trendAboveEmaLong;
    if (shortAboveMedium) trendPoints += V4Weights.trendEmaShortAboveMedium;
    if (mediumAboveLong) trendPoints += V4Weights.trendEmaMediumAboveLong;
    if (shortSlopeOk) trendPoints += V4Weights.trendEmaShortRising;
    if (mediumSlopeOk) trendPoints += V4Weights.trendEmaMediumRising;

    factors.add(ScoreFactor(
      key: 'trend',
      label: 'Trend strength',
      earned: trendPoints,
      max: V4Weights.trendMax,
      passed: trendPoints == V4Weights.trendMax,
      note: 'Price ${_state(aboveShort, isBuy)} EMA${settings.emaShort}, '
          '${_state(aboveMedium, isBuy)} EMA${settings.emaMedium}, '
          '${_state(aboveLong, isBuy)} EMA${settings.emaLong}; '
          'EMA${settings.emaShort} ${_stack(shortAboveMedium, isBuy)} '
          'EMA${settings.emaMedium}, EMA${settings.emaMedium} '
          '${_stack(mediumAboveLong, isBuy)} EMA${settings.emaLong}; '
          'EMA${settings.emaShort} ${shortSlopeOk ? (isBuy ? 'rising' : 'falling') : (isBuy ? 'not rising' : 'not falling')}, '
          'EMA${settings.emaMedium} ${mediumSlopeOk ? (isBuy ? 'rising' : 'falling') : (isBuy ? 'not rising' : 'not falling')}.',
    ));
    filters.add(FilterCheck(
      key: 'trend',
      label: 'Close ${isBuy ? 'above' : 'below'} EMA${settings.emaMedium} and EMA${settings.emaLong}',
      passed: aboveMedium && aboveLong,
      detail: aboveMedium && aboveLong
          ? 'Close ${_price(snapshot.close)} is ${isBuy ? 'above' : 'below'} both long EMAs.'
          : 'Close ${_price(snapshot.close)} must be ${isBuy ? 'above' : 'below'} '
              'EMA${settings.emaMedium} (${_price(emaMedium)}) and '
              'EMA${settings.emaLong} (${_price(emaLong)}).',
    ));

    // ---- B. Relative strength (15) ---------------------------------------
    final double? rsShort = snapshot.rsShort;
    final double? rsLong = snapshot.rsLong;
    int rsShortPoints = 0;
    int rsLongPoints = 0;
    if (isBuy) {
      if (rsShort != null) {
        rsShortPoints = rsShort > 3
            ? V4Weights.rsShortStrong
            : rsShort > 1
                ? V4Weights.rsShortModerate
                : rsShort > 0
                    ? V4Weights.rsShortWeak
                    : 0;
      }
      if (rsLong != null) {
        rsLongPoints = rsLong > 5
            ? V4Weights.rsLongStrong
            : rsLong > 2
                ? V4Weights.rsLongModerate
                : rsLong > 0
                    ? V4Weights.rsLongWeak
                    : 0;
      }
    } else {
      if (rsShort != null) {
        rsShortPoints = rsShort < -3
            ? V4Weights.rsShortStrong
            : rsShort < -1
                ? V4Weights.rsShortModerate
                : rsShort < 0
                    ? V4Weights.rsShortWeak
                    : 0;
      }
      if (rsLong != null) {
        rsLongPoints = rsLong < -5
            ? V4Weights.rsLongStrong
            : rsLong < -2
                ? V4Weights.rsLongModerate
                : rsLong < 0
                    ? V4Weights.rsLongWeak
                    : 0;
      }
    }
    final int rsPoints = rsShortPoints + rsLongPoints;
    factors.add(ScoreFactor(
      key: 'relative_strength',
      label: 'Relative strength vs Nifty',
      earned: rsPoints,
      max: V4Weights.relativeStrengthMax,
      passed: rsPoints == V4Weights.relativeStrengthMax,
      note: rsShort == null || rsLong == null
          ? 'Not enough benchmark history'
          : '${_signed(rsShort)} pts over ${settings.rsShortLookback}d '
              '($rsShortPoints pts), ${_signed(rsLong)} pts over '
              '${settings.rsLongLookback}d ($rsLongPoints pts).',
    ));
    filters.add(FilterCheck(
      key: 'relative_strength',
      label: 'Positive ${settings.rsShortLookback}-day relative strength',
      passed: isBuy ? (rsShort ?? 0) > 0 : (rsShort ?? 0) < 0,
      detail: rsShort == null
          ? 'Nifty history is missing, so relative strength cannot be computed.'
          : 'Stock ${isBuy ? 'outperforms' : 'underperforms'} Nifty by '
              '${_signed(rsShort)} pts over ${settings.rsShortLookback} sessions.',
    ));

    // ---- C. Breakout / breakdown quality (15) ----------------------------
    int breakoutPoints = 0;
    bool breakoutConfirmed = false;
    double? extensionAtr;
    double extensionPct = 0;
    if (priorHigh != null && priorLow != null && atr != null && atr > 0) {
      final bool beyond = isBuy
          ? snapshot.close > priorHigh
          : snapshot.close < priorLow;
      breakoutConfirmed = beyond;
      if (beyond) breakoutPoints += V4Weights.breakoutConfirmed;

      extensionAtr = isBuy
          ? (snapshot.close - priorHigh) / atr
          : (priorLow - snapshot.close) / atr;
      extensionPct = isBuy
          ? (snapshot.close - priorHigh) / priorHigh * 100
          : (priorLow - snapshot.close) / priorLow * 100;

      if (extensionAtr >= 0.1) {
        breakoutPoints += V4Weights.breakoutAtrBuffer;
      }
      final double? closeLocation = snapshot.closeLocationValue;
      if (closeLocation != null) {
        final double quality = isBuy ? closeLocation : 1 - closeLocation;
        if (quality >= 0.75) breakoutPoints += V4Weights.breakoutCloseLocation;
      }
      if (extensionAtr >= 0 && extensionAtr <= 0.5) {
        breakoutPoints += V4Weights.breakoutEntryNearLevel;
      }
    }
    factors.add(ScoreFactor(
      key: 'breakout',
      label: isBuy ? 'Breakout quality' : 'Breakdown quality',
      earned: breakoutPoints,
      max: V4Weights.breakoutMax,
      passed: breakoutPoints == V4Weights.breakoutMax,
      note: isBuy
          ? 'Close ${_price(snapshot.close)} vs prior ${settings.breakoutLookback}-day high '
              '${_price(priorHigh)}; ${extensionAtr!.toStringAsFixed(2)} ATR beyond, '
              '${extensionPct.toStringAsFixed(2)}% above the level.'
          : 'Close ${_price(snapshot.close)} vs prior ${settings.breakoutLookback}-day low '
              '${_price(priorLow)}; ${extensionAtr!.toStringAsFixed(2)} ATR beyond, '
              '${extensionPct.toStringAsFixed(2)}% below the level.',
    ));
    filters.add(FilterCheck(
      key: 'breakout',
      label: isBuy
          ? 'Close above the previous ${settings.breakoutLookback}-session high'
          : 'Close below the previous ${settings.breakoutLookback}-session low',
      passed: breakoutConfirmed,
      detail: isBuy
          ? 'Close ${_price(snapshot.close)} vs prior high ${_price(priorHigh)}.'
          : 'Close ${_price(snapshot.close)} vs prior low ${_price(priorLow)}.',
    ));

    // ---- C2. Volatility band (mandatory filter) ---------------------------
    // A swing trade needs a stock that moves enough to reach the target and
    // not so much that the stop is a coin flip. This filter is new in schema 2.
    final double? atrPct =
        (atr != null && snapshot.close > 0) ? atr / snapshot.close * 100 : null;
    final bool volatilityOk = !settings.volatilityFilterEnabled ||
        (atrPct != null &&
            atrPct >= settings.minAtrPct &&
            atrPct <= settings.maxAtrPct);
    filters.add(FilterCheck(
      key: 'volatility',
      label: 'ATR between ${settings.minAtrPct.toStringAsFixed(1)}% and '
          '${settings.maxAtrPct.toStringAsFixed(1)}% of price',
      passed: volatilityOk,
      detail: !settings.volatilityFilterEnabled
          ? 'Volatility filter is switched off.'
          : atrPct == null
              ? 'ATR is unavailable.'
              : 'ATR ${_price(atr)} is ${atrPct.toStringAsFixed(2)}% of the close '
                  '${_price(snapshot.close)}.',
    ));

    // ---- D. Volume and liquidity (12) ------------------------------------
    int volumePoints = 0;
    if (relVolume != null) {
      if (relVolume >= settings.volumeStrongMultiplier) {
        volumePoints = V4Weights.volumeStrong;
      } else if (relVolume >= settings.volumeMultiplier) {
        volumePoints = V4Weights.volumeGood;
      } else if (relVolume >= 1.2) {
        volumePoints = V4Weights.volumeMild;
      }
    }
    final double? tradedValue = snapshot.averageTradedValue;
    final bool liquidityOk = !settings.liquidityEnabled ||
        ((tradedValue ?? 0) >= settings.minAverageTradedValue &&
            (snapshot.averageVolume ?? 0) >= settings.minAverageVolume);
    if (liquidityOk) volumePoints += V4Weights.volumeLiquidity;
    final bool healthyExpansion = relVolume != null &&
        relVolume >= 1.2 &&
        relVolume <= 3.0 &&
        !snapshot.abnormalVolumeSpike;
    if (healthyExpansion) volumePoints += V4Weights.volumeHealthyExpansion;

    factors.add(ScoreFactor(
      key: 'volume',
      label: 'Volume and liquidity',
      earned: volumePoints,
      max: V4Weights.volumeMax,
      passed: volumePoints == V4Weights.volumeMax,
      note: relVolume == null
          ? 'No ${settings.volumeLookback}-session volume average available'
          : 'Signal volume ${describeRatio(relVolume)} the '
              '${settings.volumeLookback}-session average; 20-day average traded value '
              '${_rupees(tradedValue)}; '
              '${healthyExpansion ? 'healthy expansion' : snapshot.abnormalVolumeSpike ? 'one-off spike' : 'no healthy expansion'}.',
    ));
    filters.add(FilterCheck(
      key: 'volume',
      label:
          'Volume at least ${settings.volumeMultiplier.toStringAsFixed(2)}x the average',
      passed: relVolume != null && relVolume >= settings.volumeMultiplier,
      detail: relVolume == null
          ? 'Volume average is unavailable.'
          : '${describeRatio(relVolume)} of the ${settings.volumeLookback}-session average '
              '(needs ${settings.volumeMultiplier.toStringAsFixed(2)}x).',
    ));
    filters.add(FilterCheck(
      key: 'liquidity',
      label: 'Sufficient liquidity',
      passed: liquidityOk,
      detail: !settings.liquidityEnabled
          ? 'Liquidity filter is switched off.'
          : '20-day average traded value ${_rupees(tradedValue)}, average volume '
              '${_compact(snapshot.averageVolume)} shares (minimum '
              '${_rupees(settings.minAverageTradedValue)} and '
              '${_compact(settings.minAverageVolume)} shares).',
    ));

    // ---- E. Momentum (12) -------------------------------------------------
    final double rsiGateLow = isBuy ? settings.rsiGateMin : settings.rsiSellGateMin;
    final double rsiGateHigh = isBuy ? settings.rsiGateMax : settings.rsiSellGateMax;
    // The scoring band must not be narrower than the mandatory RSI filter.
    // A breakout often closes with RSI in the upper part of the allowed band
    // (for example 70-75), and the old 52-68 band took its points away even
    // though the filter accepted it.
    final bool rsiScoreOk =
        rsi != null && rsi >= rsiGateLow && rsi <= rsiGateHigh;
    final bool adxRising = snapshot.adxRising;
    // ADX is a lagging indicator and often dips on the first day of a fresh
    // breakout. Points now follow the mandatory ADX filter, so a setup the
    // filter accepts always keeps its points; the rising flag is shown only.
    final bool adxPointsOk = adx != null && adx.adx >= settings.adxThreshold;
    final bool diOk = adx != null &&
        (isBuy ? adx.plusDi > adx.minusDi : adx.minusDi > adx.plusDi);
    final bool macdOk =
        macd != null && (isBuy ? macd.isBullish : macd.isBearish);

    int momentumPoints = 0;
    if (rsiScoreOk) momentumPoints += V4Weights.momentumRsi;
    if (adxPointsOk) momentumPoints += V4Weights.momentumAdx;
    if (diOk) momentumPoints += V4Weights.momentumDi;
    if (macdOk) momentumPoints += V4Weights.momentumMacd;

    factors.add(ScoreFactor(
      key: 'momentum',
      label: 'Momentum',
      earned: momentumPoints,
      max: V4Weights.momentumMax,
      passed: momentumPoints == V4Weights.momentumMax,
      note: rsi == null || macd == null || adx == null
          ? 'Momentum indicators are not ready'
          : 'RSI ${rsi.toStringAsFixed(1)} (target '
              '${rsiGateLow.toStringAsFixed(0)}-${rsiGateHigh.toStringAsFixed(0)}), '
              'ADX ${adx.adx.toStringAsFixed(1)} '
              '(needs ${settings.adxThreshold.toStringAsFixed(0)}, '
              '${adxRising ? 'rising' : 'not rising'}), '
              '+DI ${adx.plusDi.toStringAsFixed(1)} / -DI ${adx.minusDi.toStringAsFixed(1)}, '
              'MACD ${macdOk ? (isBuy ? 'above signal' : 'below signal') : 'not confirmed'} '
              '(histogram ${macd.histogram.toStringAsFixed(2)}).',
    ));
    filters.add(FilterCheck(
      key: 'rsi',
      label: 'RSI between ${rsiGateLow.toStringAsFixed(0)} and '
          '${rsiGateHigh.toStringAsFixed(0)}',
      passed: rsi != null && rsi >= rsiGateLow && rsi <= rsiGateHigh,
      detail: rsi == null
          ? 'RSI is unavailable.'
          : 'RSI ${rsi.toStringAsFixed(1)}.',
    ));
    filters.add(FilterCheck(
      key: 'adx',
      label: 'ADX at least ${settings.adxThreshold.toStringAsFixed(0)}',
      passed: adx != null && adx.adx >= settings.adxThreshold,
      detail: adx == null
          ? 'ADX is unavailable.'
          : 'ADX ${adx.adx.toStringAsFixed(1)} '
              '(${adxRising ? 'rising' : 'not rising'}).',
    ));
    filters.add(FilterCheck(
      key: 'di',
      label: isBuy ? '+DI above -DI' : '-DI above +DI',
      passed: diOk,
      detail: adx == null
          ? 'Directional indicators are unavailable.'
          : '+DI ${adx.plusDi.toStringAsFixed(1)}, -DI ${adx.minusDi.toStringAsFixed(1)}.',
    ));

    // ---- F. Setup quality (16) -------------------------------------------
    final double? contractionAtr = snapshot.atrContraction;
    final double? contractionRange = snapshot.rangeCompression;
    final bool hasContractionData =
        contractionAtr != null || contractionRange != null;
    final bool volatilityContraction = (contractionAtr != null &&
            contractionAtr <= 0.85) ||
        (contractionRange != null && contractionRange <= 0.75);
    final double? baseVolume = snapshot.baseVolumeRatio;
    final bool volumeContraction = baseVolume != null && baseVolume <= 0.85;
    final double? closeLocation = snapshot.closeLocationValue;
    final double? closeQuality =
        closeLocation == null ? null : (isBuy ? closeLocation : 1 - closeLocation);
    final bool strongClose = closeQuality != null && closeQuality >= 0.75;
    final bool entryNearLevel =
        breakoutConfirmed && extensionPct >= 0 && extensionPct <= 3.0;
    final double? distancePct = snapshot.distanceFromEmaShortPct;
    final double? emaExtensionPct =
        distancePct == null ? null : (isBuy ? distancePct : -distancePct);
    // A stock breaking to a 20-session high is often 6-8% above EMA20. The old
    // 5% limit made a valid breakout lose these points on almost every scan, so
    // the limit now allows the entry up to 8% above the short EMA.
    final bool entryNearEma =
        emaExtensionPct != null && emaExtensionPct >= 0 && emaExtensionPct <= 8.0;

    int qualityPoints = 0;
    // Points are only awarded when the history needed for the check exists.
    if (hasContractionData && volatilityContraction) {
      qualityPoints += V4Weights.qualityVolatilityContraction;
    }
    if (volumeContraction) {
      qualityPoints += V4Weights.qualityVolumeContraction;
    }
    if (strongClose) qualityPoints += V4Weights.qualityCloseLocation;
    if (entryNearLevel) qualityPoints += V4Weights.qualityEntryNearLevel;
    if (entryNearEma) qualityPoints += V4Weights.qualityEntryNearEma;

    factors.add(ScoreFactor(
      key: 'setup_quality',
      label: 'Setup quality',
      earned: qualityPoints,
      max: V4Weights.qualityMax,
      passed: qualityPoints == V4Weights.qualityMax,
      note: 'ATR ${describeRatio(contractionAtr)} of 40 sessions ago '
          '(<= 0.85 scores), range ${describeRatio(contractionRange)} of 60 '
          '(<= 0.75 scores); base volume ${describeRatio(baseVolume)} of the '
          '50-session average (<= 0.85 scores); close at '
          '${_percent(closeQuality)} of the bar range; entry '
          '${_signed(extensionPct)}% beyond the level (0-3% scores) and '
                        '${_signed(emaExtensionPct)}% from EMA${settings.emaShort} '
              '(0-8% scores).',
    ));

    // ---- G. Setup and reward-to-risk (10) --------------------------------
    final TradeSetup? setup = buildSetup(
      snapshot,
      settings,
      direction,
      entryOverride: entryOverride,
    );
    int rrPoints = 0;
    if (setup != null) {
      final double rr = setup.rewardRisk;
      rrPoints = rr >= 3.0
          ? V4Weights.rewardRiskExcellent
          : rr >= 2.5
              ? V4Weights.rewardRiskGood
              : rr >= 2.2
                  ? V4Weights.rewardRiskFair
                  : rr >= 2.0
                      ? V4Weights.rewardRiskMinimum
                      : 0;
    }
    factors.add(ScoreFactor(
      key: 'reward_risk',
      label: 'Reward-to-risk',
      earned: rrPoints,
      max: V4Weights.rewardRiskMax,
      passed: setup != null && setup.rewardRisk >= settings.minRewardRisk,
      note: setup == null
          ? 'No valid stop and target for this setup.'
          : '${setup.rewardRisk.toStringAsFixed(2)}R to target ${_price(setup.target)} '
              'from entry ${_price(setup.entry)} with stop ${_price(setup.stop)}.',
    ));
    final bool rrOk = setup != null && setup.rewardRisk >= settings.minRewardRisk;
    filters.add(FilterCheck(
      key: 'reward_risk',
      label:
          'Reward-to-risk at least ${settings.minRewardRisk.toStringAsFixed(1)}R',
      passed: rrOk,
      detail: setup == null
          ? 'No valid structure stop and target; the trade cannot be sized.'
          : '${setup.rewardRisk.toStringAsFixed(2)}R '
              '(entry ${_price(setup.entry)}, stop ${_price(setup.stop)}, '
              'target ${_price(setup.target)}).',
    ));
    filters.add(FilterCheck(
      key: 'risk_distance',
      label:
          'Stop distance within ${settings.maxStopDistancePct.toStringAsFixed(1)}%',
      passed: setup != null &&
          setup.risk <= setup.entry * settings.maxStopDistancePct / 100,
      detail: setup == null
          ? 'No stop is available.'
          : 'Stop is ${(setup.risk / setup.entry * 100).toStringAsFixed(2)}% '
              'from the entry.',
    ));

    // ---- Market regime and sector context --------------------------------
    final String regime = snapshot.benchmarkRegime;
    bool regimeOk;
    String regimeDetail;
    if (settings.marketFilterEnabled) {
      regimeOk = isBuy ? regime == 'bullish' : regime == 'bearish';
      regimeDetail = 'Strict filter: Nifty must be '
          '${isBuy ? 'bullish' : 'bearish'} (now: $regime).';
    } else if (settings.marketRegimeFilterEnabled) {
      regimeOk = isBuy ? regime != 'bearish' : regime != 'bullish';
      regimeDetail = isBuy
          ? 'Nifty must not be strongly bearish (now: $regime).'
          : 'Nifty must not be strongly bullish (now: $regime).';
    } else {
      regimeOk = true;
      regimeDetail = 'Market regime filter is switched off (now: $regime).';
    }
    filters.add(FilterCheck(
      key: 'market_regime',
      label: 'Market regime supports the trade',
      passed: regimeOk,
      detail: regimeDetail,
    ));

    if (sectorStrength != null) {
      final bool sectorOk = isBuy ? sectorStrength > 0 : sectorStrength < 0;
      filters.add(FilterCheck(
        key: 'sector',
        label: isBuy
            ? 'Sector stronger than Nifty'
            : 'Sector weaker than Nifty',
        passed: !settings.sectorFilterEnabled || sectorOk,
        detail: 'Sector 20-session relative strength '
            '${_signed(sectorStrength)} pts'
            '${settings.sectorFilterEnabled ? ' (filter on)' : ' (context only)'}.',
      ));
    }

    final int score =
        factors.fold<int>(0, (int sum, ScoreFactor f) => sum + f.earned);
    return ScoreEvaluation(
      direction: direction,
      score: score,
      factors: factors,
      filters: filters,
      setup: setup,
    );
  }

  /// Structure stop plus a realistic target.
  ///
  /// * entry  = the confirmed 1H close when supplied, otherwise the daily close
  /// * stop   = beyond the recent swing and the broken level, plus 0.5 ATR
  /// * target = the nearest major resistance/support from the prior 120
  ///            sessions, or a measured move when no level is available
  /// * setups wider than `maxStopDistancePct` of the entry are rejected
  static TradeSetup? buildSetup(
    IndicatorSnapshot snapshot,
    ScannerSettings settings,
    ScanDirection direction, {
    double? entryOverride,
  }) {
    final double? atr = snapshot.atr;
    final double entry = entryOverride ?? snapshot.close;
    if (atr == null || atr <= 0 || entry <= 0) return null;
    final bool isBuy = direction == ScanDirection.buy;
    final double? priorHigh = snapshot.priorHigh;
    final double? priorLow = snapshot.priorLow;
    final double level = isBuy ? (priorHigh ?? 0) : (priorLow ?? 0);
    if (level <= 0) return null;
    final double? swing = isBuy ? snapshot.swingLow : snapshot.swingHigh;
    if (settings.requireStructureStop && swing == null) return null;

    final double stop;
    if (isBuy) {
      final double support = swing == null ? level : (swing < level ? swing : level);
      stop = support - atr * 0.5;
    } else {
      // For a breakdown the stop sits above both the broken level and the swing high.
      final double swingHigh = swing ?? level;
      final double resistance = swingHigh > level ? swingHigh : level;
      stop = resistance + atr * 0.5;
    }

    final double risk = isBuy ? entry - stop : stop - entry;
    if (risk <= 0 || risk > entry * settings.maxStopDistancePct / 100) {
      return null;
    }

    final double range = (priorHigh ?? entry) - (priorLow ?? entry);
    final double measuredMove = range > 0 ? range : risk * 2;
    final double? structure =
        isBuy ? snapshot.structureHigh : snapshot.structureLow;
    double target;
    if (isBuy) {
      target = structure != null && structure > entry * 1.001
          ? structure
          : entry + measuredMove * 1.5;
      final double cap = entry + risk * 6;
      if (target > cap) target = cap;
    } else {
      target = structure != null && structure < entry * 0.999
          ? structure
          : entry - measuredMove * 1.5;
      final double floor = entry - risk * 6;
      if (target < floor) target = floor;
      if (target <= 0) return null;
    }
    if (isBuy ? target <= entry : target >= entry) return null;

    double? target2;
    if (settings.target2Enabled) {
      target2 = isBuy ? target + risk : target - risk;
      if (target2 <= 0 || (isBuy && target2 <= target) || (!isBuy && target2 >= target)) {
        target2 = null;
      }
    }
    return TradeSetup(
      entry: entry,
      stop: stop,
      target: target,
      atr: atr,
      range: range,
      target2: target2,
      entrySource: entryOverride == null ? 'daily close' : 'confirmed 1H close',
      structureLevel: level,
    );
  }

  static String _state(bool above, bool isBuy) =>
      above ? (isBuy ? 'above' : 'below') : (isBuy ? 'below' : 'above');

  static String _stack(bool ok, bool isBuy) =>
      ok ? (isBuy ? 'above' : 'below') : (isBuy ? 'below' : 'above');

  static String _price(double? value) =>
      value == null ? 'n/a' : value.toStringAsFixed(2);

  static String _signed(double? value) => value == null
      ? 'n/a'
      : '${value >= 0 ? '+' : ''}${value.toStringAsFixed(1)}';

  static String _percent(double? value) =>
      value == null ? 'n/a' : '${(value * 100).toStringAsFixed(0)}%';

  static String _rupees(double? value) => value == null
      ? 'n/a'
      : value >= 10000000
          ? '₹${(value / 10000000).toStringAsFixed(2)} cr'
          : '₹${(value / 100000).toStringAsFixed(2)} lakh';

  static String _compact(double? value) => value == null
      ? 'n/a'
      : value >= 10000000
          ? '${(value / 10000000).toStringAsFixed(2)} cr'
          : value >= 100000
              ? '${(value / 100000).toStringAsFixed(2)} lakh'
              : value.toStringAsFixed(0);
}
