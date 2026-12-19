import 'package:flutter_test/flutter_test.dart';
import 'package:swing_scanner/backtest/backtest_report.dart';
import 'package:swing_scanner/backtest/walk_forward_backtest.dart';
import 'package:swing_scanner/models/candle.dart';
import 'package:swing_scanner/models/scan_result.dart';
import 'package:swing_scanner/models/scanner_settings.dart';
import 'package:swing_scanner/scanner/score_weights.dart';
import 'package:swing_scanner/scanner/strategy_weights.dart';

import 'helpers/test_series.dart';

BacktestTrade _trade({
  required DateTime entryDate,
  required DateTime exitDate,
  required double entry,
  required double stop,
  required double exit,
  ScanDirection direction = ScanDirection.buy,
  BacktestExit reason = BacktestExit.target,
  int barsHeld = 3,
  double netPnl = 0,
  double costR = 0,
}) =>
    BacktestTrade(
      symbol: 'NSE:TEST-EQ',
      direction: direction,
      score: 85,
      entryDate: entryDate,
      entry: entry,
      stop: stop,
      target: exit,
      exitDate: exitDate,
      exit: exit,
      reason: reason,
      barsHeld: barsHeld,
      netPnl: netPnl,
      costR: costR,
      plannedRewardRisk: 2.5,
    );

void main() {
  group('BacktestReport', () {
    final DateTime day = DateTime(2026, 1, 1);
    final List<BacktestTrade> trades = <BacktestTrade>[
      // +2R, -1R, +1.5R, -1R gross; 0.1R costs each => +1.1R net.
      _trade(
          entryDate: day,
          exitDate: day.add(const Duration(days: 3)),
          entry: 100,
          stop: 98,
          exit: 104,
          netPnl: 380,
          costR: 0.1),
      _trade(
          entryDate: day,
          exitDate: day.add(const Duration(days: 5)),
          entry: 100,
          stop: 98,
          exit: 98,
          reason: BacktestExit.stop,
          netPnl: -220,
          costR: 0.1),
      _trade(
          entryDate: day,
          exitDate: day.add(const Duration(days: 8)),
          entry: 100,
          stop: 98,
          exit: 103,
          netPnl: 270,
          costR: 0.1),
      _trade(
          entryDate: day,
          exitDate: day.add(const Duration(days: 9)),
          entry: 100,
          stop: 98,
          exit: 98,
          reason: BacktestExit.stop,
          netPnl: -220,
          costR: 0.1),
    ];
    final BacktestReport report = BacktestReport(
      label: 'test',
      trades: trades,
      decisions: 100,
      signals: 4,
      symbols: 1,
      horizonDays: 10,
      initialEquity: 100000,
    );

    test('summarises net R, rupees, costs and drawdown', () {
      expect(report.tradeCount, 4);
      expect(report.wins, 2);
      expect(report.losses, 2);
      expect(report.winRate, closeTo(50, 1e-9));
      expect(report.totalR, closeTo(1.1, 1e-9));
      expect(report.expectancyR, closeTo(0.275, 1e-9));
      expect(report.netProfit, closeTo(210, 1e-9));
      expect(report.netReturnPct, closeTo(0.21, 1e-9));
      expect(report.profitFactor, closeTo(650 / 440, 1e-9));
      expect(report.averagePlannedRewardRisk, closeTo(2.5, 1e-9));
      // Equity: 1.9, 0.8, 2.2, 1.1 => the dip after the peak is 1.1R.
      expect(report.maxDrawdownR, closeTo(1.1, 1e-9));
      expect(report.longestLosingStreak, 1);
      expect(report.format(), contains('Sample size: 4 trades'));
    });

    test('reports in-sample and out-of-sample groups separately', () {
      // All four trades share one entry date, so the split puts them all in
      // the in-sample group.
      expect(report.inSampleGroup.count, 4);
      expect(report.outOfSampleGroup.count, 0);
    });

    test('groups by regime and sector when available', () {
      final BacktestReport grouped = BacktestReport(
        label: 'grouped',
        trades: <BacktestTrade>[
          _trade(
              entryDate: day,
              exitDate: day.add(const Duration(days: 2)),
              entry: 100,
              stop: 98,
              exit: 104,
              netPnl: 380),
          _trade(
              entryDate: day.add(const Duration(days: 1)),
              exitDate: day.add(const Duration(days: 4)),
              entry: 100,
              stop: 98,
              exit: 98,
              reason: BacktestExit.stop,
              netPnl: -220),
        ],
        decisions: 10,
        signals: 2,
        symbols: 1,
        horizonDays: 10,
      );
      expect(grouped.byRegime.prop((BacktestGroup g) => g.label), contains('unknown'));
      expect(grouped.bySector.prop((BacktestGroup g) => g.label), contains('unknown'));
    });

    test('a profile that only fires more often is not called better', () {
      BacktestTrade at(double exit, double netPnl) => _trade(
            entryDate: day,
            exitDate: day.add(const Duration(days: 4)),
            entry: 100,
            stop: 98,
            exit: exit,
            netPnl: netPnl,
          );
      final BacktestReport baseline = BacktestReport(
        label: 'baseline',
        trades: <BacktestTrade>[at(103, 300), at(103, 300)],
        decisions: 100,
        signals: 2,
        symbols: 1,
        horizonDays: 10,
      );
      final BacktestReport noisy = BacktestReport(
        label: 'noisy',
        trades: <BacktestTrade>[
          at(104, 400),
          at(102, 200),
          at(102, 200),
          at(102, 200),
          at(99, -100),
        ],
        decisions: 100,
        signals: 5,
        symbols: 1,
        horizonDays: 10,
      );
      expect(noisy.netProfit, greaterThan(baseline.netProfit));
      expect(noisy.expectancyR, lessThan(baseline.expectancyR));
      final String verdict = BacktestReport.compare(baseline, noisy);
      expect(verdict, contains('sample is too small'));
    });
  });

  group('WalkForwardBacktest', () {
    test('both weight profiles still total 100 points', () {
      expect(const ScoreWeights().totalMax, 100);
      expect(ScoreWeights.legacy.totalMax, 100);
      expect(StrategyWeights.totalMax, 100);
    });

    test('replays bars in order and enters at the next open', () {
      final ScannerSettings settings = const ScannerSettings().copyWith(
        rsiMin: 0,
        rsiMax: 100,
        rsiGateMin: 0,
        rsiGateMax: 100,
        adxThreshold: 0,
        adxScoreThreshold: 0,
        minScore: 0,
        minScoreWatchlist: 0,
        minScoreWeak: 0,
        minRewardRisk: 0.1,
        minAtrPct: 0,
        volumeMultiplier: 0.5,
        volumeStrongMultiplier: 0.5,
        marketFilterEnabled: false,
        marketRegimeFilterEnabled: false,
        sectorContextEnabled: false,
        liquidityEnabled: false,
        hourlyConfirmationEnabled: false,
      );
      final List<Candle> candles = candlesFromCloses(
        trendingCloses(320, driftPct: 0.8),
        rangePct: 0.5,
      );
      final List<Candle> benchmark =
          candlesFromCloses(trendingCloses(320, start: 20000, driftPct: 0.05));

      final BacktestReport report = WalkForwardBacktest.run(
        candlesBySymbol: <String, List<Candle>>{'NSE:TEST-EQ': candles},
        benchmarkCandles: benchmark,
        config: BacktestConfig(
          label: 'v4',
          settings: settings,
          strategy: BacktestStrategy.v4Daily,
          horizonDays: 5,
        ),
      );

      expect(report.decisions, greaterThan(0));
      expect(report.tradeCount, greaterThan(0));

      final Map<DateTime, Candle> byDay = <DateTime, Candle>{
        for (final Candle candle in candles) candle.sessionDate: candle,
      };
      for (final BacktestTrade trade in report.trades) {
        final DateTime entryDay = _sessionDate(trade.entryDate);
        final Candle entryBar = byDay[entryDay]!;
        // Entry is the next bar's open, never a close that was already gone.
        expect(trade.entry,
            closeTo(entryBar.open * (1 + settings.slippageBps / 10000), 1e-6));
        expect(trade.quantity, greaterThanOrEqualTo(1));
        expect(trade.costR, greaterThan(0));
        expect(trade.netPnl, isNot(0));
        // Entry bar plus up to five holding sessions.
        expect(trade.barsHeld, inInclusiveRange(1, 6));
      }
    });

    test('the legacy strategy runs on the same candles', () {
      final ScannerSettings settings = const ScannerSettings().copyWith(
        rsiMin: 0,
        rsiMax: 100,
        adxThreshold: 0,
        minScoreWatchlist: 0,
        minRewardRisk: 0.1,
        minAtrPct: 0,
        volumeMultiplier: 0.5,
        marketFilterEnabled: false,
        marketRegimeFilterEnabled: false,
        liquidityEnabled: false,
        hourlyConfirmationEnabled: false,
      );
      final List<Candle> candles = candlesFromCloses(
        trendingCloses(320, driftPct: 0.8),
        rangePct: 0.5,
      );
      final List<Candle> benchmark =
          candlesFromCloses(trendingCloses(320, start: 20000, driftPct: 0.05));

      final BacktestReport legacy = WalkForwardBacktest.run(
        candlesBySymbol: <String, List<Candle>>{'NSE:TEST-EQ': candles},
        benchmarkCandles: benchmark,
        config: BacktestConfig(
          label: 'legacy',
          settings: settings,
          weights: ScoreWeights.legacy,
          strategy: BacktestStrategy.legacyV3,
          horizonDays: 5,
        ),
      );

      expect(legacy.decisions, greaterThan(0));
      expect(legacy.tradeCount, greaterThan(0));
      expect(legacy.format(), contains('legacy'));
    });

    test('Strategy C says so when hourly data is missing', () {
      final List<Candle> candles =
          candlesFromCloses(trendingCloses(320, driftPct: 0.8));
      final BacktestReport report = WalkForwardBacktest.run(
        candlesBySymbol: <String, List<Candle>>{'NSE:TEST-EQ': candles},
        benchmarkCandles:
            candlesFromCloses(trendingCloses(320, start: 20000)),
        config: const BacktestConfig(
          label: 'v4 + 1h',
          strategy: BacktestStrategy.v4With1h,
        ),
      );
      expect(report.hourlyAvailable, isFalse);
      expect(report.tradeCount, 0);
      expect(report.note, contains('not evaluated'));
    });
  });
}

/// Exchange day of [value] in IST, matching `Candle.sessionDate`.
DateTime _sessionDate(DateTime value) {
  final DateTime ist = value.toUtc().add(const Duration(hours: 5, minutes: 30));
  return DateTime(ist.year, ist.month, ist.day);
}

extension on List<BacktestGroup> {
  Iterable<String> prop(String Function(BacktestGroup g) select) =>
      map((BacktestGroup g) => select(g));
}
