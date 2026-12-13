import '../models/scan_result.dart';
import '../models/scanner_settings.dart';
import 'indicator_calculator.dart';
import 'score_weights.dart';

/// Score plus the setup it produced, for one direction.
class LegacyScoreEvaluation {
  const LegacyScoreEvaluation({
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
  List<ScoreFactor> get sortedFactors => List<ScoreFactor>.of(factors)
    ..sort((ScoreFactor a, ScoreFactor b) => b.max.compareTo(a.max));
}

/// Transparent 100-point technical score.
///
/// The point ceilings live in [ScoreWeights]: the default profile is the live
/// rebalanced scale and [ScoreWeights.legacy] reproduces the pre-rebalance one,
/// so a backtest can compare both on identical candles.
///
/// | Factor | Max | Points |
/// | --- | --- | --- |
/// | Trend | 20 | above EMA20 6, above EMA50 5, above EMA200 5, EMA50 rising 4 |
/// | Relative strength | 15 | beats Nifty over 20d 8, over 60d 7 |
/// | Breakout | 15 | close beyond prior 20-day extreme 15, within 0.5% 9 |
/// | Volume | 12 | >= 1.5x 20-day average 12, >= average 6 |
/// | Momentum | 8 | RSI in range 3, MACD confirmation 3, ADX >= threshold 2 |
/// | Setup quality | 20 | contraction 8, accumulation 6, extension 6 |
/// | Risk/reward | 10 | >= 1.5x minimum 10, >= minimum 7, any valid setup 3 |
///
/// The mandatory momentum gate is RSI inside the configured range and ADX at or
/// above the threshold; MACD confirmation adds points but is not a hard gate,
/// because a trending stock can sit exactly at MACD line = signal.
///
/// Setup quality ranks the *base* a signal comes from and is never a gate: a
/// quiet, coiling base with dry volume earns it, and an entry that has already
/// run away from the trigger and EMA loses it.
///
/// The sell score is computed independently with mirrored evidence; it is
/// never `100 - buyScore`.
class LegacyScoreCalculator {
  const LegacyScoreCalculator._();

  /// Measured-move extension applied to the target price.
  static const double _targetExtension = 1.5;

  static LegacyScoreEvaluation evaluate({
    required IndicatorSnapshot snapshot,
    required ScannerSettings settings,
    required ScanDirection direction,
    ScoreWeights weights = const ScoreWeights(),
  }) {
    final bool isBuy = direction == ScanDirection.buy;
    final List<ScoreFactor> factors = <ScoreFactor>[];
    final List<String> failed = <String>[];

    // ---- Trend (20) -------------------------------------------------------
    final double? emaShort = snapshot.emaShort;
    final double? emaMedium = snapshot.emaMedium;
    final double? emaLong = snapshot.emaLong;
    final double? slope = snapshot.emaMediumSlope;

    final bool aboveShort = emaShort != null &&
        (isBuy ? snapshot.close > emaShort : snapshot.close < emaShort);
    final bool aboveMedium = emaMedium != null &&
        (isBuy ? snapshot.close > emaMedium : snapshot.close < emaMedium);
    final bool aboveLong = emaLong != null &&
        (isBuy ? snapshot.close > emaLong : snapshot.close < emaLong);
    final bool slopeOk = slope != null && (isBuy ? slope > 0 : slope < 0);

    int trendPoints = 0;
    if (aboveShort) trendPoints += weights.trendEmaShort;
    if (aboveMedium) trendPoints += weights.trendEmaMedium;
    if (aboveLong) trendPoints += weights.trendEmaLong;
    if (slopeOk) trendPoints += weights.trendSlope;

    factors.add(ScoreFactor(
      key: 'trend',
      label: 'Trend (EMA stack)',
      earned: trendPoints,
      max: weights.trendMax,
      passed: trendPoints == weights.trendMax,
      note: _trendNote(snapshot, settings, isBuy, aboveShort, aboveMedium,
          aboveLong, slopeOk),
    ));
    if (trendPoints < weights.trendMax) {
      failed.add(isBuy
          ? 'Trend is not fully bullish: price must be above all three EMAs with a rising EMA${settings.emaMedium}.'
          : 'Trend is not fully bearish: price must be below all three EMAs with a falling EMA${settings.emaMedium}.');
    }

    // ---- Relative strength (15) ------------------------------------------
    final double? rsShort = snapshot.rsShort;
    final double? rsLong = snapshot.rsLong;
    int rsPoints = 0;
    if (rsShort != null && (isBuy ? rsShort > 0 : rsShort < 0)) {
      rsPoints += weights.rsShort;
    }
    if (rsLong != null && (isBuy ? rsLong > 0 : rsLong < 0)) {
      rsPoints += weights.rsLong;
    }
    factors.add(ScoreFactor(
      key: 'relative_strength',
      label: 'Relative strength vs Nifty',
      earned: rsPoints,
      max: weights.relativeStrengthMax,
      passed: rsPoints == weights.relativeStrengthMax,
      note: rsShort == null || rsLong == null
          ? 'Not enough benchmark history'
          : '${_signed(rsShort)} pts over ${settings.rsShortLookback}d, '
              '${_signed(rsLong)} pts over ${settings.rsLongLookback}d',
    ));
    if (rsPoints < weights.relativeStrengthMax) {
      failed.add(isBuy
          ? 'Stock is not outperforming Nifty over both lookbacks.'
          : 'Stock is not underperforming Nifty over both lookbacks.');
    }

    // ---- Breakout (15) ----------------------------------------------------
    final double? priorHigh = snapshot.priorHigh;
    final double? priorLow = snapshot.priorLow;
    final double level = isBuy ? (priorHigh ?? 0) : (priorLow ?? 0);
    int breakoutPoints = 0;
    bool breakoutConfirmed = false;
    if (priorHigh != null && priorLow != null) {
      if (isBuy) {
        if (snapshot.close > priorHigh) {
          breakoutPoints = weights.breakoutConfirmed;
          breakoutConfirmed = true;
        } else if (snapshot.close >= priorHigh * 0.995) {
          breakoutPoints = weights.breakoutNear;
        }
      } else {
        if (snapshot.close < priorLow) {
          breakoutPoints = weights.breakoutConfirmed;
          breakoutConfirmed = true;
        } else if (snapshot.close <= priorLow * 1.005) {
          breakoutPoints = weights.breakoutNear;
        }
      }
    }
    factors.add(ScoreFactor(
      key: 'breakout',
      label: 'Breakout / breakdown',
      earned: breakoutPoints,
      max: weights.breakoutMax,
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

    // ---- Volume (12) ------------------------------------------------------
    final double? relVolume = snapshot.relativeVolume;
    int volumePoints = 0;
    if (relVolume != null) {
      if (relVolume >= settings.volumeMultiplier) {
        volumePoints = weights.volumeConfirmed;
      } else if (relVolume >= 1.0) {
        volumePoints = weights.volumeAverage;
      }
    }
    factors.add(ScoreFactor(
      key: 'volume',
      label: 'Volume confirmation',
      earned: volumePoints,
      max: weights.volumeMax,
      passed: volumePoints == weights.volumeMax,
      note: relVolume == null
          ? 'No 20-day volume average available'
          : '${relVolume.toStringAsFixed(2)}x the 20-day average '
              '(needs ${settings.volumeMultiplier.toStringAsFixed(2)}x)',
    ));
    if (volumePoints < weights.volumeMax) {
      failed.add(
          'Volume is below the ${settings.volumeMultiplier.toStringAsFixed(2)}x confirmation threshold.');
    }

    // ---- Momentum (8) ----------------------------------------------------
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
    if (rsiOk) momentumPoints += weights.momentumRsi;
    if (macdOk) momentumPoints += weights.momentumMacd;
    if (adxOk) momentumPoints += weights.momentumAdx;
    factors.add(ScoreFactor(
      key: 'momentum',
      label: 'Momentum (RSI/MACD/ADX)',
      earned: momentumPoints,
      max: weights.momentumMax,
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

    // ---- Setup quality (20) ----------------------------------------------
    // Scores the base a signal comes from, not the chart pattern itself:
    //   1. contraction - ATR and range shrinking into a tight base;
    //   2. accumulation - volume drying up before the move and a signal bar
    //      that closes near its own extreme;
    //   3. extension - price still close to the trigger level and to EMA20, so
    //      entries that have already run are penalised.
    // Deliberately not a gate: a chased breakout is a weaker buy, not an
    // invisible one.
    final double? contraction = snapshot.atrContraction;
    final double? compression = snapshot.rangeCompression;
    final double? baseVolume = snapshot.baseVolumeRatio;
    final double? closeLocation = snapshot.closeLocationValue;
    final double? levelExtension =
        isBuy ? snapshot.extensionAboveTrigger : snapshot.extensionBelowTrigger;
    final double? emaDistance = snapshot.distanceFromEmaShortPct;
    final double? emaExtension =
        emaDistance == null ? null : (isBuy ? emaDistance : -emaDistance);

    int contractionPoints = 0;
    if (contraction != null) {
      if (contraction <= 0.70) {
        contractionPoints += weights.qualityContractionAtr;
      } else if (contraction <= 0.85) {
        contractionPoints += weights.qualityContractionAtr ~/ 2;
      }
    }
    if (compression != null) {
      if (compression <= 0.60) {
        contractionPoints += weights.qualityContractionRange;
      } else if (compression <= 0.80) {
        contractionPoints += weights.qualityContractionRange ~/ 2;
      }
    }

    int accumulationPoints = 0;
    if (baseVolume != null) {
      if (baseVolume <= 0.80) {
        accumulationPoints += weights.qualityVolumeDryUp;
      } else if (baseVolume <= 1.00) {
        accumulationPoints += weights.qualityVolumeDryUp ~/ 2;
      }
    }
    if (closeLocation != null) {
      final double closeQuality = isBuy ? closeLocation : 1 - closeLocation;
      if (closeQuality >= 0.60) {
        accumulationPoints += weights.qualityCloseLocation;
      } else if (closeQuality >= 0.45) {
        accumulationPoints += weights.qualityCloseLocation ~/ 2;
      }
    }

    int extensionPoints = 0;
    if (levelExtension != null) {
      if (levelExtension <= 3.0 && levelExtension >= -8.0) {
        extensionPoints += weights.qualityExtensionLevel;
      } else if (levelExtension > 3.0 && levelExtension <= 6.0) {
        extensionPoints += weights.qualityExtensionLevel ~/ 2;
      }
    }
    if (emaExtension != null) {
      if (emaExtension <= 5.0) {
        extensionPoints += weights.qualityExtensionEma;
      } else if (emaExtension <= 8.0) {
        extensionPoints += weights.qualityExtensionEma ~/ 2;
      }
    }

    final int qualityPoints =
        contractionPoints + accumulationPoints + extensionPoints;
    // The legacy profile has no setup-quality block at all.
    if (weights.hasSetupQuality) {
      factors.add(ScoreFactor(
        key: 'setup_quality',
        label: 'Setup quality (base, volume, extension)',
        earned: qualityPoints,
        max: weights.qualityMax,
        passed: qualityPoints == weights.qualityMax,
        note: 'ATR ${_ratio(contraction)}x of 40d ago, '
            'range ${_ratio(compression)}x of 60d; '
            'base volume ${_ratio(baseVolume)}x of 50d avg, '
            'close at ${_percent(closeLocation)} of bar range; '
            '${_signedPct(levelExtension)} beyond the trigger, '
            '${_signedPct(emaExtension)} from EMA${settings.emaShort}.',
      ));
    }

    // ---- Risk / reward (10) ----------------------------------------------
    final TradeSetup? setup = buildSetup(snapshot, settings, direction);
    int rrPoints = 0;
    if (setup != null) {
      if (setup.rewardRisk >= settings.minRewardRisk * 1.5) {
        rrPoints = weights.rewardRiskStrong;
      } else if (setup.rewardRisk >= settings.minRewardRisk) {
        rrPoints = weights.rewardRiskMinimum;
      } else if (setup.rewardRisk > 0) {
        rrPoints = weights.rewardRiskAny;
      }
    }
    factors.add(ScoreFactor(
      key: 'risk_reward',
      label: 'Reward-to-risk',
      earned: rrPoints,
      max: weights.rewardRiskMax,
      passed: setup != null && setup.rewardRisk >= settings.minRewardRisk,
      note: setup == null
          ? 'No sensible stop/target for this setup'
          : '${setup.rewardRisk.toStringAsFixed(2)}R '
              '(entry ${_price(setup.entry)}, stop ${_price(setup.stop)}, target ${_price(setup.target)})',
    ));
    if (setup == null) {
      failed.add(
          'No valid stop/target: the setup has no sensible risk distance.');
    } else if (setup.rewardRisk < settings.minRewardRisk) {
      failed.add(
          'Reward-to-risk ${setup.rewardRisk.toStringAsFixed(2)} is below the ${settings.minRewardRisk.toStringAsFixed(2)} minimum.');
    }

    final int score =
        factors.fold<int>(0, (int sum, ScoreFactor f) => sum + f.earned);

    // Market / sector trend filter gate.
    if (settings.marketFilterEnabled) {
      if (isBuy && !snapshot.benchmarkBullish) {
        failed.add('Nifty 50 trend filter is not bullish.');
      } else if (!isBuy && !snapshot.benchmarkBearish) {
        failed.add('Nifty 50 trend filter is not bearish.');
      }
    }

    return LegacyScoreEvaluation(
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
      final double stop =
          _clampStop(entry, level - atr * 0.5, atr, isBuy: true);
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

  static String _ratio(double? value) =>
      value == null ? 'n/a' : value.toStringAsFixed(2);

  static String _percent(double? value) =>
      value == null ? 'n/a' : '${(value * 100).toStringAsFixed(0)}%';

  static String _signedPct(double? value) => value == null
      ? 'n/a'
      : '${value >= 0 ? '+' : ''}${value.toStringAsFixed(1)}%';

  static String _price(double? value) =>
      value == null ? 'n/a' : value.toStringAsFixed(2);
}
