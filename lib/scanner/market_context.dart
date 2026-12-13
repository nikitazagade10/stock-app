import '../models/candle.dart';
import '../models/market_index.dart';
import '../models/scan_result.dart';
import 'indicator_calculator.dart';

/// Market regime, breadth and sector context.
///
/// These numbers are context and ranking inputs. They become mandatory filters
/// only when the user switches the matching setting on.
class MarketContext {
  const MarketContext._();

  /// Nifty regime from close versus EMA20/EMA50.
  ///
  /// `bullish`: close > EMA20 > EMA50. `bearish`: close < EMA20 < EMA50.
  /// Anything else is `neutral`. The result is never guessed from a quote
  /// alone; it comes from completed daily candles.
  static String regime(List<Candle> benchmark) {
    final List<Candle> clean = _clean(benchmark);
    if (clean.length < 55) return 'unknown';
    final List<double> closes =
        clean.map((Candle c) => c.close).toList(growable: false);
    final double close = closes.last;
    final double? ema20 = IndicatorCalculator.ema(closes, 20).last;
    final double? ema50 = IndicatorCalculator.ema(closes, 50).last;
    if (ema20 == null || ema50 == null) return 'unknown';
    if (close > ema20 && ema20 > ema50) return 'bullish';
    if (close < ema20 && ema20 < ema50) return 'bearish';
    return 'neutral';
  }

  /// Percentage of the scored universe that closed above its EMA50.
  ///
  /// This uses the scan's own results (the liquid NSE universe), not the whole
  /// Nifty 500. It is labelled as such in the UI.
  static double? breadth(List<ScanResult> results) {
    double above = 0;
    double total = 0;
    for (final ScanResult result in results) {
      final double? close = result.metrics['close'];
      final double? ema50 = result.metrics['emaMedium'];
      if (close == null || ema50 == null || ema50 <= 0) continue;
      total++;
      if (close > ema50) above++;
    }
    if (total == 0) return null;
    return above / total * 100;
  }

  /// 20-session return of [series], or null when the history is short.
  static double? returnOver(List<Candle> series, int sessions) {
    final List<Candle> clean = _clean(series);
    if (clean.length <= sessions) return null;
    final double start = clean[clean.length - 1 - sessions].close;
    if (start <= 0) return null;
    return (clean.last.close - start) / start * 100;
  }

  /// Sector strength in percentage points versus Nifty over [sessions].
  ///
  /// The sector index is compared with the benchmark, exactly as the stock
  /// relative-strength block does.
  static double? sectorStrength({
    required List<Candle> sectorCandles,
    required List<Candle> benchmarkCandles,
    int sessions = 20,
  }) {
    final double? sector = returnOver(sectorCandles, sessions);
    final double? benchmark = returnOver(benchmarkCandles, sessions);
    if (sector == null || benchmark == null) return null;
    return sector - benchmark;
  }

  /// Sector index tickers available for context.
  static List<MarketIndex> get sectorIndices => MarketIndex.sectors;

  static List<Candle> _clean(List<Candle> raw) {
    final Map<DateTime, Candle> byDay = <DateTime, Candle>{};
    for (final Candle candle in raw) {
      if (!candle.isValid) continue;
      byDay[candle.sessionDate] = candle;
    }
    return byDay.values.toList()
      ..sort((Candle a, Candle b) => a.timestamp.compareTo(b.timestamp));
  }
}
