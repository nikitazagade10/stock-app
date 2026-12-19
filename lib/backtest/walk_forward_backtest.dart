import '../models/candle.dart';
import '../models/scan_result.dart';
import '../models/scanner_settings.dart';
import '../scanner/hourly_confirmation.dart';
import '../scanner/indicator_calculator.dart';
import '../scanner/legacy_score_calculator.dart';
import '../scanner/score_calculator.dart';
import '../scanner/score_weights.dart';
import '../scanner/stock_scanner.dart';
import 'backtest_report.dart';
import 'trade_simulator.dart';

/// Which daily engine a backtest run uses.
enum BacktestStrategy {
  /// Strategy A: the previous 100-point rules (legacy weights, gates).
  legacyV3,

  /// Strategy B: V4 daily rules, no 1H confirmation.
  v4Daily,

  /// Strategy C: V6 daily rules plus the 1H entry confirmation.
  v4With1h,
}

/// One profile to evaluate: settings, weights and strategy version.
class BacktestConfig {
  const BacktestConfig({
    required this.label,
    this.settings = const ScannerSettings(),
    this.weights = const ScoreWeights(),
    this.strategy = BacktestStrategy.v4Daily,
    this.horizonDays = 10,
    this.inSampleFraction = 0.8,
  });

  final String label;
  final ScannerSettings settings;
  final ScoreWeights weights;
  final BacktestStrategy strategy;

  /// Sessions after entry at which an unresolved trade is closed at the close.
  final int horizonDays;

  /// Fraction of the trade sample reported as in-sample.
  final double inSampleFraction;
}

/// A trade the strategy would take, before portfolio and cost checks.
class _Signal {
  const _Signal({
    required this.symbol,
    required this.index,
    required this.direction,
    required this.score,
    required this.setup,
    required this.regime,
    this.sector,
    this.entryPrice,
  });

  final String symbol;
  final int index;
  final ScanDirection direction;
  final int score;
  final TradeSetup setup;
  final String regime;
  final String? sector;

  /// Confirmed 1H close that becomes the fill price. Null fills at the next
  /// daily open.
  final double? entryPrice;
}

class _OpenTrade {
  const _OpenTrade({required this.exitDate, required this.riskAmount});

  final DateTime exitDate;
  final double riskAmount;
}

/// Sequential, walk-forward evaluation of the scanner on daily candles.
///
/// For every bar from the warm-up point onward, the scanner sees only the
/// candles up to and including that bar. Signals are entered at the next bar's
/// open, which is the first executable price after the close that produced the
/// signal. The portfolio pass then enforces the position and combined-risk
/// limits, charges estimated costs and reports in-sample and out-of-sample
/// results separately.
///
/// This is an evaluation, not an optimiser: no threshold is fitted to the data.
class WalkForwardBacktest {
  const WalkForwardBacktest._();

  static BacktestReport run({
    required Map<String, List<Candle>> candlesBySymbol,
    required List<Candle> benchmarkCandles,
    required BacktestConfig config,
    Map<String, List<Candle>> hourlyBySymbol = const <String, List<Candle>>{},
    Map<String, String> sectorBySymbol = const <String, String>{},
  }) {
    final ScannerSettings settings = config.settings;
    final List<Candle> benchmark = StockScanner.cleanCandles(benchmarkCandles);

    if (config.strategy == BacktestStrategy.v4With1h &&
        hourlyBySymbol.isEmpty) {
      return BacktestReport(
        label: config.label,
        trades: const <BacktestTrade>[],
        decisions: 0,
        signals: 0,
        symbols: 0,
        horizonDays: config.horizonDays,
        inSampleFraction: config.inSampleFraction,
        hourlyAvailable: false,
        note: 'Hourly candles were not supplied, so Strategy C was skipped. '
            'This is not a zero-trade result: the strategy was not evaluated.',
        initialEquity: settings.accountEquity,
      );
    }

    final List<_Signal> signals = <_Signal>[];
    int decisions = 0;
    int rawSignals = 0;
    int symbols = 0;

    for (final MapEntry<String, List<Candle>> entry
        in candlesBySymbol.entries) {
      final List<Candle> candles = StockScanner.cleanCandles(entry.value);
      if (candles.length < settings.requiredCandles + 2) continue;
      symbols++;
      final List<Candle>? hourly = hourlyBySymbol[entry.key];
      final String? sector = sectorBySymbol[entry.key];

      int busyUntil = -1;
      for (int i = settings.requiredCandles - 1; i < candles.length - 1; i++) {
        if (i <= busyUntil) continue;
        final List<Candle> bench = _benchmarkUpTo(benchmark, candles[i].sessionDate);
        if (bench.length < settings.rsLongLookback + 5) continue;
        final IndicatorSnapshot snapshot = IndicatorCalculator.snapshot(
          candles: candles.sublist(0, i + 1),
          benchmarkCandles: bench,
          settings: settings,
        );
        if (!snapshot.hasIndicators) continue;
        decisions++;

        final _Signal? signal = _evaluate(
          symbol: entry.key,
          candles: candles,
          index: i,
          snapshot: snapshot,
          config: config,
          hourly: hourly,
          sector: sector,
        );
        if (signal == null) continue;
        rawSignals++;
        signals.add(signal);
        // One position at a time per symbol: a second signal while the first
        // trade is open would double-count the same move.
        busyUntil = i + config.horizonDays;
      }
    }

    signals.sort((_Signal a, _Signal b) =>
        candlesBySymbol[a.symbol]![a.index + 1]
            .timestamp
            .compareTo(candlesBySymbol[b.symbol]![b.index + 1].timestamp));

    final (List<BacktestTrade> trades, int skipped) = _portfolio(
      signals: signals,
      candlesBySymbol: candlesBySymbol,
      config: config,
    );

    return BacktestReport(
      label: config.label,
      trades: trades,
      decisions: decisions,
      signals: rawSignals,
      symbols: symbols,
      horizonDays: config.horizonDays,
      skippedByRisk: skipped,
      inSampleFraction: config.inSampleFraction,
      initialEquity: settings.accountEquity,
    );
  }

  static _Signal? _evaluate({
    required String symbol,
    required List<Candle> candles,
    required int index,
    required IndicatorSnapshot snapshot,
    required BacktestConfig config,
    required List<Candle>? hourly,
    required String? sector,
  }) {
    final ScannerSettings settings = config.settings;
    final String regime = snapshot.benchmarkRegime;

    if (config.strategy == BacktestStrategy.legacyV3) {
      final LegacyScoreEvaluation buy = LegacyScoreCalculator.evaluate(
        snapshot: snapshot,
        settings: settings,
        direction: ScanDirection.buy,
        weights: config.weights,
      );
      final LegacyScoreEvaluation sell = LegacyScoreCalculator.evaluate(
        snapshot: snapshot,
        settings: settings,
        direction: ScanDirection.sell,
        weights: config.weights,
      );
      final LegacyScoreEvaluation chosen = buy.score >= sell.score ? buy : sell;
      if (!chosen.passesGates) return null;
      if (chosen.score < settings.minScoreWatchlist) return null;
      if (chosen.setup == null) return null;
      return _Signal(
        symbol: symbol,
        index: index,
        direction: chosen.direction,
        score: chosen.score,
        setup: chosen.setup!,
        regime: regime,
        sector: sector,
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
    ScoreEvaluation chosen;
    if (buy.passesFilters != sell.passesFilters) {
      chosen = buy.passesFilters ? buy : sell;
    } else {
      chosen = buy.score >= sell.score ? buy : sell;
    }
    if (!chosen.passesFilters) return null;
    if (chosen.score < settings.minScoreCandidate) return null;

    double? entryPrice;
    if (config.strategy == BacktestStrategy.v4With1h) {
      if (hourly == null || hourly.isEmpty) return null;
      // V6: the 1H check runs on the first completed bar of the NEXT session.
      final List<Candle> entrySeries = HourlyConfirmation.entrySeries(
        hourly,
        candles[index].sessionDate,
      );
      if (entrySeries.isEmpty) return null;
      final HourlyEvaluation confirmation = HourlyConfirmation.evaluate(
        candles: entrySeries,
        direction: chosen.direction,
        settings: settings,
        dailyLevel: chosen.setup?.structureLevel,
      );
      if (!confirmation.meets(
        settings: settings,
        direction: chosen.direction,
      )) {
        return null;
      }
      // The fill is that 1H close, so risk, Target 1 and the reward-to-risk
      // check are recomputed from it.
      final ScoreEvaluation repriced = ScoreCalculator.evaluate(
        snapshot: snapshot,
        settings: settings,
        direction: chosen.direction,
        entryOverride: confirmation.lastClose,
      );
      if (!repriced.passesFilters || repriced.setup == null) return null;
      chosen = repriced;
      entryPrice = repriced.setup!.entry;
    }

    if (chosen.setup == null) return null;
    return _Signal(
      symbol: symbol,
      index: index,
      direction: chosen.direction,
      score: chosen.score,
      setup: chosen.setup!,
      regime: regime,
      sector: sector,
      entryPrice: entryPrice,
    );
  }

  /// Portfolio pass: enforces position/risk limits, sizes each trade from the
  /// live equity and charges costs. Returns the trades and the skip count.
  static (List<BacktestTrade>, int) _portfolio({
    required List<_Signal> signals,
    required Map<String, List<Candle>> candlesBySymbol,
    required BacktestConfig config,
  }) {
    final ScannerSettings settings = config.settings;
    final List<BacktestTrade> trades = <BacktestTrade>[];
    final List<_OpenTrade> open = <_OpenTrade>[];
    double equity = settings.accountEquity;
    int skipped = 0;

    for (final _Signal signal in signals) {
      final List<Candle> candles = candlesBySymbol[signal.symbol]!;
      final Candle entryBar = candles[signal.index + 1];
      final DateTime entryDate = entryBar.timestamp;

      // Realise every position that has already closed by this entry date.
      open.removeWhere((_OpenTrade position) {
        if (!position.exitDate.isAfter(entryDate)) {
          // Net P&L is applied when the trade is created below, so only the
          // slot and risk are released here.
          return true;
        }
        return false;
      });

      if (open.length >= settings.maxOpenPositions) {
        skipped++;
        continue;
      }
      final double riskBudget = equity * settings.riskPerTradePct / 100;
      final double openRisk = open.fold<double>(
          0, (double sum, _OpenTrade p) => sum + p.riskAmount);
      if (openRisk + riskBudget >
          equity * settings.maxPortfolioRiskPct / 100 + 1e-9) {
        skipped++;
        continue;
      }

      final BacktestTrade? trade = TradeSimulator.simulate(
        symbol: signal.symbol,
        direction: signal.direction,
        score: signal.score,
        candles: candles,
        entryIndex: signal.index + 1,
        entryPrice: signal.entryPrice,
        setup: signal.setup,
        settings: settings,
        riskBudget: riskBudget,
        horizonDays: config.horizonDays,
        regime: signal.regime,
        sector: signal.sector,
      );
      if (trade == null) {
        skipped++;
        continue;
      }
      trades.add(trade);
      equity += trade.netPnl;
      open.add(_OpenTrade(
        exitDate: trade.exitDate,
        riskAmount: trade.risk,
      ));
    }

    return (trades, skipped);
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
