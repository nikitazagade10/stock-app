import '../models/candle.dart';
import '../models/scan_result.dart';
import '../models/scanner_settings.dart';
import 'indicator_calculator.dart';

/// Result of the 1H entry confirmation.
class HourlyEvaluation {
  const HourlyEvaluation({
    required this.score,
    required this.factors,
    required this.emaAligned,
    required this.priceActionPassed,
    required this.reasons,
    this.lastClose,
    this.lastTimestamp,
    this.volumeRatio,
  });

  final int score;
  final List<ScoreFactor> factors;

  /// EMA20/EMA50 alignment with a rising/falling EMA20 (5 bars).
  final bool emaAligned;

  /// Breakout continuation or a successful retest.
  final bool priceActionPassed;

  /// Failed conditions, in readable form.
  final List<String> reasons;

  final double? lastClose;
  final DateTime? lastTimestamp;

  /// Latest hourly volume vs the same time-of-day slot over prior sessions.
  final double? volumeRatio;

  bool get isUsable => lastClose != null && lastTimestamp != null;

  /// The confirmation rule: a usable 1H series with at least the minimum score.
  ///
  /// EMA alignment and price action already earn points inside the 20-point
  /// total, so they are reported as factors, not added as a second gate. A
  /// separate gate on top of the score made a 15/20 requirement unreachable in
  /// practice, because all checks had to be true on the same last hourly bar.
  bool meets({
    required ScannerSettings settings,
    required ScanDirection direction,
  }) =>
      isUsable && score >= settings.minHourlyScore && lastClose! > 0;

  static const int maxScore = 20;
}

/// Scores 1H entry confirmation on completed hourly candles.
///
/// The daily chart selects the stock; this engine decides whether price action
/// on the 1H chart supports entering now. Volume is compared with the same
/// time-of-day slot over previous sessions, never with a whole-day average.
class HourlyConfirmation {
  const HourlyConfirmation._();

  static const int emaPoints = 5;
  static const int rsiPoints = 3;
  static const int adxPoints = 4;
  static const int macdPoints = 3;
  static const int priceActionPoints = 3;
  static const int volumePoints = 2;

  /// Removes invalid, duplicate and still-forming hourly candles.
  ///
  /// FYERS intraday rows carry the candle start time, so a candle is complete
  /// once one hour has passed since that timestamp.
  static List<Candle> cleanHourly(List<Candle> raw, {DateTime? now}) {
    final DateTime moment = now ?? DateTime.now();
    final DateTime cutoff = moment.subtract(const Duration(minutes: 59));
    final Map<int, Candle> byTime = <int, Candle>{};
    for (final Candle candle in raw) {
      if (!candle.isValid) continue;
      if (candle.timestamp.isAfter(cutoff)) continue;
      byTime[candle.timestamp.millisecondsSinceEpoch] = candle;
    }
    final List<Candle> cleaned = byTime.values.toList()
      ..sort((Candle a, Candle b) => a.timestamp.compareTo(b.timestamp));
    return cleaned;
  }

  static HourlyEvaluation evaluate({
    required List<Candle> candles,
    required ScanDirection direction,
    required ScannerSettings settings,
    double? dailyLevel,
    DateTime? now,
  }) {
    final bool isBuy = direction == ScanDirection.buy;
    final List<Candle> clean = cleanHourly(candles, now: now);
    if (clean.length < 60) {
      return HourlyEvaluation(
        score: 0,
        factors: const <ScoreFactor>[],
        emaAligned: false,
        priceActionPassed: false,
        reasons: <String>[
          'Need at least 60 completed hourly candles; only ${clean.length} are available.',
        ],
      );
    }

    final List<double> closes =
        clean.map((Candle c) => c.close).toList(growable: false);
    final List<double> volumes =
        clean.map((Candle c) => c.volume).toList(growable: false);
    final int last = clean.length - 1;
    final List<double?> ema20 = IndicatorCalculator.ema(closes, 20);
    final List<double?> ema50 = IndicatorCalculator.ema(closes, 50);
    final List<double?> rsiSeries = IndicatorCalculator.rsi(closes, settings.rsiPeriod);
    final MacdValues? macd = IndicatorCalculator.macd(closes);
    final AdxValues? adx = IndicatorCalculator.adx(clean, ScannerSettings.adxPeriod);
    final AdxValues? adxBefore = last - 5 > ScannerSettings.adxPeriod * 2
        ? IndicatorCalculator.adx(
            clean.sublist(0, last - 4), ScannerSettings.adxPeriod)
        : null;

    final double close = closes[last];
    final double? e20 = ema20[last];
    final double? e50 = ema50[last];
    final double? e20Before = last - 5 >= 0 ? ema20[last - 5] : null;
    final List<String> reasons = <String>[];

    // ---- EMA alignment (5) ------------------------------------------------
    bool emaAligned = false;
    if (e20 != null && e50 != null && e20Before != null) {
      emaAligned = isBuy
          ? close > e20 && e20 > e50 && e20 > e20Before
          : close < e20 && e20 < e50 && e20 < e20Before;
    }
    if (!emaAligned) {
      reasons.add(isBuy
          ? '1H price is not above EMA20 above EMA50 with a rising EMA20.'
          : '1H price is not below EMA20 below EMA50 with a falling EMA20.');
    }

    // ---- RSI (3) -----------------------------------------------------------
    final double? rsi = rsiSeries[last];
    final double rsiLow = isBuy ? settings.hourlyRsiBuyMin : settings.hourlyRsiSellMin;
    final double rsiHigh =
        isBuy ? settings.hourlyRsiBuyMax : settings.hourlyRsiSellMax;
    final bool rsiOk = rsi != null && rsi >= rsiLow && rsi <= rsiHigh;
    if (!rsiOk) {
      reasons.add('1H RSI ${rsi?.toStringAsFixed(1) ?? 'n/a'} is outside '
          '${rsiLow.toStringAsFixed(0)}-${rsiHigh.toStringAsFixed(0)}.');
    }

    // ---- ADX with direction (4) ------------------------------------------
    final bool adxRising =
        adx != null && adxBefore != null && adx.adx > adxBefore.adx;
    final bool diOk = adx != null &&
        (isBuy ? adx.plusDi > adx.minusDi : adx.minusDi > adx.plusDi);
    final bool adxOk =
        adx != null && adx.adx >= settings.hourlyAdxThreshold && adxRising && diOk;
    if (!adxOk) {
      reasons.add('1H ADX is not above '
          '${settings.hourlyAdxThreshold.toStringAsFixed(0)} and rising with '
          'the correct DI direction.');
    }

    // ---- MACD (3) ---------------------------------------------------------
    final bool macdOk =
        macd != null && (isBuy ? macd.isBullish : macd.isBearish);
    if (!macdOk) {
      reasons.add('1H MACD is not aligned with the trade direction.');
    }

    // ---- Price action (3) ------------------------------------------------
    double? priorExtreme;
    if (last - 20 >= 0) {
      priorExtreme = isBuy
          ? IndicatorCalculator.highestBetween(
              clean.map((Candle c) => c.high).toList(growable: false),
              last - 20,
              last)
          : IndicatorCalculator.lowestBetween(
              clean.map((Candle c) => c.low).toList(growable: false),
              last - 20,
              last);
    }
    final Candle signal = clean[last];
    final bool continuation = priorExtreme != null &&
        (isBuy ? close > priorExtreme : close < priorExtreme);
    final bool retest = e20 != null &&
        (isBuy
            ? signal.low <= e20 && close > e20
            : signal.high >= e20 && close < e20);
    final bool levelHold = dailyLevel != null && dailyLevel > 0 &&
        (isBuy ? close >= dailyLevel : close <= dailyLevel);
    final bool priceActionPassed = continuation || (retest && levelHold);
    if (!priceActionPassed) {
      reasons.add(isBuy
          ? '1H price is neither continuing above its 20-bar high nor holding a retest above the daily breakout level.'
          : '1H price is neither continuing below its 20-bar low nor holding a retest below the daily breakdown level.');
    }

    // ---- Volume for the same time-of-day slot (2) ------------------------
    final int slot = _slotOf(signal.timestamp);
    final List<double> slotVolumes = <double>[];
    for (int i = 0; i < last; i++) {
      if (_slotOf(clean[i].timestamp) != slot) continue;
      slotVolumes.add(volumes[i]);
    }
    double? volumeRatio;
    if (slotVolumes.length >= 5) {
      final List<double> window = slotVolumes.length <= 20
          ? slotVolumes
          : slotVolumes.sublist(slotVolumes.length - 20);
      final double average =
          window.reduce((double a, double b) => a + b) / window.length;
      if (average > 0) volumeRatio = volumes[last] / average;
    }
    final bool volumeOk =
        volumeRatio != null && volumeRatio >= settings.hourlyVolumeMultiplier;
    if (!volumeOk) {
      reasons.add(volumeRatio == null
          ? 'Not enough history for this 1H time-of-day volume slot.'
          : '1H volume is ${volumeRatio.toStringAsFixed(2)}x the same slot average '
              '(needs ${settings.hourlyVolumeMultiplier.toStringAsFixed(2)}x).');
    }

    int score = 0;
    if (emaAligned) score += emaPoints;
    if (rsiOk) score += rsiPoints;
    if (adxOk) score += adxPoints;
    if (macdOk) score += macdPoints;
    if (priceActionPassed) score += priceActionPoints;
    if (volumeOk) score += volumePoints;

    final List<ScoreFactor> factors = <ScoreFactor>[
      ScoreFactor(
        key: 'hourly_ema',
        label: '1H EMA alignment',
        earned: emaAligned ? emaPoints : 0,
        max: emaPoints,
        passed: emaAligned,
        note: 'Price ${close.toStringAsFixed(2)}, EMA20 '
            '${e20?.toStringAsFixed(2) ?? 'n/a'}, EMA50 '
            '${e50?.toStringAsFixed(2) ?? 'n/a'}.',
      ),
      ScoreFactor(
        key: 'hourly_rsi',
        label: '1H RSI',
        earned: rsiOk ? rsiPoints : 0,
        max: rsiPoints,
        passed: rsiOk,
        note: 'RSI ${rsi?.toStringAsFixed(1) ?? 'n/a'}.',
      ),
      ScoreFactor(
        key: 'hourly_adx',
        label: '1H ADX / DI',
        earned: adxOk ? adxPoints : 0,
        max: adxPoints,
        passed: adxOk,
        note: adx == null
            ? 'ADX unavailable.'
            : 'ADX ${adx.adx.toStringAsFixed(1)} '
                '(${adxRising ? 'rising' : 'not rising'}), +DI '
                '${adx.plusDi.toStringAsFixed(1)}, -DI ${adx.minusDi.toStringAsFixed(1)}.',
      ),
      ScoreFactor(
        key: 'hourly_macd',
        label: '1H MACD',
        earned: macdOk ? macdPoints : 0,
        max: macdPoints,
        passed: macdOk,
        note: macd == null
            ? 'MACD unavailable.'
            : 'Histogram ${macd.histogram.toStringAsFixed(2)}.',
      ),
      ScoreFactor(
        key: 'hourly_price_action',
        label: '1H price action',
        earned: priceActionPassed ? priceActionPoints : 0,
        max: priceActionPoints,
        passed: priceActionPassed,
        note: continuation
            ? 'Continuation beyond the prior 20 hourly bars.'
            : retest
                ? 'Retest of the hourly EMA held.'
                : 'No continuation or held retest.',
      ),
      ScoreFactor(
        key: 'hourly_volume',
        label: '1H volume for this slot',
        earned: volumeOk ? volumePoints : 0,
        max: volumePoints,
        passed: volumeOk,
        note: volumeRatio == null
            ? 'Slot history unavailable.'
            : '${volumeRatio.toStringAsFixed(2)}x the same slot over prior sessions.',
      ),
    ];

    return HourlyEvaluation(
      score: score,
      factors: factors,
      emaAligned: emaAligned,
      priceActionPassed: priceActionPassed,
      reasons: reasons,
      lastClose: close,
      lastTimestamp: signal.timestamp,
      volumeRatio: volumeRatio,
    );
  }

  /// Minutes since midnight in IST, used as the time-of-day slot key.
  static int _slotOf(DateTime value) {
    final DateTime ist = value.toUtc().add(const Duration(hours: 5, minutes: 30));
    return ist.hour * 60 + ist.minute;
  }
}
