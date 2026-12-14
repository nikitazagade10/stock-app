import '../models/candle.dart';
import '../models/scanner_settings.dart';

/// MACD line, signal line and histogram for the latest candle.
class MacdValues {
  const MacdValues({
    required this.macd,
    required this.signal,
    required this.histogram,
  });

  final double macd;
  final double signal;
  final double histogram;

  bool get isBullish => macd > signal;

  bool get isBearish => macd < signal;
}

/// Wilder's directional movement block.
class AdxValues {
  const AdxValues({
    required this.adx,
    required this.plusDi,
    required this.minusDi,
  });

  final double adx;
  final double plusDi;
  final double minusDi;
}

/// Every indicator value the scorer needs, computed once per symbol.
///
/// All fields are `null` when the history is too short, so a caller can never
/// accidentally score a partially warmed-up series.
class IndicatorSnapshot {
  const IndicatorSnapshot({
    required this.close,
    required this.previousClose,
    required this.lastTimestamp,
    required this.candleCount,
    this.emaShort,
    this.emaMedium,
    this.emaLong,
    this.emaMediumSlope,
    this.rsi,
    this.macd,
    this.adx,
    this.atr,
    this.averageVolume,
    this.relativeVolume,
    this.priorHigh,
    this.priorLow,
    this.rangeHigh,
    this.rangeLow,
    this.recentLow,
    this.recentHigh,
    this.rsShort,
    this.rsLong,
    this.atrContraction,
    this.rangeCompression,
    this.baseVolumeRatio,
    this.closeLocationValue,
    this.extensionAboveTrigger,
    this.extensionBelowTrigger,
    this.distanceFromEmaShortPct,
    this.benchmarkBullish = false,
    this.benchmarkBearish = false,
    this.benchmarkRegime = 'unknown',
    this.emaShortRising = false,
    this.emaMediumRising = false,
    this.emaShortFalling = false,
    this.emaMediumFalling = false,
    this.adxRising = false,
    this.swingLow,
    this.swingHigh,
    this.structureHigh,
    this.structureLow,
    this.averageTradedValue,
    this.abnormalVolumeSpike = false,
    this.signalOpen,
    this.signalHigh,
    this.signalLow,
    this.previousLow,
    this.previousRsi,
    this.macdHistogramImproving = false,
    this.volumeAbovePrevious = false,
    this.distanceFromEmaMediumPct,
    this.bullishReversal = false,
    this.bearishReversal = false,
  });

  final double close;
  final double previousClose;
  final DateTime lastTimestamp;
  final int candleCount;

  final double? emaShort;
  final double? emaMedium;
  final double? emaLong;
  final double? emaMediumSlope;
  final double? rsi;
  final MacdValues? macd;
  final AdxValues? adx;
  final double? atr;

  /// Average volume of the sessions before the signal candle.
  final double? averageVolume;
  final double? relativeVolume;

  /// Highest high / lowest low of the `breakoutLookback` sessions that end
  /// *before* the signal candle (no look-ahead).
  final double? priorHigh;
  final double? priorLow;

  /// Highest high / lowest low of the same prior window (measured move source).
  final double? rangeHigh;
  final double? rangeLow;

  /// Lowest low / highest high of the last 10 completed sessions before the
  /// signal candle, used to place a protective stop.
  final double? recentLow;
  final double? recentHigh;

  /// Return difference versus the benchmark, in percentage points.
  final double? rsShort;
  final double? rsLong;

  /// ATR14 now divided by ATR14 about 40 sessions ago; below 1.0 means
  /// volatility is contracting into the base.
  final double? atrContraction;

  /// Range width of the last 20 sessions divided by the last 60 sessions';
  /// below 1.0 means the recent base is tighter than the preceding trend.
  final double? rangeCompression;

  /// 10-session average volume divided by the 50-session average; below 1.0 is
  /// the volume dry-up that often precedes a real breakout.
  final double? baseVolumeRatio;

  /// Where the signal candle closed inside its own high-low range (0-1);
  /// near 1.0 the bar closed on its high.
  final double? closeLocationValue;

  /// How far close is beyond the prior high, in percent (negative = still
  /// below the breakout level).
  final double? extensionAboveTrigger;

  /// How far close is beyond the prior low, in percent (negative = still above
  /// the breakdown level).
  final double? extensionBelowTrigger;

  /// Signed distance of close from the short EMA, in percent.
  final double? distanceFromEmaShortPct;

  final bool benchmarkBullish;
  final bool benchmarkBearish;

  /// `bullish`, `bearish`, `neutral` or `unknown` from Nifty EMA20/EMA50.
  final String benchmarkRegime;

  final bool emaShortRising;
  final bool emaMediumRising;
  final bool emaShortFalling;
  final bool emaMediumFalling;

  /// ADX now versus its value `slopeLookback` sessions ago.
  final bool adxRising;

  /// Swing low/high of the sessions just before the signal candle, used for
  /// the structure stop.
  final double? swingLow;
  final double? swingHigh;

  /// Highest high / lowest low of the 120 sessions before the signal candle,
  /// used as the major resistance/support for the target.
  final double? structureHigh;
  final double? structureLow;

  /// 20-session average of close x volume in rupees.
  final double? averageTradedValue;

  /// True when the signal volume is more than three times its 20-day average,
  /// which looks like a one-off block rather than healthy expansion.
  final bool abnormalVolumeSpike;

  /// Open, high and low of the signal candle, used for the next entry price.
  final double? signalOpen;
  final double? signalHigh;
  final double? signalLow;

  /// Low of the session before the signal candle.
  final double? previousLow;

  /// RSI of the session before the signal candle.
  final double? previousRsi;

  /// True when the MACD histogram is larger than on the previous session.
  final bool macdHistogramImproving;

  /// True when the signal volume is higher than the previous session's.
  final bool volumeAbovePrevious;

  /// Signed distance of close from the medium EMA, in percent.
  final double? distanceFromEmaMediumPct;

  /// A bullish candle that closed in its upper half while price was near
  /// EMA20 or EMA50: the pullback reversal candle.
  final bool bullishReversal;

  /// The bearish mirror of [bullishReversal].
  final bool bearishReversal;

  bool get hasIndicators =>
      emaShort != null &&
      emaMedium != null &&
      emaLong != null &&
      rsi != null &&
      macd != null &&
      adx != null &&
      atr != null &&
      relativeVolume != null &&
      priorHigh != null &&
      priorLow != null &&
      rsShort != null &&
      rsLong != null;
}

/// Pure, dependency-free technical indicators on daily closes/candles.
///
/// EMA and RSI are seeded with a simple average; RSI, ADX and ATR use Wilder
/// smoothing. Every function returns one value per input index and uses `null`
/// while the period is still warming up, so callers never read a partial value.
class IndicatorCalculator {
  const IndicatorCalculator._();

  static List<double?> sma(List<double> values, int period) {
    final List<double?> result = List<double?>.filled(values.length, null);
    if (period <= 0) return result;
    double sum = 0;
    for (int i = 0; i < values.length; i++) {
      sum += values[i];
      if (i >= period) sum -= values[i - period];
      if (i >= period - 1) result[i] = sum / period;
    }
    return result;
  }

  static List<double?> ema(List<double> values, int period) {
    final List<double?> result = List<double?>.filled(values.length, null);
    if (period <= 0 || values.length < period) return result;
    final double k = 2 / (period + 1);
    double seed = 0;
    for (int i = 0; i < period; i++) {
      seed += values[i];
    }
    double previous = seed / period;
    result[period - 1] = previous;
    for (int i = period; i < values.length; i++) {
      previous = (values[i] - previous) * k + previous;
      result[i] = previous;
    }
    return result;
  }

  /// Wilder-smoothed RSI (0-100).
  static List<double?> rsi(List<double> closes, int period) {
    final List<double?> result = List<double?>.filled(closes.length, null);
    if (period <= 0 || closes.length <= period) return result;
    double gainSum = 0;
    double lossSum = 0;
    for (int i = 1; i <= period; i++) {
      final double change = closes[i] - closes[i - 1];
      if (change >= 0) {
        gainSum += change;
      } else {
        lossSum -= change;
      }
    }
    double avgGain = gainSum / period;
    double avgLoss = lossSum / period;
    result[period] = _rsiFromAverages(avgGain, avgLoss);
    for (int i = period + 1; i < closes.length; i++) {
      final double change = closes[i] - closes[i - 1];
      final double gain = change > 0 ? change : 0;
      final double loss = change < 0 ? -change : 0;
      avgGain = (avgGain * (period - 1) + gain) / period;
      avgLoss = (avgLoss * (period - 1) + loss) / period;
      result[i] = _rsiFromAverages(avgGain, avgLoss);
    }
    return result;
  }

  static double _rsiFromAverages(double avgGain, double avgLoss) {
    if (avgLoss == 0) return avgGain == 0 ? 50 : 100;
    final double rs = avgGain / avgLoss;
    return 100 - (100 / (1 + rs));
  }

  static MacdValues? macd(
    List<double> closes, {
    int fast = ScannerSettings.macdFast,
    int slow = ScannerSettings.macdSlow,
    int signalPeriod = ScannerSettings.macdSignal,
  }) {
    if (closes.length < slow + signalPeriod) return null;
    final List<double?> fastEma = ema(closes, fast);
    final List<double?> slowEma = ema(closes, slow);
    if (fastEma.last == null || slowEma.last == null) return null;

    final List<double> macdSeries = <double>[];
    for (int i = 0; i < closes.length; i++) {
      final double? f = fastEma[i];
      final double? s = slowEma[i];
      if (f != null && s != null) macdSeries.add(f - s);
    }
    if (macdSeries.length < signalPeriod) return null;
    final List<double?> signalSeries = ema(macdSeries, signalPeriod);
    final double? signal = signalSeries.last;
    if (signal == null) return null;
    final double line = macdSeries.last;
    return MacdValues(macd: line, signal: signal, histogram: line - signal);
  }

  /// Wilder ADX with +DI / -DI.
  static AdxValues? adx(List<Candle> candles, int period) {
    if (period <= 0 || candles.length < period * 2 + 1) return null;

    final List<double> trueRange = <double>[];
    final List<double> plusDm = <double>[];
    final List<double> minusDm = <double>[];
    for (int i = 1; i < candles.length; i++) {
      final Candle current = candles[i];
      final Candle previous = candles[i - 1];
      final double upMove = current.high - previous.high;
      final double downMove = previous.low - current.low;
      plusDm.add(upMove > downMove && upMove > 0 ? upMove : 0);
      minusDm.add(downMove > upMove && downMove > 0 ? downMove : 0);
      trueRange.add(<double>[
        current.high - current.low,
        (current.high - previous.close).abs(),
        (current.low - previous.close).abs(),
      ].reduce((double a, double b) => a > b ? a : b));
    }

    double smoothedTr = 0;
    double smoothedPlus = 0;
    double smoothedMinus = 0;
    for (int i = 0; i < period; i++) {
      smoothedTr += trueRange[i];
      smoothedPlus += plusDm[i];
      smoothedMinus += minusDm[i];
    }

    final List<double> dxValues = <double>[];
    for (int i = period; i < trueRange.length; i++) {
      if (i > period) {
        smoothedTr = smoothedTr - smoothedTr / period + trueRange[i];
        smoothedPlus = smoothedPlus - smoothedPlus / period + plusDm[i];
        smoothedMinus = smoothedMinus - smoothedMinus / period + minusDm[i];
      }
      if (smoothedTr <= 0) continue;
      final double plusDi = 100 * smoothedPlus / smoothedTr;
      final double minusDi = 100 * smoothedMinus / smoothedTr;
      final double sum = plusDi + minusDi;
      dxValues.add(sum == 0 ? 0 : 100 * (plusDi - minusDi).abs() / sum);
    }
    if (dxValues.length < period) return null;

    double adxValue = 0;
    for (int i = 0; i < period; i++) {
      adxValue += dxValues[i];
    }
    adxValue /= period;
    for (int i = period; i < dxValues.length; i++) {
      adxValue = (adxValue * (period - 1) + dxValues[i]) / period;
    }
    final double plusDi = 100 * smoothedPlus / smoothedTr;
    final double minusDi = 100 * smoothedMinus / smoothedTr;
    return AdxValues(adx: adxValue, plusDi: plusDi, minusDi: minusDi);
  }

  /// Wilder ATR for the latest candle.
  static double? atr(List<Candle> candles, int period) {
    if (period <= 0 || candles.length < period + 1) return null;
    double value = 0;
    for (int i = 1; i <= period; i++) {
      value += _trueRange(candles[i], candles[i - 1]);
    }
    value /= period;
    for (int i = period + 1; i < candles.length; i++) {
      value = (value * (period - 1) + _trueRange(candles[i], candles[i - 1])) /
          period;
    }
    return value;
  }

  static double _trueRange(Candle current, Candle previous) {
    return <double>[
      current.high - current.low,
      (current.high - previous.close).abs(),
      (current.low - previous.close).abs(),
    ].reduce((double a, double b) => a > b ? a : b);
  }

  /// Percentage change over [lookback] sessions, or null when too short.
  static double? percentChange(List<double> closes, int lookback) {
    if (lookback <= 0 || closes.length <= lookback) return null;
    final double start = closes[closes.length - 1 - lookback];
    if (start <= 0) return null;
    return (closes.last - start) / start * 100;
  }

  /// Highest value in [values] between [start] (inclusive) and [end] (exclusive).
  static double? highestBetween(List<double> values, int start, int end) {
    if (start < 0 || end > values.length || start >= end) return null;
    double best = values[start];
    for (int i = start + 1; i < end; i++) {
      if (values[i] > best) best = values[i];
    }
    return best;
  }

  static double? lowestBetween(List<double> values, int start, int end) {
    if (start < 0 || end > values.length || start >= end) return null;
    double best = values[start];
    for (int i = start + 1; i < end; i++) {
      if (values[i] < best) best = values[i];
    }
    return best;
  }

  /// Builds the full indicator snapshot for the last candle of [candles].
  ///
  /// [candles] must be sorted ascending by date and contain only completed
  /// sessions. The breakout window and the volume average deliberately exclude
  /// the signal candle itself, which avoids look-ahead bias.
  static IndicatorSnapshot snapshot({
    required List<Candle> candles,
    required List<Candle> benchmarkCandles,
    required ScannerSettings settings,
  }) {
    final List<double> closes =
        candles.map((Candle c) => c.close).toList(growable: false);
    final List<double> volumes =
        candles.map((Candle c) => c.volume).toList(growable: false);
    final List<double> highs =
        candles.map((Candle c) => c.high).toList(growable: false);
    final List<double> lows =
        candles.map((Candle c) => c.low).toList(growable: false);
    final int last = candles.length - 1;

    final List<double?> emaShort = ema(closes, settings.emaShort);
    final List<double?> emaMedium = ema(closes, settings.emaMedium);
    final List<double?> emaLong = ema(closes, settings.emaLong);
    final List<double?> rsiSeries = rsi(closes, settings.rsiPeriod);

    double? mediumSlope;
    final int slopeIndex = last - 5;
    if (slopeIndex >= 0 &&
        emaMedium[last] != null &&
        emaMedium[slopeIndex] != null &&
        emaMedium[slopeIndex]! != 0) {
      mediumSlope = (emaMedium[last]! - emaMedium[slopeIndex]!) /
          emaMedium[slopeIndex]! *
          100;
    }

    final int window = settings.breakoutLookback;
    final int windowStart = last - window;
    final int volumeStart = last - settings.volumeLookback;
    double? averageVolume;
    if (volumeStart >= 0) {
      double sum = 0;
      for (int i = volumeStart; i < last; i++) {
        sum += volumes[i];
      }
      averageVolume = sum / settings.volumeLookback;
    }
    final int recentStart = last - 10;

    final double? priorHigh =
        windowStart >= 0 ? highestBetween(highs, windowStart, last) : null;
    final double? priorLow =
        windowStart >= 0 ? lowestBetween(lows, windowStart, last) : null;

    final double? atrValue = atr(candles, settings.atrPeriod);

    // ---- Setup-quality inputs --------------------------------------------
    // ATR of the base against ATR about 40 sessions ago: below 1.0 is a
    // contracting, coiling base rather than an expanding, post-run one.
    // The signal bar is left out of the base ATR. A strong breakout candle
    // raises ATR on its own, so including it would penalise the very breakout
    // this block is meant to reward.
    double? atrContraction;
    final int contractionIndex = last - 40;
    if (contractionIndex >= settings.atrPeriod) {
      final double? baseAtr =
          atr(candles.sublist(0, last), settings.atrPeriod);
      final double? atrThen = atr(
        candles.sublist(0, contractionIndex + 1),
        settings.atrPeriod,
      );
      if (baseAtr != null && atrThen != null && atrThen > 0) {
        atrContraction = baseAtr / atrThen;
      }
    }

    // Width of the last 20 sessions relative to the last 60: a tight base
    // travels a much smaller range than the trend that preceded it.
    double? rangeCompression;
    if (last - 60 >= 0 && closes[last] > 0) {
      final double? high20 = highestBetween(highs, last - 20, last);
      final double? low20 = lowestBetween(lows, last - 20, last);
      final double? high60 = highestBetween(highs, last - 60, last);
      final double? low60 = lowestBetween(lows, last - 60, last);
      if (high20 != null && low20 != null && high60 != null && low60 != null) {
        final double lastClose = closes[last];
        final double width60 = (high60 - low60) / lastClose;
        if (width60 > 0) {
          rangeCompression = ((high20 - low20) / lastClose) / width60;
        }
      }
    }

    // 10-session average volume against the 50-session average.
    double? baseVolumeRatio;
    if (last - 50 >= 0) {
      double sumShort = 0;
      for (int i = last - 10; i < last; i++) {
        sumShort += volumes[i];
      }
      double sumLong = 0;
      for (int i = last - 50; i < last; i++) {
        sumLong += volumes[i];
      }
      if (sumLong > 0) baseVolumeRatio = (sumShort / 10) / (sumLong / 50);
    }

    // Close location value of the signal candle.
    final Candle signal = candles[last];
    double? closeLocationValue;
    final double barRange = signal.high - signal.low;
    if (barRange > 0) {
      closeLocationValue =
          ((signal.close - signal.low) / barRange).clamp(0.0, 1.0).toDouble();
    }

    // Extension: how far price has already travelled past the trigger level
    // and the short EMA, so chased entries can be penalised.
    final double? extensionAboveTrigger = priorHigh != null && priorHigh > 0
        ? (closes[last] - priorHigh) / priorHigh * 100
        : null;
    final double? extensionBelowTrigger = priorLow != null && priorLow > 0
        ? (priorLow - closes[last]) / priorLow * 100
        : null;
    final double? emaShortValue = emaShort[last];
    final double? distanceFromEmaShortPct =
        emaShortValue != null && emaShortValue > 0
            ? (closes[last] - emaShortValue) / emaShortValue * 100
            : null;
    final double? emaMediumValue = emaMedium[last];
    final double? distanceFromEmaMediumPct =
        emaMediumValue != null && emaMediumValue > 0
            ? (closes[last] - emaMediumValue) / emaMediumValue * 100
            : null;
    final double? previousRsi = last >= 1 ? rsiSeries[last - 1] : null;
    final bool volumeAbovePrevious =
        last >= 1 && volumes[last] > volumes[last - 1];
    final MacdValues? macdNow = macd(closes);
    final MacdValues? macdBefore =
        last >= ScannerSettings.macdSlow + ScannerSettings.macdSignal
            ? macd(closes.sublist(0, last))
            : null;
    final bool macdHistogramImproving = macdNow != null &&
        macdBefore != null &&
        macdNow.histogram > macdBefore.histogram;
    final double reversalBand = settings.reversalNearSupportPct;
    final bool nearSupport = (distanceFromEmaShortPct != null &&
            distanceFromEmaShortPct.abs() <= reversalBand) ||
        (distanceFromEmaMediumPct != null &&
            distanceFromEmaMediumPct.abs() <= reversalBand);
    final bool bullishReversal = signal.close > signal.open &&
        closeLocationValue != null &&
        closeLocationValue >= 0.5 &&
        nearSupport;
    final bool bearishReversal = signal.close < signal.open &&
        closeLocationValue != null &&
        closeLocationValue <= 0.5 &&
        nearSupport;

    final List<double> benchmarkCloses =
        benchmarkCandles.map((Candle c) => c.close).toList(growable: false);
    double? stockShort = percentChange(closes, settings.rsShortLookback);
    double? benchShort =
        percentChange(benchmarkCloses, settings.rsShortLookback);
    double? stockLong = percentChange(closes, settings.rsLongLookback);
    double? benchLong = percentChange(benchmarkCloses, settings.rsLongLookback);

    bool benchmarkBullish = false;
    bool benchmarkBearish = false;
    String benchmarkRegime = 'unknown';
    if (benchmarkCloses.length > 50) {
      final List<double?> benchEma20 = ema(benchmarkCloses, 20);
      final List<double?> benchEma50 = ema(benchmarkCloses, 50);
      final double benchClose = benchmarkCloses.last;
      final double? e20 = benchEma20.last;
      final double? e50 = benchEma50.last;
      if (e20 != null && e50 != null) {
        benchmarkBullish = benchClose > e20 && e20 > e50;
        benchmarkBearish = benchClose < e20 && e20 < e50;
        benchmarkRegime = benchmarkBullish
            ? 'bullish'
            : benchmarkBearish
                ? 'bearish'
                : 'neutral';
      }
    }

    // ---- EMA slopes and ADX direction ------------------------------------
    final int slopeIndexV4 = last - settings.slopeLookback;
    bool emaShortRising = false;
    bool emaMediumRising = false;
    bool emaShortFalling = false;
    bool emaMediumFalling = false;
    if (slopeIndexV4 >= 0) {
      final double? shortNow = emaShort[last];
      final double? shortThen = emaShort[slopeIndexV4];
      final double? mediumNow = emaMedium[last];
      final double? mediumThen = emaMedium[slopeIndexV4];
      emaShortRising = shortNow != null && shortThen != null
          ? shortNow > shortThen
          : false;
      emaMediumRising = mediumNow != null && mediumThen != null
          ? mediumNow > mediumThen
          : false;
      emaShortFalling = shortNow != null && shortThen != null
          ? shortNow < shortThen
          : false;
      emaMediumFalling = mediumNow != null && mediumThen != null
          ? mediumNow < mediumThen
          : false;
    }

    bool adxRising = false;
    final AdxValues? adxNow = adx(candles, ScannerSettings.adxPeriod);
    final int adxThenIndex = last - settings.slopeLookback;
    if (adxNow != null && adxThenIndex > ScannerSettings.adxPeriod * 2) {
      final AdxValues? adxThen = adx(
        candles.sublist(0, adxThenIndex + 1),
        ScannerSettings.adxPeriod,
      );
      if (adxThen != null) adxRising = adxNow.adx > adxThen.adx;
    }

    final int swingStart = last - 5;
    final double? swingLow =
        swingStart >= 0 ? lowestBetween(lows, swingStart, last) : null;
    final double? swingHigh =
        swingStart >= 0 ? highestBetween(highs, swingStart, last) : null;
    final int structureStart =
        last - ScannerSettings.structureLookback;
    final double? structureHigh = structureStart >= 0
        ? highestBetween(highs, structureStart, last)
        : null;
    final double? structureLow = structureStart >= 0
        ? lowestBetween(lows, structureStart, last)
        : null;

    double? averageTradedValue;
    if (last - settings.volumeLookback >= 0) {
      double turnover = 0;
      for (int i = last - settings.volumeLookback; i < last; i++) {
        turnover += closes[i] * volumes[i];
      }
      averageTradedValue = turnover / settings.volumeLookback;
    }
    final double? relativeVolume = averageVolume != null && averageVolume > 0
        ? volumes[last] / averageVolume
        : null;
    final bool abnormalVolumeSpike =
        relativeVolume != null && relativeVolume > 3.0;

    return IndicatorSnapshot(
      close: closes[last],
      previousClose: closes.length > 1 ? closes[last - 1] : closes[last],
      lastTimestamp: candles[last].timestamp,
      candleCount: candles.length,
      emaShort: emaShort[last],
      emaMedium: emaMedium[last],
      emaLong: emaLong[last],
      emaMediumSlope: mediumSlope,
      rsi: rsiSeries[last],
      adx: adxNow,
      macd: macdNow,
      atr: atrValue,
      averageVolume: averageVolume,
      relativeVolume: relativeVolume,
      priorHigh: priorHigh,
      priorLow: priorLow,
      rangeHigh: priorHigh,
      rangeLow: priorLow,
      recentLow:
          recentStart >= 0 ? lowestBetween(lows, recentStart, last) : null,
      recentHigh:
          recentStart >= 0 ? highestBetween(highs, recentStart, last) : null,
      rsShort: stockShort != null && benchShort != null
          ? stockShort - benchShort
          : null,
      rsLong:
          stockLong != null && benchLong != null ? stockLong - benchLong : null,
      atrContraction: atrContraction,
      rangeCompression: rangeCompression,
      baseVolumeRatio: baseVolumeRatio,
      closeLocationValue: closeLocationValue,
      extensionAboveTrigger: extensionAboveTrigger,
      extensionBelowTrigger: extensionBelowTrigger,
      distanceFromEmaShortPct: distanceFromEmaShortPct,
      benchmarkBullish: benchmarkBullish,
      benchmarkBearish: benchmarkBearish,
      benchmarkRegime: benchmarkRegime,
      emaShortRising: emaShortRising,
      emaMediumRising: emaMediumRising,
      emaShortFalling: emaShortFalling,
      emaMediumFalling: emaMediumFalling,
      adxRising: adxRising,
      swingLow: swingLow,
      swingHigh: swingHigh,
      structureHigh: structureHigh,
      structureLow: structureLow,
      averageTradedValue: averageTradedValue,
      abnormalVolumeSpike: abnormalVolumeSpike,
      signalOpen: signal.open,
      signalHigh: signal.high,
      signalLow: signal.low,
      previousLow: last >= 1 ? lows[last - 1] : null,
      previousRsi: previousRsi,
      macdHistogramImproving: macdHistogramImproving,
      volumeAbovePrevious: volumeAbovePrevious,
      distanceFromEmaMediumPct: distanceFromEmaMediumPct,
      bullishReversal: bullishReversal,
      bearishReversal: bearishReversal,
    );
  }
}
