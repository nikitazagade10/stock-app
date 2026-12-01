import '../models/scan_result.dart';
import '../models/scanner_settings.dart';
import 'indicator_calculator.dart';

/// Score plus the setup it produced, for one direction.
class ScoreEvaluation {
  const ScoreEvaluation({
    required this.direction,
    required this.score,
    required this.factors,
    required this.failedGates,
    this.setup,
  });

  final ScanDirection direction;
  final int score;
  final List<ScoreFactor> factors;

  /// Human-readable list of mandatory conditions that did not pass.
  final List<String> failedGates;

  final TradeSetup? setup;

  bool get passesGates => failedGates.isEmpty;

  /// Score factors ordered by weight, for display.
  List<ScoreFactor> get sortedFactors =>
      List<ScoreFactor>.of(factors)
        ..sort((ScoreFactor a, ScoreFactor b) => b.max.compareTo(a.max));
}

/// Transparent 100-point technical score.
///
/// | Factor | Max | Points |
/// | --- | --- | --- |
/// | Trend | 25 | above EMA20 7, above EMA50 7, above EMA200 6, EMA50 rising 5 |
/// | Relative strength | 20 | beats Nifty over 20d 10, over 60d 10 |
/// | Breakout | 20 | close beyond prior 20-day extreme 20, within 0.5% 12 |
/// | Volume | 15 | >= 1.5x 20-day average 15, >= average 8 |
/// | Momentum | 10 | RSI in range 4, MACD confirmation 3, ADX >= threshold 3 |
///
/// The mandatory momentum gate is RSI inside the configured range and ADX at or
/// above the threshold; MACD confirmation adds points but is not a hard gate,
/// because a trending stock can sit exactly at MACD line = signal.
/// | Risk/reward | 10 | >= 1.5x minimum 10, >= minimum 7, any valid setup 3 |
///
/// The sell score is computed independently with mirrored evidence; it is
/// never `100 - buyScore`.
class ScoreCalculator {
  const ScoreCalculator._();

  /// Measured-move extension applied to the target price.
  static const double _targetExtension = 1.5;

  static ScoreEvaluation evaluate({
    required IndicatorSnapshot snapshot,
    required ScannerSettings settings,
    required ScanDirection direction,
  }) {
    final bool isBuy = direction == ScanDirection.buy;
    final List<ScoreFactor> factors = <ScoreFactor>[];
    final List<String> failed = <String>[];

    // ---- Trend (25) -------------------------------------------------------
    final double? emaShort = snapshot.emaShort;
    final double? emaMedium = snapshot.emaMedium;
    final double? emaLong = snapshot.emaLong;
    final double? slope = snapshot.emaMediumSlope;

    final bool aboveShort =
        emaShort != null && (isBuy ? snapshot.close > emaShort : snapshot.close < emaShort);
    final bool aboveMedium = emaMedium != null &&
        (isBuy ? snapshot.close > emaMedium : snapshot.close < emaMedium);
    final bool aboveLong =
        emaLong != null && (isBuy ? snapshot.close > emaLong : snapshot.close < emaLong);
    final bool slopeOk = slope != null && (isBuy ? slope > 0 : slope < 0);

    int trendPoints = 0;
    if (aboveShort) trendPoints += 7;
    if (aboveMedium) trendPoints += 7;
    if (aboveLong) trendPoints += 6;
    if (slopeOk) trendPoints += 5;

    factors.add(ScoreFactor(
      key: 'trend',
      label: 'Trend (EMA stack)',
      earned: trendPoints,
      max: 25,
      passed: trendPoints == 25,
      note: _trendNote(snapshot, settings, isBuy, aboveShort, aboveMedium, aboveLong, slopeOk),
    ));
    if (trendPoints < 25) {
      failed.add(isBuy
          ? 'Trend is not fully bullish: price must be above all three EMAs with a rising EMA${settings.emaMedium}.'
          : 'Trend is not fully bearish: price must be below all three EMAs with a falling EMA${settings.emaMedium}.');
    }

    // ---- Relative strength (20) ------------------------------------------
    final double? rsShort = snapshot.rsShort;
    final double? rsLong = snapshot.rsLong;
    int rsPoints = 0;
    if (rsShort != null && (isBuy ? rsShort > 0 : rsShort < 0)) rsPoints += 10;
    if (rsLong != null && (isBuy ? rsLong > 0 : rsLong < 0)) rsPoints += 10;
    factors.add(ScoreFactor(
      key: 'relative_strength',
      label: 'Relative strength vs Nifty',
      earned: rsPoints,
      max: 20,
      passed: rsPoints == 20,
      note: rsShort == null || rsLong == null
          ? 'Not enough benchmark history'
          : '${_signed(rsShort)} pts over ${settings.rsShortLookback}d, '
              '${_signed(rsLong)} pts over ${settings.rsLongLookback}d',
    ));
    if (rsPoints < 20) {
      failed.add(isBuy
          ? 'Stock is not outperforming Nifty over both lookbacks.'
          : 'Stock is not underperforming Nifty over both lookbacks.');
    }

    // ---- Breakout (20) ----------------------------------------------------
    final double? priorHigh = snapshot.priorHigh;
    final double? priorLow = snapshot.priorLow;
    final double level = isBuy ? (priorHigh ?? 0) : (priorLow ?? 0);
    int breakoutPoints = 0;
    bool breakoutConfirmed = false;
    if (priorHigh != null && priorLow != null) {
      if (isBuy) {
        if (snapshot.close > priorHigh) {
          breakoutPoints = 20;
          breakoutConfirmed = true;
        } else if (snapshot.close >= priorHigh * 0.995) {
          breakoutPoints = 12;
        }
      } else {
        if (snapshot.close < priorLow) {
          breakoutPoints = 20;
          breakoutConfirmed = true;
        } else if (snapshot.close <= priorLow * 1.005) {
          breakoutPoints = 12;
        }
      }
    }
    factors.add(ScoreFactor(
      key: 'breakout',
      label: 'Breakout / breakdown',
      earned: breakoutPoints,
      max: 20,
      passed: breakoutConfirmed,
      note: priorHigh == null || priorLow == null
          ? 'Not enough history for the breakout window'
          : isBuy
              ? 'Close ${_price(snapshot.close)} vs prior ${settings.breakoutLookback}-day high ${_price(priorHigh)}'
              : 'Close ${_price(snapshot.close)} vs prior ${settings.breakoutLookback}-day low ${_price(priorLow)}',
    ));
    if (!breakoutConfirmed) {
      failed.add(isBuy
          ? 'No confirmed breakout above the prior ${settings.breakoutLookback}-day high ${_price(level)}.'
          : 'No confirmed breakdown below the prior ${settings.breakoutLookback}-day low ${_price(level)}.');
    }

    // ---- Volume (15) ------------------------------------------------------
    final double? relVolume = snapshot.relativeVolume;
    int volumePoints = 0;
    if (relVolume != null) {
      if (relVolume >= settings.volumeMultiplier) {
        volumePoints = 15;
      } else if (relVolume >= 1.0) {
        volumePoints = 8;
      }
    }
    factors.add(ScoreFactor(
      key: 'volume',
      label: 'Volume confirmation',
      earned: volumePoints,
      max: 15,
      passed: volumePoints == 15,
      note: relVolume == null
          ? 'No 20-day volume average available'
          : '${relVolume.toStringAsFixed(2)}x the 20-day average '
              '(needs ${settings.volumeMultiplier.toStringAsFixed(2)}x)',
    ));
    if (volumePoints < 15) {
      failed.add(
          'Volume is below the ${settings.volumeMultiplier.toStringAsFixed(2)}x confirmation threshold.');
    }

    // ---- Momentum (10) ----------------------------------------------------
    final double? rsiValue = snapshot.rsi;
    final MacdValues? macd = snapshot.macd;
    final AdxValues? adx = snapshot.adx;
    final double bearishRsiLow = 100 - settings.rsiMax;
    final double bearishRsiHigh = 100 - settings.rsiMin;
    final bool rsiOk = rsiValue != null &&
        (isBuy
            ? rsiValue >= settings.rsiMin && rsiValue <= settings.rsiMax
            : rsiValue >= bearishRsiLow && rsiValue <= bearishRsiHigh);
    final bool macdOk =
        macd != null && (isBuy ? macd.isBullish : macd.isBearish);
    final bool adxOk = adx != null && adx.adx >= settings.adxThreshold;

    int momentumPoints = 0;
    if (rsiOk) momentumPoints += 4;
    if (macdOk) momentumPoints += 3;
    if (adxOk) momentumPoints += 3;
    factors.add(ScoreFactor(
      key: 'momentum',
      label: 'Momentum (RSI/MACD/ADX)',
      earned: momentumPoints,
      max: 10,
      passed: rsiOk && adxOk,
      note: rsiValue == null || macd == null || adx == null
          ? 'Momentum indicators not ready'
          : 'RSI ${rsiValue.toStringAsFixed(1)} '
              '(target ${isBuy ? '${settings.rsiMin.toStringAsFixed(0)}-${settings.rsiMax.toStringAsFixed(0)}' : '${bearishRsiLow.toStringAsFixed(0)}-${bearishRsiHigh.toStringAsFixed(0)}'}), '
              'MACD ${macdOk ? (isBuy ? 'bullish' : 'bearish') : 'not confirmed'}, '
              'ADX ${adx.adx.toStringAsFixed(1)}',
    ));
    if (!(rsiOk && adxOk)) {
      failed.add(
          'Momentum is not supportive: RSI must be inside the configured range and ADX at or above the threshold.');
    }

    // ---- Risk / reward (10) ----------------------------------------------
    final TradeSetup? setup = buildSetup(snapshot, settings, direction);
    int rrPoints = 0;
    if (setup != null) {
      if (setup.rewardRisk >= settings.minRewardRisk * 1.5) {
        rrPoints = 10;
      } else if (setup.rewardRisk >= settings.minRewardRisk) {
        rrPoints = 7;
      } else if (setup.rewardRisk > 0) {
        rrPoints = 3;
      }
    }
    factors.add(ScoreFactor(
      key: 'risk_reward',
      label: 'Reward-to-risk',
      earned: rrPoints,
      max: 10,
      passed: setup != null && setup.rewardRisk >= settings.minRewardRisk,
      note: setup == null
          ? 'No sensible stop/target for this setup'
          : '${setup.rewardRisk.toStringAsFixed(2)}R '
              '(entry ${_price(setup.entry)}, stop ${_price(setup.stop)}, target ${_price(setup.target)})',
    ));
    if (setup == null) {
      failed.add('No valid stop/target: the setup has no sensible risk distance.');
    } else if (setup.rewardRisk < settings.minRewardRisk) {
      failed.add(
          'Reward-to-risk ${setup.rewardRisk.toStringAsFixed(2)} is below the ${settings.minRewardRisk.toStringAsFixed(2)} minimum.');
    }

    final int score = factors.fold<int>(0, (int sum, ScoreFactor f) => sum + f.earned);

    // Market / sector trend filter gate.
    if (settings.marketFilterEnabled) {
      if (isBuy && !snapshot.benchmarkBullish) {
        failed.add('Nifty 50 trend filter is not bullish.');
      } else if (!isBuy && !snapshot.benchmarkBearish) {
        failed.add('Nifty 50 trend filter is not bearish.');
      }
    }

    return ScoreEvaluation(
      direction: direction,
      score: score,
      factors: factors,
      failedGates: failed,
      setup: setup,
    );
  }

  /// Documented setup:
  ///
  /// * entry  = signal close
  /// * stop   = 0.5 x ATR14 beyond the broken breakout/breakdown level, which
  ///            keeps the risk close to the level that must now hold
  /// * stop is clamped to 0.5-2.0 x ATR14 so noise cannot widen or collapse it
  /// * target = measured move: 1.5x the prior `breakoutLookback` range projected
  ///            from the entry, giving a swing target beyond the consolidation
  /// * setups with a risk wider than 10% of the entry price are rejected
  static TradeSetup? buildSetup(
    IndicatorSnapshot snapshot,
    ScannerSettings settings,
    ScanDirection direction,
  ) {
    final double? atr = snapshot.atr;
    if (atr == null || atr <= 0) return null;
    final double entry = snapshot.close;
    if (entry <= 0) return null;

    if (direction == ScanDirection.buy) {
      final double? level = snapshot.priorHigh;
      if (level == null) return null;
      final double stop = _clampStop(entry, level - atr * 0.5, atr, isBuy: true);
      final double risk = entry - stop;
      if (risk <= 0 || risk > entry * 0.10) return null;
      final double? high = snapshot.rangeHigh;
      final double? low = snapshot.rangeLow;
      if (high == null || low == null || high <= low) return null;
      final double range = high - low;
      return TradeSetup(
        entry: entry,
        stop: stop,
        target: entry + range * _targetExtension,
        atr: atr,
        range: range,
      );
    }

    final double? level = snapshot.priorLow;
    if (level == null) return null;
    final double stop = _clampStop(entry, level + atr * 0.5, atr, isBuy: false);
    final double risk = stop - entry;
    if (risk <= 0 || risk > entry * 0.10) return null;
    final double? high = snapshot.rangeHigh;
    final double? low = snapshot.rangeLow;
    if (high == null || low == null || high <= low) return null;
    final double range = high - low;
    final double target = entry - range * _targetExtension;
    if (target <= 0) return null;
    return TradeSetup(
      entry: entry,
      stop: stop,
      target: target,
      atr: atr,
      range: range,
    );
  }

  /// Keeps the level-based stop within 0.5-2.0 ATR14 of the entry.
  static double _clampStop(
    double entry,
    double candidate,
    double atr, {
    required bool isBuy,
  }) {
    final double tightest = isBuy ? entry - atr * 0.5 : entry + atr * 0.5;
    final double widest = isBuy ? entry - atr * 2.0 : entry + atr * 2.0;
    if (isBuy) {
      if (candidate > tightest) return tightest;
      if (candidate < widest) return widest;
    } else {
      if (candidate < tightest) return tightest;
      if (candidate > widest) return widest;
    }
    return candidate;
  }

  static String _trendNote(
    IndicatorSnapshot snapshot,
    ScannerSettings settings,
    bool isBuy,
    bool aboveShort,
    bool aboveMedium,
    bool aboveLong,
    bool slopeOk,
  ) {
    final String side = isBuy ? 'above' : 'below';
    return 'Price ${_price(snapshot.close)} is ${aboveShort ? side : (isBuy ? 'below' : 'above')} '
        'EMA${settings.emaShort} (${_price(snapshot.emaShort)}), '
        '${aboveMedium ? side : (isBuy ? 'below' : 'above')} EMA${settings.emaMedium} '
        '(${_price(snapshot.emaMedium)}), '
        '${aboveLong ? side : (isBuy ? 'below' : 'above')} EMA${settings.emaLong} '
        '(${_price(snapshot.emaLong)}); '
        'EMA${settings.emaMedium} ${slopeOk ? (isBuy ? 'rising' : 'falling') : (isBuy ? 'flat/falling' : 'flat/rising')}.';
  }

  static String _signed(double value) =>
      '${value >= 0 ? '+' : ''}${value.toStringAsFixed(1)}';

  static String _price(double? value) =>
      value == null ? 'n/a' : value.toStringAsFixed(2);
}
