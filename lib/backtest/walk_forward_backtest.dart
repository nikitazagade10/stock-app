import '../models/candle.dart';
import '../models/scan_result.dart';
import '../models/scanner_settings.dart';
import '../scanner/indicator_calculator.dart';
import '../scanner/score_calculator.dart';
import '../scanner/score_weights.dart';
import '../scanner/stock_scanner.dart';
import 'backtest_report.dart';

/// One profile to evaluate: a settings object plus a weight set.
class BacktestConfig {
  const BacktestConfig({
    required this.label,
    this.weights = const ScoreWeights(),
    this.settings = const ScannerSettings(),
    this.horizonDays = 10,
  });

  final String label;
  final ScoreWeights weights;
  final ScannerSettings settings;

  /// Sessions after entry at which an unresolved trade is closed at the close.
  final int horizonDays;
}

/// Sequential, walk-forward evaluation of the scanner on daily candles.
///
/// For every bar from the warm-up point onward, the scanner sees only the
/// candles up to and including that bar — exactly what the app has on that
/// evening — and any signal it raises is simulated forward on the bars that
/// follow. Nothing from the future reaches the decision, so the weights,
/// thresholds and minimum score are measured the way they would have been live.
///
/// This is an evaluation, not an optimiser: the weights are fixed for the whole
/// run, so no window is fitted to its own outcome.
class WalkForwardBacktest {
  const WalkForwardBacktest._();

  static BacktestReport run({
    required Map<String, List<Candle>> candlesBySymbol,
    required List<Candle> benchmarkCandles,
    required BacktestConfig config,
  }) {
    final ScannerSettings settings = config.settings;
    final List<Candle> benchmark = StockScanner.cleanCandles(benchmarkCandles);
    final List<BacktestTrade> trades = <BacktestTrade>[];
    int decisions = 0;
    int signals = 0;
    int symbols = 0;

    for (final MapEntry<String, List<Candle>> entry
        in candlesBySymbol.entries) {
      final List<Candle> candles = StockScanner.cleanCandles(entry.value);
      if (candles.length < settings.requiredCandles + 2) continue;
      symbols++;

      // One position at a time per symbol: a second signal while the first
      // trade is still open would double-count the same move.
      int busyUntil = -1;
      for (int i = settings.requiredCandles - 1; i < candles.length - 1; i++) {
        if (i <= busyUntil) continue;
        final List<Candle> bench =
            _benchmarkUpTo(benchmark, candles[i].sessionDate);
        if (bench.length < settings.rsLongLookback + 5) continue;

        final IndicatorSnapshot snapshot = IndicatorCalculator.snapshot(
          candles: candles.sublist(0, i + 1),
          benchmarkCandles: bench,
          settings: settings,
        );
        if (!snapshot.hasIndicators) continue;
        decisions++;

        final ScoreEvaluation buy = ScoreCalculator.evaluate(
          snapshot: snapshot,
          settings: settings,
          direction: ScanDirection.buy,
          weights: config.weights,
        );
        final ScoreEvaluation sell = ScoreCalculator.evaluate(
          snapshot: snapshot,
          settings: settings,
          direction: ScanDirection.sell,
          weights: config.weights,
        );
        final ScoreEvaluation chosen = buy.score >= sell.score ? buy : sell;
        final TradeSetup? setup = chosen.setup;
        if (setup == null) continue;
        if (!chosen.passesGates) continue;
        if (chosen.score < settings.minScore) continue;
        signals++;

        final BacktestTrade? trade = _simulate(
          symbol: entry.key,
          candles: candles,
          decisionIndex: i,
          setup: setup,
          direction: chosen.direction,
          score: chosen.score,
          horizonDays: config.horizonDays,
        );
        if (trade == null) continue;
        trades.add(trade);
        busyUntil = i + trade.barsHeld;
      }
    }

    return BacktestReport(
      label: config.label,
      trades: trades,
      decisions: decisions,
      signals: signals,
      symbols: symbols,
      horizonDays: config.horizonDays,
    );
  }

  /// Walks the bars after the decision bar until the stop or target is touched,
  /// the horizon is reached, or the series ends.
  ///
  /// A bar that gaps through the stop fills at its open (worse than the stop),
  /// and when both levels are touched on the same bar the stop is assumed to
  /// have been hit first. Both choices deliberately understate the result.
  static BacktestTrade? _simulate({
    required String symbol,
    required List<Candle> candles,
    required int decisionIndex,
    required TradeSetup setup,
    required ScanDirection direction,
    required int score,
    required int horizonDays,
  }) {
    final int last = candles.length - 1;
    final int horizonIndex = decisionIndex + horizonDays;
    final int end = horizonIndex <= last ? horizonIndex : last;
    if (end <= decisionIndex) return null;

    final bool isBuy = direction == ScanDirection.buy;
    final double entry = setup.entry;
    final double stop = setup.stop;
    final double target = setup.target;
    if ((entry - stop).abs() <= 0) return null;

    BacktestTrade build(
            Candle bar, int index, double exit, BacktestExit reason) =>
        BacktestTrade(
          symbol: symbol,
          direction: direction,
          score: score,
          entryDate: candles[decisionIndex].timestamp,
          entry: entry,
          stop: stop,
          target: target,
          exitDate: bar.timestamp,
          exit: exit,
          reason: reason,
          barsHeld: index - decisionIndex,
        );

    for (int j = decisionIndex + 1; j <= end; j++) {
      final Candle bar = candles[j];
      if (isBuy) {
        if (bar.open <= stop) return build(bar, j, bar.open, BacktestExit.stop);
        if (bar.low <= stop) return build(bar, j, stop, BacktestExit.stop);
        if (bar.high >= target) {
          return build(bar, j, target, BacktestExit.target);
        }
      } else {
        if (bar.open >= stop) return build(bar, j, bar.open, BacktestExit.stop);
        if (bar.high >= stop) return build(bar, j, stop, BacktestExit.stop);
        if (bar.low <= target) {
          return build(bar, j, target, BacktestExit.target);
        }
      }
      if (j == end) return build(bar, j, bar.close, BacktestExit.horizon);
    }
    return null;
  }

  /// Benchmark candles up to and including [session] (no look-ahead).
  static List<Candle> _benchmarkUpTo(List<Candle> benchmark, DateTime session) {
    int low = 0;
    int high = benchmark.length - 1;
    int found = -1;
    while (low <= high) {
      final int mid = (low + high) >> 1;
      if (benchmark[mid].sessionDate.isAfter(session)) {
        high = mid - 1;
      } else {
        found = mid;
        low = mid + 1;
      }
    }
    return found < 0 ? const <Candle>[] : benchmark.sublist(0, found + 1);
  }
}
