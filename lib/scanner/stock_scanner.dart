import '../models/candle.dart';
import '../models/scan_result.dart';
import '../models/scanner_settings.dart';
import '../models/stock.dart';
import 'indicator_calculator.dart';
import 'score_calculator.dart';

/// Turns daily candles into one explainable [ScanResult].
///
/// The scanner is pure: it never touches the network or storage, which makes
/// the rules testable and keeps the UI free of scoring logic.
class StockScanner {
  const StockScanner();

  /// Removes invalid, duplicate and incomplete candles, then sorts ascending.
  ///
  /// The current day's candle is dropped while the NSE session is still running
  /// (before 15:30 IST) because an intraday daily candle would change the close
  /// after the fact. Once today's close has passed, today's completed candle is
  /// used like any other.
  static List<Candle> cleanCandles(
    List<Candle> raw, {
    DateTime? now,
  }) {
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
    DateTime? now,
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
    );
    final ScoreEvaluation sell = ScoreCalculator.evaluate(
      snapshot: snapshot,
      settings: settings,
      direction: ScanDirection.sell,
    );
    final ScoreEvaluation chosen = buy.score >= sell.score ? buy : sell;

    // The score decides the label: a stock at or above minScore is a candidate
    // for its side. Failed conditions stay in `warnings` so the reasons remain
    // visible on the detail card instead of hiding the stock entirely.
    final bool qualifies = chosen.score >= settings.minScore;
    final List<String> warnings = <String>[...chosen.failedGates];
    if (!qualifies) {
      warnings.add(
          'Score ${chosen.score} is below the ${settings.minScore} minimum.');
    }

    return ScanResult(
      stock: stock,
      status: qualifies ? ScanStatus.candidate : ScanStatus.nearMiss,
      direction: chosen.direction,
      score: chosen.score,
      factors: chosen.factors,
      lastCandleDate: clean.last.timestamp,
      evaluatedAt: evaluatedAt,
      quote: quote,
      setup: chosen.setup,
      warnings: warnings,
      metrics: <String, double>{
        'close': snapshot.close,
        if (snapshot.emaShort != null) 'emaShort': snapshot.emaShort!,
        if (snapshot.emaMedium != null) 'emaMedium': snapshot.emaMedium!,
        if (snapshot.emaLong != null) 'emaLong': snapshot.emaLong!,
        if (snapshot.rsi != null) 'rsi': snapshot.rsi!,
        if (snapshot.adx != null) 'adx': snapshot.adx!.adx,
        if (snapshot.adx != null) 'plusDi': snapshot.adx!.plusDi,
        if (snapshot.adx != null) 'minusDi': snapshot.adx!.minusDi,
        if (snapshot.atr != null) 'atr': snapshot.atr!,
        if (snapshot.relativeVolume != null)
          'relativeVolume': snapshot.relativeVolume!,
        if (snapshot.priorHigh != null) 'priorHigh': snapshot.priorHigh!,
        if (snapshot.priorLow != null) 'priorLow': snapshot.priorLow!,
        if (snapshot.rsShort != null) 'rsShort': snapshot.rsShort!,
        if (snapshot.rsLong != null) 'rsLong': snapshot.rsLong!,
      },
    );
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
