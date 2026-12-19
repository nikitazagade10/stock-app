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

  /// EMA9 above EMA20 and price above EMA20 (mirrored for SELL).
  final bool emaAligned;

  /// Higher low or a candle in the trade direction.
  final bool priceActionPassed;

  /// Failed conditions, in readable form.
  final List<String> reasons;

  final double? lastClose;
  final DateTime? lastTimestamp;

  /// Latest hourly volume vs the same time-of-day slot over prior sessions.
  final double? volumeRatio;

  bool get isUsable => lastClose != null && lastTimestamp != null;

  /// The V6 confirmation gate: a usable 1H series with at least 8 of 20 points.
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

  static const int emaPoints = 3;
  static const int pricePoints = 2;
  static const int rsiPoints = 3;
  static const int adxPoints = 2;
  static const int diPoints = 2;
  static const int macdPoints = 3;
  static const int priceActionPoints = 3;
  static const int volumePoints = 2;

  /// Hourly candles up to and including the first completed 1H bar of the
  /// session after [signalSession].
  ///
  /// V6 runs the 1H check on the first completed 1H bar of the NEXT session.
  /// No 1H bar from the signal day can be the entry. Returns an empty list
  /// when that next-session bar does not exist yet.
  static List<Candle> entrySeries(
    List<Candle> hourly,
    DateTime signalSession, {
    DateTime? now,
  }) {
    final List<Candle> clean = cleanHourly(hourly, now: now);
    int entryIndex = -1;
    for (int i = 0; i < clean.length; i++) {
      if (_istDate(clean[i].timestamp).isAfter(signalSession)) {
        entryIndex = i;
        break;
      }
    }
    if (entryIndex < 0) return const <Candle>[];
    return clean.sublist(0, entryIndex + 1);
  }

  /// Calendar day of [value] in India Standard Time.
  static DateTime _istDate(DateTime value) {
    final DateTime ist = value.toUtc().add(const Duration(hours: 5, minutes: 30));
    return DateTime(ist.year, ist.month, ist.day);
  }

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
    final List<double?> emaFast = IndicatorCalculator.ema(closes, 9);
    final List<double?> emaSlow = IndicatorCalculator.ema(closes, 20);
    final List<double?> rsiSeries =
        IndicatorCalculator.rsi(closes, settings.rsiPeriod);
    final MacdValues? macd = IndicatorCalculator.macd(closes);
    final MacdValues? macdBefore = last >= 26 + 9
        ? IndicatorCalculator.macd(closes.sublist(0, last))
        : null;
    final AdxValues? adx =
        IndicatorCalculator.adx(clean, ScannerSettings.adxPeriod);
    final AdxValues? adxBefore = last - 5 > ScannerSettings.adxPeriod * 2
        ? IndicatorCalculator.adx(
            clean.sublist(0, last - 4), ScannerSettings.adxPeriod)
        : null;

    final Candle signal = clean[last];
    final double close = signal.close;
    final double? fast = emaFast[last];
    final double? slow = emaSlow[last];
    final List<String> reasons = <String>[];

    // ---- EMA stack (3) and price above the fast EMA (2) -------------------
    final bool emaAligned = fast != null &&
        slow != null &&
        (isBuy ? fast > slow : fast < slow);
    final bool priceOk = slow != null && (isBuy ? close > slow : close < slow);
    if (!emaAligned) {
      reasons.add(isBuy
          ? '1H EMA9 is not above EMA20.'
          : '1H EMA9 is not below EMA20.');
    }
    if (!priceOk) {
      reasons.add(isBuy
          ? '1H price is not above EMA20.'
          : '1H price is not below EMA20.');
    }

    // ---- RSI (3) ----------------------------------------------------------
    final double? rsi = rsiSeries[last];
    final double rsiLow =
        isBuy ? settings.hourlyRsiBuyMin : settings.hourlyRsiSellMin;
    final double rsiHigh =
        isBuy ? settings.hourlyRsiBuyMax : settings.hourlyRsiSellMax;
    final bool rsiOk = rsi != null && rsi >= rsiLow && rsi <= rsiHigh;
    if (!rsiOk) {
      reasons.add('1H RSI ${rsi?.toStringAsFixed(1) ?? 'n/a'} is outside '
          '${rsiLow.toStringAsFixed(0)}-${rsiHigh.toStringAsFixed(0)}.');
    }

    // ---- ADX (2) and DI direction (2) ------------------------------------
    final bool adxRising =
        adx != null && adxBefore != null && adx.adx > adxBefore.adx;
    final bool adxOk = adx != null && adx.adx >= settings.hourlyAdxThreshold;
    if (!adxOk) {
      reasons.add('1H ADX is below '
          '${settings.hourlyAdxThreshold.toStringAsFixed(0)}.');
    }
    final bool diOk = adx != null &&
        (isBuy ? adx.plusDi > adx.minusDi : adx.minusDi > adx.plusDi);
    if (!diOk) {
      reasons.add(isBuy
          ? '1H -DI is not below +DI.'
          : '1H +DI is not below -DI.');
    }

    // ---- MACD (3) ---------------------------------------------------------
    final bool macdAligned =
        macd != null && (isBuy ? macd.isBullish : macd.isBearish);
    final bool macdImproving = macd != null &&
        macdBefore != null &&
        macd.histogram > macdBefore.histogram;
    final bool macdOk = macdAligned || macdImproving;
    if (!macdOk) {
      reasons.add('1H MACD is not aligned and its histogram is not improving.');
    }

    // ---- Price action: higher low or a candle in the trade direction (3) --
    final double? previousLow = last >= 1 ? clean[last - 1].low : null;
    final double? previousHigh = last >= 1 ? clean[last - 1].high : null;
    final bool higherLow = isBuy
        ? previousLow != null && signal.low > previousLow
        : previousHigh != null && signal.high < previousHigh;
    final bool directionalCandle =
        isBuy ? signal.close > signal.open : signal.close < signal.open;
    final bool priceActionPassed = higherLow || directionalCandle;
    if (!priceActionPassed) {
      reasons.add(isBuy
          ? '1H bar is not bullish and has no higher low.'
          : '1H bar is not bearish and has no lower high.');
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
    if (priceOk) score += pricePoints;
    if (rsiOk) score += rsiPoints;
    if (adxOk) score += adxPoints;
    if (diOk) score += diPoints;
    if (macdOk) score += macdPoints;
    if (priceActionPassed) score += priceActionPoints;
    if (volumeOk) score += volumePoints;

    final List<ScoreFactor> factors = <ScoreFactor>[
      ScoreFactor(
        key: 'hourly_ema',
        label: '1H EMA9 above EMA20',
        earned: emaAligned ? emaPoints : 0,
        max: emaPoints,
        passed: emaAligned,
        note: 'EMA9 ${fast?.toStringAsFixed(2) ?? 'n/a'}, EMA20 '
            '${slow?.toStringAsFixed(2) ?? 'n/a'}.',
      ),
      ScoreFactor(
        key: 'hourly_price',
        label: '1H price above EMA20',
        earned: priceOk ? pricePoints : 0,
        max: pricePoints,
        passed: priceOk,
        note: 'Price ${close.toStringAsFixed(2)} vs EMA20 '
            '${slow?.toStringAsFixed(2) ?? 'n/a'}.',
      ),
      ScoreFactor(
        key: 'hourly_rsi',
        label: '1H RSI',
        earned: rsiOk ? rsiPoints : 0,
        max: rsiPoints,
        passed: rsiOk,
        note: 'RSI ${rsi?.toStringAsFixed(1) ?? 'n/a'} '
            '(needs ${rsiLow.toStringAsFixed(0)}-${rsiHigh.toStringAsFixed(0)}).',
      ),
      ScoreFactor(
        key: 'hourly_adx',
        label: '1H ADX at least ${settings.hourlyAdxThreshold.toStringAsFixed(0)}',
        earned: adxOk ? adxPoints : 0,
        max: adxPoints,
        passed: adxOk,
        note: adx == null
            ? 'ADX unavailable.'
            : 'ADX ${adx.adx.toStringAsFixed(1)} '
                '(${adxRising ? 'rising' : 'not rising'}).',
      ),
      ScoreFactor(
        key: 'hourly_di',
        label: '1H DI direction',
        earned: diOk ? diPoints : 0,
        max: diPoints,
        passed: diOk,
        note: adx == null
            ? 'DI unavailable.'
            : '+DI ${adx.plusDi.toStringAsFixed(1)}, -DI ${adx.minusDi.toStringAsFixed(1)}.',
      ),
      ScoreFactor(
        key: 'hourly_macd',
        label: '1H MACD',
        earned: macdOk ? macdPoints : 0,
        max: macdPoints,
        passed: macdOk,
        note: macd == null
            ? 'MACD unavailable.'
            : 'Histogram ${macd.histogram.toStringAsFixed(2)} '
                '(${macdImproving ? 'improving' : 'not improving'}).',
      ),
      ScoreFactor(
        key: 'hourly_price_action',
        label: '1H higher low or candle direction',
        earned: priceActionPassed ? priceActionPoints : 0,
        max: priceActionPoints,
        passed: priceActionPassed,
        note: higherLow
            ? 'Higher low than the previous 1H bar.'
            : directionalCandle
                ? (isBuy ? 'Bullish 1H candle.' : 'Bearish 1H candle.')
                : 'Neither a higher low nor a directional candle.',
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
      emaAligned: emaAligned && priceOk,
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
