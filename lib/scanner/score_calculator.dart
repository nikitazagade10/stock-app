import 'dart:math' as math;

import '../models/scan_result.dart';
import '../models/scanner_settings.dart';
import 'indicator_calculator.dart';
import 'strategy_weights.dart';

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
    this.setupType,
  });

  final ScanDirection direction;
  final int score;
  final List<ScoreFactor> factors;
  final List<FilterCheck> filters;
  final TradeSetup? setup;

  /// `Breakout` or `Pullback`, whichever setup scored higher.
  final String? setupType;

  bool get passesFilters => filters.every((FilterCheck f) => f.passed);

  List<FilterCheck> get failedFilters =>
      filters.where((FilterCheck f) => !f.passed).toList();

  List<String> get failedFilterDetails =>
      failedFilters.map((FilterCheck f) => '${f.label}: ${f.detail}').toList();

  /// Score factors ordered by weight, for display.
  List<ScoreFactor> get sortedFactors => List<ScoreFactor>.of(factors)
    ..sort((ScoreFactor a, ScoreFactor b) => b.max.compareTo(a.max));
}

/// V6 daily BUY/SELL scorer.
///
/// Every rule is computed from completed daily candles only. The scorer is pure:
/// the same call produces the live signal and the backtest decision.
///
/// BUY blocks (total 100): trend 25, relative strength 15, setup quality 20,
/// volume and liquidity 10, momentum 15, reward-to-risk 15.
/// The SELL model mirrors the evidence and is never `100 - buyScore`.
class ScoreCalculator {
  const ScoreCalculator._();

  /// RSI band that earns full daily momentum points (BUY).
  static const double rsiScoreMin = 50;
  static const double rsiScoreMax = 70;
  static const double rsiScoreSellMin = 30;
  static const double rsiScoreSellMax = 50;

  /// Wider RSI band that earns half momentum points (BUY: 45-50 and 70-75,
  /// SELL: 25-30 and 50-55).
  static const double rsiPartialMin = 45;
  static const double rsiPartialMax = 75;
  static const double rsiSellPartialMin = 25;
  static const double rsiSellPartialMax = 55;

  /// Relative volume above this earns the lowest volume band.
  static const double volumeAboveAverage = 1.0;

  /// RSI is a score point only in V6, never a mandatory filter.
  /// ADX, DI direction and relative volume are score points only too.

  /// Close location that counts as a strong close (upper 30% of the bar).
  static const double strongCloseThreshold = 0.70;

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

    // ---- A. Trend strength (25) ------------------------------------------
    final bool aboveShort = emaShort != null &&
        (isBuy ? snapshot.close > emaShort : snapshot.close < emaShort);
    final bool aboveMedium = emaMedium != null &&
        (isBuy ? snapshot.close > emaMedium : snapshot.close < emaMedium);
    final bool aboveLong = emaLong != null &&
        (isBuy ? snapshot.close > emaLong : snapshot.close < emaLong);
    final bool shortAboveMedium = emaShort != null &&
        emaMedium != null &&
        (isBuy ? emaShort > emaMedium : emaShort < emaMedium);
    final bool shortSlopeOk =
        isBuy ? snapshot.emaShortRising : snapshot.emaShortFalling;
    final bool mediumSlopeOk =
        isBuy ? snapshot.emaMediumRising : snapshot.emaMediumFalling;

    int trendPoints = 0;
    if (aboveShort) trendPoints += StrategyWeights.trendAboveEmaShort;
    if (aboveMedium) trendPoints += StrategyWeights.trendAboveEmaMedium;
    if (aboveLong) trendPoints += StrategyWeights.trendAboveEmaLong;
    if (shortAboveMedium) trendPoints += StrategyWeights.trendShortAboveMedium;
    if (mediumSlopeOk) trendPoints += StrategyWeights.trendMediumRising;
    if (shortSlopeOk) trendPoints += StrategyWeights.trendShortRising;

    factors.add(ScoreFactor(
      key: 'trend',
      label: 'Trend strength',
      earned: trendPoints,
      max: StrategyWeights.trendMax,
      passed: trendPoints == StrategyWeights.trendMax,
      note: 'Price ${_state(aboveShort, isBuy)} EMA${settings.emaShort}, '
          '${_state(aboveMedium, isBuy)} EMA${settings.emaMedium}, '
          '${_state(aboveLong, isBuy)} EMA${settings.emaLong}; '
          'EMA${settings.emaShort} ${_stack(shortAboveMedium, isBuy)} '
          'EMA${settings.emaMedium}; '
          'EMA${settings.emaShort} '
          '${shortSlopeOk ? (isBuy ? 'rising' : 'falling') : (isBuy ? 'not rising' : 'not falling')}, '
          'EMA${settings.emaMedium} '
          '${mediumSlopeOk ? (isBuy ? 'rising' : 'falling') : (isBuy ? 'not rising' : 'not falling')}.',
    ));
    filters.add(FilterCheck(
      key: 'ema_medium',
      label: 'Close ${isBuy ? 'above' : 'below'} EMA${settings.emaMedium}',
      passed: aboveMedium,
      detail: aboveMedium
          ? 'Close ${_price(snapshot.close)} is ${isBuy ? 'above' : 'below'} '
              'EMA${settings.emaMedium} (${_price(emaMedium)}).'
          : 'Close ${_price(snapshot.close)} must be ${isBuy ? 'above' : 'below'} '
              'EMA${settings.emaMedium} (${_price(emaMedium)}).',
    ));
    filters.add(FilterCheck(
      key: 'ema_long',
      label: 'Close ${isBuy ? 'above' : 'below'} EMA${settings.emaLong}',
      passed: aboveLong,
      detail: aboveLong
          ? 'Close ${_price(snapshot.close)} is ${isBuy ? 'above' : 'below'} '
              'EMA${settings.emaLong} (${_price(emaLong)}).'
          : 'Close ${_price(snapshot.close)} must be ${isBuy ? 'above' : 'below'} '
              'EMA${settings.emaLong} (${_price(emaLong)}).',
    ));

    // ---- B. Relative strength (15) ---------------------------------------
    final double? rsShort = snapshot.rsShort;
    final double? rsLong = snapshot.rsLong;
    int rsShortPoints = 0;
    int rsLongPoints = 0;
    if (rsShort != null) {
      if (isBuy) {
        rsShortPoints = rsShort > 3
            ? StrategyWeights.rsShortStrong
            : rsShort > 1
                ? StrategyWeights.rsShortModerate
                : rsShort > 0
                    ? StrategyWeights.rsShortWeak
                    : 0;
      } else {
        rsShortPoints = rsShort < -3
            ? StrategyWeights.rsShortStrong
            : rsShort < -1
                ? StrategyWeights.rsShortModerate
                : rsShort < 0
                    ? StrategyWeights.rsShortWeak
                    : 0;
      }
    }
    if (rsLong != null) {
      if (isBuy) {
        rsLongPoints = rsLong > 5
            ? StrategyWeights.rsLongStrong
            : rsLong > 2
                ? StrategyWeights.rsLongModerate
                : rsLong > 0
                    ? StrategyWeights.rsLongWeak
                    : 0;
      } else {
        rsLongPoints = rsLong < -5
            ? StrategyWeights.rsLongStrong
            : rsLong < -2
                ? StrategyWeights.rsLongModerate
                : rsLong < 0
                    ? StrategyWeights.rsLongWeak
                    : 0;
      }
    }
    final int rsPoints = rsShortPoints + rsLongPoints;
    factors.add(ScoreFactor(
      key: 'relative_strength',
      label: 'Relative strength vs Nifty',
      earned: rsPoints,
      max: StrategyWeights.relativeStrengthMax,
      passed: rsPoints == StrategyWeights.relativeStrengthMax,
      note: rsShort == null || rsLong == null
          ? 'Not enough benchmark history'
          : '${_signed(rsShort)} pts over ${settings.rsShortLookback}d '
              '($rsShortPoints pts), ${_signed(rsLong)} pts over '
              '${settings.rsLongLookback}d ($rsLongPoints pts).',
    ));
    filters.add(FilterCheck(
      key: 'relative_strength',
      label: '${isBuy ? 'Positive' : 'Negative'} '
          '${settings.rsShortLookback}-day relative strength',
      passed: isBuy ? (rsShort ?? 0) > 0 : (rsShort ?? 0) < 0,
      detail: rsShort == null
          ? 'Nifty history is missing, so relative strength cannot be computed.'
          : 'Stock ${isBuy ? 'outperforms' : 'underperforms'} Nifty by '
              '${_signed(rsShort)} pts over ${settings.rsShortLookback} sessions.',
    ));

    // ---- C. Setup quality (20) -------------------------------------------
    // Breakout and pullback are scored separately; the higher score is used.
    final double? closeLocation = snapshot.closeLocationValue;
    final double? closeQuality =
        closeLocation == null ? null : (isBuy ? closeLocation : 1 - closeLocation);

    int breakoutPoints = 0;
    bool nearLevel = false;
    double? extensionPct;
    if (priorHigh != null && priorLow != null) {
      final double tolerance = settings.breakoutTolerancePct / 100;
      nearLevel = isBuy
          ? snapshot.close >= priorHigh * (1 - tolerance)
          : snapshot.close <= priorLow * (1 + tolerance);
      final bool beyond = isBuy
          ? snapshot.close > priorHigh
          : snapshot.close < priorLow;
      if (beyond) {
        breakoutPoints += StrategyWeights.breakoutAboveLevel;
      } else if (nearLevel) {
        breakoutPoints += StrategyWeights.breakoutNearLevel;
      }
      if (closeQuality != null &&
          closeQuality >= strongCloseThreshold) {
        breakoutPoints += StrategyWeights.breakoutStrongClose;
      }
      extensionPct = isBuy
          ? (snapshot.close - priorHigh) / priorHigh * 100
          : (priorLow - snapshot.close) / priorLow * 100;
    }

    final bool aboveEmaMedium = emaMedium != null &&
        (isBuy ? snapshot.close > emaMedium : snapshot.close < emaMedium);
    final double? distanceShort = snapshot.distanceFromEmaShortPct;
    final double? distanceMedium = snapshot.distanceFromEmaMediumPct;
    final bool nearEmaShort = distanceShort != null &&
        distanceShort.abs() <= settings.pullbackNearEmaShortPct;
    final bool nearEmaMedium = distanceMedium != null &&
        distanceMedium.abs() <= settings.pullbackNearEmaMediumPct;
    final bool nearEma = nearEmaShort || nearEmaMedium;
    final bool reversal =
        isBuy ? snapshot.bullishReversal : snapshot.bearishReversal;

    int pullbackPoints = 0;
    if (aboveEmaMedium) pullbackPoints += StrategyWeights.pullbackAboveEma;
    if (nearEma) pullbackPoints += StrategyWeights.pullbackNearEma;
    if (reversal) pullbackPoints += StrategyWeights.pullbackReversal;

    final int setupPoints = math.min(
      math.max(breakoutPoints, pullbackPoints),
      StrategyWeights.setupQualityMax,
    );
    final String setupType =
        pullbackPoints > breakoutPoints ? 'Pullback' : 'Breakout';
    factors.add(ScoreFactor(
      key: 'setup_quality',
      label: 'Setup quality',
      earned: setupPoints,
      max: StrategyWeights.setupQualityMax,
      passed: setupPoints >= StrategyWeights.setupQualityMax,
      note: 'Breakout ${breakoutPoints}pts (close ${_price(snapshot.close)} vs '
          'prior ${settings.breakoutLookback}-day high ${_price(priorHigh)}, '
          '${extensionPct == null ? 'no level' : '${_signed(extensionPct)}% beyond'}, '
          'close at ${_percent(closeQuality)} of the bar). '
          'Pullback ${pullbackPoints}pts (above EMA${settings.emaMedium}: '
          '${aboveEmaMedium ? 'yes' : 'no'}, '
          '${_signed(distanceShort)}% from EMA${settings.emaShort}, '
          '${_signed(distanceMedium)}% from EMA${settings.emaMedium}, '
          'reversal candle: ${reversal ? 'yes' : 'no'}). '
          '$setupType setup used.',
    ));

    // ---- C2. Volatility band (mandatory filter) ---------------------------
    final double? atrPct =
        (atr != null && snapshot.close > 0) ? atr / snapshot.close * 100 : null;
    final bool volatilityOk = !settings.volatilityFilterEnabled ||
        (atrPct != null &&
            atrPct >= settings.minAtrPct &&
            atrPct <= settings.maxAtrPct + 1e-9);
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

    // ---- D. Volume and liquidity (10) ------------------------------------
    int volumePoints = 0;
    if (relVolume != null) {
      if (relVolume >= settings.volumeStrongMultiplier) {
        volumePoints += StrategyWeights.volumeStrong;
      } else if (relVolume >= settings.volumeMultiplier) {
        volumePoints += StrategyWeights.volumeGood;
      } else if (relVolume > volumeAboveAverage) {
        volumePoints += StrategyWeights.volumeAboveAverage;
      }
    }
    final double? tradedValue = snapshot.averageTradedValue;
    final bool tradedValueOk = !settings.liquidityEnabled ||
        (tradedValue ?? 0) >= settings.minAverageTradedValue;
    final bool averageVolumeOk = !settings.liquidityEnabled ||
        (snapshot.averageVolume ?? 0) >= settings.minAverageVolume;
    final bool liquidityOk = tradedValueOk && averageVolumeOk;
    if (liquidityOk) volumePoints += StrategyWeights.volumeLiquidity;
    if (snapshot.volumeAbovePrevious) {
      volumePoints += StrategyWeights.volumeExpansion;
    }

    factors.add(ScoreFactor(
      key: 'volume',
      label: 'Volume and liquidity',
      earned: volumePoints,
      max: StrategyWeights.volumeMax,
      passed: volumePoints == StrategyWeights.volumeMax,
      note: relVolume == null
          ? 'No ${settings.volumeLookback}-session volume average available'
          : 'Signal volume ${describeRatio(relVolume)} the '
              '${settings.volumeLookback}-session average; 20-day average traded '
              'value ${_rupees(tradedValue)}; volume '
              '${snapshot.volumeAbovePrevious ? 'higher' : 'not higher'} than the '
              'previous session.',
    ));
    // Relative volume is a score point only in V6, never a mandatory filter.
    filters.add(FilterCheck(
      key: 'liquidity_value',
      label: 'Average traded value at least '
          '${_rupees(settings.minAverageTradedValue)}',
      passed: tradedValueOk,
      detail: !settings.liquidityEnabled
          ? 'Liquidity filter is switched off.'
          : '20-day average traded value ${_rupees(tradedValue)}.',
    ));
    filters.add(FilterCheck(
      key: 'liquidity_volume',
      label: 'Average volume at least '
          '${_compact(settings.minAverageVolume)} shares',
      passed: averageVolumeOk,
      detail: !settings.liquidityEnabled
          ? 'Liquidity filter is switched off.'
          : '20-day average volume ${_compact(snapshot.averageVolume)} shares.',
    ));

    // ---- E. Momentum (15) -------------------------------------------------
    final double rsiLow = isBuy ? rsiScoreMin : rsiScoreSellMin;
    final double rsiHigh = isBuy ? rsiScoreMax : rsiScoreSellMax;
    final double rsiPartialLow =
        isBuy ? rsiPartialMin : rsiSellPartialMin;
    final double rsiPartialHigh =
        isBuy ? rsiPartialMax : rsiSellPartialMax;

    // RSI bands: full points inside 50-70 (SELL 30-50), half points inside
    // 45-50 or 70-75 (SELL 25-30 or 50-55), else nothing.
    int rsiPoints = 0;
    if (rsi != null) {
      if (rsi >= rsiLow && rsi <= rsiHigh) {
        rsiPoints = StrategyWeights.momentumRsi;
      } else if ((rsi >= rsiPartialLow && rsi < rsiLow) ||
          (rsi > rsiHigh && rsi <= rsiPartialHigh)) {
        rsiPoints = StrategyWeights.momentumRsiPartial;
      }
    }

    // ADX bands: 3 points at 18 or more, 2 points at 15 to 18, else nothing.
    int adxPoints = 0;
    if (adx != null) {
      if (adx.adx >= settings.adxScoreThreshold) {
        adxPoints = StrategyWeights.momentumAdx;
      } else if (adx.adx >= settings.adxThreshold) {
        adxPoints = StrategyWeights.momentumAdxPartial;
      }
    }
    final bool diOk = adx != null &&
        (isBuy ? adx.plusDi > adx.minusDi : adx.minusDi > adx.plusDi);
    final bool macdOk = macd != null &&
        (isBuy ? macd.isBullish : macd.isBearish);
    final bool macdImproving = snapshot.macdHistogramImproving;
    final double? previousRsi = snapshot.previousRsi;
    final bool rsiRising = rsi != null &&
        previousRsi != null &&
        (isBuy ? rsi > previousRsi : rsi < previousRsi);

    int momentumPoints = rsiPoints + adxPoints;
    if (diOk) momentumPoints += StrategyWeights.momentumDi;
    if (macdOk || macdImproving) {
      momentumPoints += StrategyWeights.momentumMacd;
    }
    if (rsiRising) momentumPoints += StrategyWeights.momentumRsiRising;

    factors.add(ScoreFactor(
      key: 'momentum',
      label: 'Momentum',
      earned: momentumPoints,
      max: StrategyWeights.momentumMax,
      passed: momentumPoints == StrategyWeights.momentumMax,
      note: rsi == null || macd == null || adx == null
          ? 'Momentum indicators are not ready'
          : 'RSI ${rsi.toStringAsFixed(1)} '
              '(${rsiLow.toStringAsFixed(0)}-${rsiHigh.toStringAsFixed(0)} full, '
              '${rsiPartialLow.toStringAsFixed(0)}-${rsiPartialHigh.toStringAsFixed(0)} half, '
              '${rsiRising ? 'rising' : 'not rising'}), '
              'ADX ${adx.adx.toStringAsFixed(1)} '
              '(3 pts at ${settings.adxScoreThreshold.toStringAsFixed(0)}, 2 pts at '
              '${settings.adxThreshold.toStringAsFixed(0)}), '
              '+DI ${adx.plusDi.toStringAsFixed(1)} / -DI ${adx.minusDi.toStringAsFixed(1)}, '
              'MACD ${macdOk ? (isBuy ? 'above signal' : 'below signal') : macdImproving ? 'histogram improving' : 'not confirmed'}.',
    ));
    // RSI, ADX, DI and relative volume are score points only in V6.

    // ---- F. Setup and reward-to-risk (15) --------------------------------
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
          ? StrategyWeights.rewardRiskExcellent
          : rr >= 2.5
              ? StrategyWeights.rewardRiskGood
              : rr >= 2.0
                  ? StrategyWeights.rewardRiskMinimum
                  : rr >= settings.minRewardRisk
                      ? StrategyWeights.rewardRiskLow
                      : 0;
      final double stopPct = setup.risk / setup.entry * 100;
      rrPoints += stopPct <= 5
          ? StrategyWeights.stopTight
          : stopPct <= 7
              ? StrategyWeights.stopModerate
              : stopPct <= settings.maxStopDistancePct
                  ? StrategyWeights.stopWide
                  : 0;
    }
    factors.add(ScoreFactor(
      key: 'reward_risk',
      label: 'Reward-to-risk',
      earned: rrPoints,
      max: StrategyWeights.rewardRiskMax,
      passed: setup != null && setup.rewardRisk >= settings.minRewardRisk,
      note: setup == null
          ? 'No valid stop and target for this setup.'
          : '${setup.rewardRisk.toStringAsFixed(2)}R to target ${_price(setup.target)} '
              'from entry ${_price(setup.entry)} with stop ${_price(setup.stop)}; '
              'stop distance ${(setup.risk / setup.entry * 100).toStringAsFixed(2)}%.',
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

    if (sectorStrength != null && settings.sectorFilterEnabled) {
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
      setupType: setupType,
    );
  }

  /// Entry, structure stop and realistic target.
  ///
  /// * entry  = the next tradable price above the signal bar high (BUY) or
  ///            below its low (SELL), or the confirmed 1H close when supplied
  /// * stop   = beyond the nearest swing support (BUY) / resistance (SELL)
  ///            plus 0.5 ATR; the 20-session level is never used as a swing stop
  /// * target = the nearest 120-session structure level above the entry when
  ///            it is at least 2R away, else a 2R move, capped at 6R
  /// * Target 2 = entry + 3R
  static TradeSetup? buildSetup(
    IndicatorSnapshot snapshot,
    ScannerSettings settings,
    ScanDirection direction, {
    double? entryOverride,
  }) {
    final double? atr = snapshot.atr;
    if (atr == null || atr <= 0) return null;
    final bool isBuy = direction == ScanDirection.buy;

    final double signalHigh = snapshot.signalHigh ?? snapshot.close;
    final double signalLow = snapshot.signalLow ?? snapshot.close;
    final double entry = entryOverride ??
        (isBuy ? math.max(snapshot.close, signalHigh) : math.min(snapshot.close, signalLow));
    if (entry <= 0) return null;

    final double? swing = isBuy ? snapshot.swingLow : snapshot.swingHigh;
    if (settings.requireStructureStop && swing == null) return null;
    final double stop = isBuy ? (swing ?? entry) - atr * 0.5 : (swing ?? entry) + atr * 0.5;
    final double risk = isBuy ? entry - stop : stop - entry;
    if (risk <= 0 || risk > entry * settings.maxStopDistancePct / 100) {
      return null;
    }

    final double? priorHigh = snapshot.priorHigh;
    final double? priorLow = snapshot.priorLow;
    final double range = (priorHigh ?? entry) - (priorLow ?? entry);
    final double twoR = isBuy ? entry + risk * 2 : entry - risk * 2;
    final double cap = isBuy ? entry + risk * 6 : entry - risk * 6;

    final double? structure =
        isBuy ? snapshot.structureHigh : snapshot.structureLow;
    double target;
    // The structure level is used only when it sits at least 2R beyond the
    // entry. Otherwise Target 1 is entry + 2R. Both are capped at 6R.
    final bool structureUsable = structure != null &&
        (isBuy ? structure >= twoR : structure <= twoR);
    if (structureUsable) {
      target = isBuy
          ? math.min(structure, cap)
          : math.max(structure, cap);
    } else {
      target = twoR;
    }
    if (isBuy ? target <= entry : target >= entry) return null;

    double? target2;
    if (settings.target2Enabled) {
      final double threeR = isBuy ? entry + risk * 3 : entry - risk * 3;
      target2 = isBuy
          ? math.max(threeR, target + risk)
          : math.min(threeR, target - risk);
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
      entrySource: entryOverride == null
          ? (isBuy ? 'next price above signal high' : 'next price below signal low')
          : 'confirmed 1H close',
      structureLevel: isBuy ? priorHigh : priorLow,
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
