import 'package:flutter_test/flutter_test.dart';
import 'package:swing_scanner/backtest/backtest_report.dart';
import 'package:swing_scanner/backtest/walk_forward_backtest.dart';
import 'package:swing_scanner/models/candle.dart';
import 'package:swing_scanner/models/scan_result.dart';
import 'package:swing_scanner/models/scanner_settings.dart';
import 'package:swing_scanner/scanner/score_weights.dart';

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
}) =>
    BacktestTrade(
      symbol: 'NSE:TEST-EQ',
      direction: direction,
      score: 70,
      entryDate: entryDate,
      entry: entry,
      stop: stop,
      target: exit,
      exitDate: exitDate,
      exit: exit,
      reason: reason,
      barsHeld: barsHeld,
    );

void main() {
  group('BacktestReport', () {
    final DateTime day = DateTime(2026, 1, 1);
    final List<BacktestTrade> trades = <BacktestTrade>[
      // +2R then -1R then +1.5R then -1R => total +1.5R over four trades.
      _trade(
          entryDate: day,
          exitDate: day.add(const Duration(days: 3)),
          entry: 100,
          stop: 98,
          exit: 104),
      _trade(
          entryDate: day,
          exitDate: day.add(const Duration(days: 5)),
          entry: 100,
          stop: 98,
          exit: 98,
          reason: BacktestExit.stop),
      _trade(
          entryDate: day,
          exitDate: day.add(const Duration(days: 8)),
          entry: 100,
          stop: 98,
          exit: 103),
      _trade(
          entryDate: day,
          exitDate: day.add(const Duration(days: 9)),
          entry: 100,
          stop: 98,
          exit: 98,
          reason: BacktestExit.stop),
    ];
    final BacktestReport report = BacktestReport(
      label: 'test',
      trades: trades,
      decisions: 100,
      signals: 4,
      symbols: 1,
      horizonDays: 10,
    );

    test('summarises R multiples, win rate, profit factor and drawdown', () {
      expect(report.tradeCount, 4);
      expect(report.wins, 2);
      expect(report.winRate, closeTo(50, 1e-9));
      expect(report.totalR, closeTo(1.5, 1e-9));
      expect(report.averageR, closeTo(0.375, 1e-9));
      expect(report.profitFactor, closeTo(3.5 / 2, 1e-9));
      expect(report.averageRPerSignal, closeTo(1.5 / 4, 1e-9));
      // Equity: +2, +1, +2.5, +1.5 — the dip after the first trade is 1R.
      expect(report.maxDrawdownR, closeTo(1.0, 1e-9));
      expect(report.longestLosingStreak, 1);
    });

    test('a profile that merely fires more often is not reported as better',
        () {
      BacktestTrade at(double exit) => _trade(
            entryDate: day,
            exitDate: day.add(const Duration(days: 4)),
            entry: 100,
            stop: 98,
            exit: exit,
          );
      // Two +1.5R trades: total 3R, average 1.5R.
      final BacktestReport baseline = BacktestReport(
        label: 'baseline',
        trades: <BacktestTrade>[at(103), at(103)],
        decisions: 100,
        signals: 2,
        symbols: 1,
        horizonDays: 10,
      );
      // Five trades: total 4.5R but average 0.9R.
      final BacktestReport noisy = BacktestReport(
        label: 'noisy',
        trades: <BacktestTrade>[at(104), at(102), at(102), at(102), at(99)],
        decisions: 100,
        signals: 5,
        symbols: 1,
        horizonDays: 10,
      );
      expect(noisy.totalR, greaterThan(baseline.totalR));
      expect(noisy.averageR, lessThan(baseline.averageR));
      final String verdict = BacktestReport.compare(baseline, noisy);
      expect(verdict, contains('MARGINAL'));
    });
  });

  group('WalkForwardBacktest', () {
    test('weights of both profiles still total 100 points', () {
      expect(const ScoreWeights().totalMax, 100);
      expect(ScoreWeights.legacy.totalMax, 100);
      expect(ScoreWeights.legacy.hasSetupQuality, isFalse);
      expect(const ScoreWeights().hasSetupQuality, isTrue);
    });

    test('replays bars in order and resolves each trade on later candles', () {
      // A steady uptrend makes every bar a fresh 20-day high, and the loose
      // settings below let those bars pass the gates so the engine is exercised.
      final ScannerSettings settings = const ScannerSettings().copyWith(
        rsiMin: 0,
        rsiMax: 100,
        adxThreshold: 0,
        minScore: 0,
        minRewardRisk: 0.1,
        volumeMultiplier: 0.5,
        marketFilterEnabled: false,
      );
      // Drift must exceed the intrabar range or no bar ever clears the prior
      // high and the breakout gate can never confirm.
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
          label: 'new',
          settings: settings,
          horizonDays: 5,
        ),
      );

      expect(report.decisions, greaterThan(0));
      expect(report.tradeCount, greaterThan(0));

      final Map<DateTime, Candle> byDay = <DateTime, Candle>{
        for (final Candle candle in candles) candle.sessionDate: candle,
      };
      for (final BacktestTrade trade in report.trades) {
        final Candle entryBar = byDay[_sessionDate(trade.entryDate)]!;
        // The decision used the close of its own bar, never a later one.
        expect(trade.entry, closeTo(entryBar.close, 1e-6));
        expect(trade.exitDate.isAfter(trade.entryDate), isTrue);
        expect(trade.barsHeld, inInclusiveRange(1, 5));
      }
      // Every trade in a one-way uptrend resolves without hitting its stop.
      expect(report.stops, 0);
    });

    test('the legacy profile runs on the same candles', () {
      final ScannerSettings settings = const ScannerSettings().copyWith(
        rsiMin: 0,
        rsiMax: 100,
        adxThreshold: 0,
        minScore: 0,
        minRewardRisk: 0.1,
        volumeMultiplier: 0.5,
        marketFilterEnabled: false,
      );
      // Drift must exceed the intrabar range or no bar ever clears the prior
      // high and the breakout gate can never confirm.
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
          horizonDays: 5,
        ),
      );

      expect(legacy.decisions, greaterThan(0));
      expect(legacy.tradeCount, greaterThan(0));
      expect(legacy.format(), contains('legacy'));
    });
  });
}

/// Exchange day of [value] in IST, matching `Candle.sessionDate`.
DateTime _sessionDate(DateTime value) {
  final DateTime ist = value.toUtc().add(const Duration(hours: 5, minutes: 30));
  return DateTime(ist.year, ist.month, ist.day);
}
