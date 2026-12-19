import '../models/candle.dart';
import '../models/scan_result.dart';
import '../models/scanner_settings.dart';
import '../models/stock.dart';
import '../risk/position_sizing.dart';
import 'hourly_confirmation.dart';
import 'indicator_calculator.dart';
import 'score_calculator.dart';

/// Turns daily (and optional hourly) candles into one explainable [ScanResult].
///
/// The scanner is pure: it never touches the network or storage, which makes
/// the rules testable and keeps the UI free of scoring logic.
///
/// V5 flow:
/// 1. clean and validate the daily series, drop forming candles;
/// 2. compute the indicator snapshot;
/// 3. score BUY and SELL independently;
/// 4. pick the side with the stronger evidence that also passes its filters;
/// 5. confirm with completed 1H candles when they are available;
/// 6. size the trade from the stop distance and classify the signal.
class StockScanner {
  const StockScanner();

  /// Removes invalid, duplicate and incomplete candles, then sorts ascending.
  ///
  /// The current day's candle is dropped while the NSE session is still running
  /// (before 15:30 IST) because an intraday daily candle would change the close
  /// after the fact. Once today's close has passed, today's completed candle is
  /// used like any other.
  static List<Candle> cleanCandles(List<Candle> raw, {DateTime? now}) {
    final DateTime moment = now ?? DateTime.now();
    final DateTime today = _exchangeDate(moment);
    final DateTime cutoff =
        _sessionClosed(moment) ? today.add(const Duration(days: 1)) : today;
    final Map<DateTime, Candle> byDay = <DateTime, Candle>{};
    for (final Candle candle in raw) {
      if (!candle.isValid) continue;
      final DateTime day = candle.sessionDate;
      if (!day.isBefore(cutoff)) continue; // forming or future candle
      byDay[day] = candle;
    }
    final List<Candle> cleaned = byDay.values.toList();
    cleaned.sort((Candle a, Candle b) => a.timestamp.compareTo(b.timestamp));
    return cleaned;
  }

  ScanResult scan({
    required Stock stock,
    required List<Candle> candles,
    required List<Candle> benchmarkCandles,
    required ScannerSettings settings,
    StockQuote? quote,
    List<Candle>? hourlyCandles,
    DateTime? now,
    String? sector,
    double? sectorStrength,
    double? marketBreadthPct,
  }) {
    final DateTime evaluatedAt = now ?? DateTime.now();
    final List<Candle> clean = cleanCandles(candles, now: evaluatedAt);
    final List<Candle> benchmark =
        cleanCandles(benchmarkCandles, now: evaluatedAt);

    if (clean.length < settings.requiredCandles) {
      return ScanResult.insufficient(
        stock: stock,
        evaluatedAt: evaluatedAt,
        reason:
            'Only ${clean.length} completed daily candles; ${settings.requiredCandles} are needed for the configured periods.',
        filters: <FilterCheck>[
          FilterCheck(
            key: 'data',
            label: 'Sufficient completed daily data',
            passed: false,
            detail: '${clean.length} of ${settings.requiredCandles} candles.',
          ),
        ],
      );
    }
    if (benchmark.length < settings.rsLongLookback + 5) {
      return ScanResult.insufficient(
        stock: stock,
        evaluatedAt: evaluatedAt,
        reason:
            'Benchmark (${settings.rsLongLookback}-day) history is unavailable.',
      );
    }

    final DateTime lastSession = clean.last.sessionDate;
    final int ageInDays =
        _exchangeDate(evaluatedAt).difference(lastSession).inDays;
    if (ageInDays > settings.maxStaleDays) {
      return ScanResult.stale(
        stock: stock,
        evaluatedAt: evaluatedAt,
        lastCandleDate: clean.last.timestamp,
        reason:
            'Last completed candle is from ${lastSession.toIso8601String().split("T").first} '
            '($ageInDays days old, limit ${settings.maxStaleDays}).',
      );
    }

    final IndicatorSnapshot snapshot = IndicatorCalculator.snapshot(
      candles: clean,
      benchmarkCandles: benchmark,
      settings: settings,
    );
    if (!snapshot.hasIndicators) {
      return ScanResult.insufficient(
        stock: stock,
        evaluatedAt: evaluatedAt,
        reason: 'Indicators could not be computed from the available history.',
      );
    }

    final ScoreEvaluation buy = ScoreCalculator.evaluate(
      snapshot: snapshot,
      settings: settings,
      direction: ScanDirection.buy,
      sectorStrength: sectorStrength,
    );
    final ScoreEvaluation sell = ScoreCalculator.evaluate(
      snapshot: snapshot,
      settings: settings,
      direction: ScanDirection.sell,
      sectorStrength: sectorStrength,
    );

    // Prefer the side that clears its mandatory filters. If both clear (or both
    // fail), the higher score decides.
    ScoreEvaluation chosen;
    if (buy.passesFilters != sell.passesFilters) {
      chosen = buy.passesFilters ? buy : sell;
    } else {
      chosen = buy.score >= sell.score ? buy : sell;
    }

    // ---- 1H confirmation --------------------------------------------------
    final bool hourlyRequired = settings.hourlyConfirmationEnabled;
    // An empty series means the provider returned nothing. Treat it like a
    // missing series, so the card stays "pending" and the warning says why.
    final bool hourlyDataEmpty = hourlyCandles != null && hourlyCandles.isEmpty;
    HourlyEvaluation? hourly;
    bool hourlyAwaitingNextSession = false;
    if (hourlyRequired &&
        hourlyCandles != null &&
        hourlyCandles.isNotEmpty) {
      // V6: the entry is the close of the first completed 1H bar of the
      // session after the signal day. No 1H bar of the signal day is used
      // as the entry.
      final List<Candle> entrySeries = HourlyConfirmation.entrySeries(
        hourlyCandles,
        lastSession,
        now: evaluatedAt,
      );
      if (entrySeries.isEmpty) {
        hourlyAwaitingNextSession =
            chosen.passesFilters && chosen.score >= settings.minScoreWeak;
      } else if (chosen.passesFilters &&
          chosen.score >= settings.minScoreWeak) {
        hourly = HourlyConfirmation.evaluate(
          candles: entrySeries,
          direction: chosen.direction,
          settings: settings,
          dailyLevel: chosen.setup?.structureLevel,
          now: evaluatedAt,
        );
        // A confirmed entry is the close of that 1H bar, so the plan and the
        // reward-to-risk ratio are recalculated from that executable price.
        if (hourly.meets(settings: settings, direction: chosen.direction)) {
          chosen = ScoreCalculator.evaluate(
            snapshot: snapshot,
            settings: settings,
            direction: chosen.direction,
            entryOverride: hourly.lastClose,
            sectorStrength: sectorStrength,
          );
        }
      }
    }
    final bool hourlyConfirmed =
        !hourlyRequired || (hourly?.meets(settings: settings, direction: chosen.direction) ?? false);

    // ---- Classification ---------------------------------------------------
    final ScanStatus status = classify(
      chosen: chosen,
      settings: settings,
      hourlyRequired: hourlyRequired,
      hourlyAvailable: hourly != null,
      hourlyConfirmed: hourlyConfirmed,
    );

    final List<String> warnings = <String>[...chosen.failedFilterDetails];
    if (chosen.passesFilters && chosen.score < settings.minScoreCandidate) {
      warnings.add(
          'Daily score ${chosen.score} is below the ${settings.minScoreCandidate} candidate floor.');
    }
    if (hourlyRequired) {
      if (hourly == null) {
        if (!chosen.passesFilters) {
          warnings.add(
              '1H confirmation is skipped because a daily filter failed.');
        } else if (hourlyAwaitingNextSession) {
          warnings.add(
              'Waiting for the first completed 1H bar of the session after the '
              'signal day; the 1H check runs then and its close becomes the entry.');
        } else {
          warnings.add(hourlyDataEmpty
              ? 'FYERS returned no hourly candles for this symbol, so the 1H entry could not be checked.'
              : hourlyCandles == null
                  ? '1H confirmation data is not available yet.'
                  : '1H confirmation was not needed until the daily filters passed.');
        }
      } else {
        warnings.addAll(hourly.reasons);
        if (hourly.score < settings.minHourlyScore) {
          warnings.add(
              '1H confirmation score ${hourly.score}/20 is below the ${settings.minHourlyScore}/20 minimum.');
        }
      }
    }
    if (chosen.direction == ScanDirection.sell) {
      warnings.add(
          'A bearish signal is an exit / reduce / avoid view for cash holdings, not a short-selling instruction.');
    }

    final TradeSetup? setup = chosen.setup;
    final PositionPlan plan = PositionSizer.size(
      settings: settings,
      entry: setup?.entry,
      stop: setup?.stop,
    );

    final Map<String, double> metrics = <String, double>{
      'close': snapshot.close,
      'buyScore': buy.score.toDouble(),
      'sellScore': sell.score.toDouble(),
      if (snapshot.emaShort != null) 'emaShort': snapshot.emaShort!,
      if (snapshot.emaMedium != null) 'emaMedium': snapshot.emaMedium!,
      if (snapshot.emaLong != null) 'emaLong': snapshot.emaLong!,
      if (snapshot.rsi != null) 'rsi': snapshot.rsi!,
      if (snapshot.adx != null) 'adx': snapshot.adx!.adx,
      if (snapshot.adx != null) 'plusDi': snapshot.adx!.plusDi,
      if (snapshot.adx != null) 'minusDi': snapshot.adx!.minusDi,
      if (snapshot.atr != null) 'atr': snapshot.atr!,
      if (snapshot.macd != null) 'macdSignal': snapshot.macd!.signal,
      if (snapshot.macd != null) 'macdHistogram': snapshot.macd!.histogram,
      if (snapshot.relativeVolume != null)
        'relativeVolume': snapshot.relativeVolume!,
      if (snapshot.averageTradedValue != null)
        'averageTradedValue': snapshot.averageTradedValue!,
      if (snapshot.priorHigh != null) 'priorHigh': snapshot.priorHigh!,
      if (snapshot.priorLow != null) 'priorLow': snapshot.priorLow!,
      if (snapshot.swingLow != null) 'swingLow': snapshot.swingLow!,
      if (snapshot.swingHigh != null) 'swingHigh': snapshot.swingHigh!,
      if (snapshot.structureHigh != null) 'structureHigh': snapshot.structureHigh!,
      if (snapshot.structureLow != null) 'structureLow': snapshot.structureLow!,
      if (snapshot.rsShort != null) 'rsShort': snapshot.rsShort!,
      if (snapshot.rsLong != null) 'rsLong': snapshot.rsLong!,
      if (hourly?.score != null) 'hourlyScore': hourly!.score.toDouble(),
      'filtersPassed': chosen.filters.where((FilterCheck f) => f.passed).length.toDouble(),
      'filtersTotal': chosen.filters.length.toDouble(),
    };

    return ScanResult(
      stock: stock,
      status: status,
      direction: chosen.direction,
      score: chosen.score,
      factors: chosen.factors,
      lastCandleDate: clean.last.timestamp,
      evaluatedAt: evaluatedAt,
      quote: quote,
      setup: setup,
      warnings: warnings,
      metrics: metrics,
      buyScore: buy.score,
      sellScore: sell.score,
      factorsSell: chosen.direction == ScanDirection.buy
          ? sell.factors
          : buy.factors,
      filters: chosen.filters,
      hourlyScore: hourly?.score,
      hourlyFactors: hourly?.factors ?? const <ScoreFactor>[],
      hourlyTimestamp: hourly?.lastTimestamp,
      hourlyNote: hourly == null
          ? null
          : '1H confirmation ${hourly.score}/20. '
              '${hourly.reasons.isEmpty ? 'All confirmation checks passed.' : hourly.reasons.join(' ')}',
      positionSize: plan.isValid ? plan.quantity : null,
      riskAmount: plan.isValid ? plan.riskAmount : null,
      marketRegime: snapshot.benchmarkRegime,
      marketBreadthPct: marketBreadthPct,
      sector: sector,
      sectorStrength: sectorStrength,
      dataTimestamp: clean.last.timestamp,
      setupType: chosen.setupType,
    );
  }

  /// Maps a daily evaluation and its 1H state to the final status.
  ///
  /// A high score never qualifies a trade on its own: every mandatory filter
  /// must pass, and a strong signal needs the 1H confirmation when that is
  /// switched on.
  static ScanStatus classify({
    required ScoreEvaluation chosen,
    required ScannerSettings settings,
    required bool hourlyRequired,
    required bool hourlyAvailable,
    required bool hourlyConfirmed,
  }) {
    if (!chosen.passesFilters) return ScanStatus.nearMiss;
    final bool candidateScore = chosen.score >= settings.minScoreCandidate;
    if (candidateScore && (!hourlyRequired || hourlyConfirmed)) {
      return ScanStatus.candidate;
    }
    if (chosen.score >= settings.minScoreWatchlist ||
        (hourlyRequired && !hourlyAvailable && candidateScore)) {
      return ScanStatus.watchlist;
    }
    return ScanStatus.nearMiss;
  }

  /// Calendar day of [value] in India Standard Time.
  static DateTime _exchangeDate(DateTime value) {
    final DateTime ist =
        value.toUtc().add(const Duration(hours: 5, minutes: 30));
    return DateTime(ist.year, ist.month, ist.day);
  }

  /// True once the NSE cash session close (15:30 IST) has passed today.
  static bool _sessionClosed(DateTime value) {
    final DateTime ist =
        value.toUtc().add(const Duration(hours: 5, minutes: 30));
    return ist.hour * 60 + ist.minute >= 15 * 60 + 30;
  }
}
