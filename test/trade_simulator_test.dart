import 'package:flutter_test/flutter_test.dart';
import 'package:swing_scanner/backtest/backtest_report.dart';
import 'package:swing_scanner/backtest/trade_simulator.dart';
import 'package:swing_scanner/models/candle.dart';
import 'package:swing_scanner/models/scan_result.dart';
import 'package:swing_scanner/models/scanner_settings.dart';

Candle bar(
  int day, {
  required double open,
  required double high,
  required double low,
  required double close,
  double volume = 100000,
}) =>
    Candle(
      timestamp: DateTime(2026, 12, day),
      open: open,
      high: high,
      low: low,
      close: close,
      volume: volume,
    );

const TradeSetup _buySetup = TradeSetup(
  entry: 100,
  stop: 97.5,
  target: 110,
  target2: 112.5,
  atr: 1,
  range: 10,
);

const ScannerSettings _settings = ScannerSettings();

BacktestTrade? run({
  required List<Candle> candles,
  required ScanDirection direction,
  TradeSetup setup = _buySetup,
  int entryIndex = 1,
  int horizon = 2,
  double riskBudget = 500,
}) =>
    TradeSimulator.simulate(
      symbol: 'NSE:TEST-EQ',
      direction: direction,
      score: 85,
      candles: candles,
      entryIndex: entryIndex,
      setup: setup,
      settings: _settings,
      riskBudget: riskBudget,
      horizonDays: horizon,
      regime: 'bullish',
      sector: 'NIFTY IT',
    );

void main() {
  group('TradeSimulator exits', () {
    test('enters at the next open and sizes from the risk budget', () {
      final BacktestTrade? trade = run(
        candles: <Candle>[
          bar(1, open: 99, high: 100, low: 98, close: 99.5),
          bar(2, open: 100, high: 101, low: 99, close: 100.5),
          bar(3, open: 100.5, high: 101, low: 100, close: 100.8),
        ],
        direction: ScanDirection.buy,
        horizon: 1,
      );
      expect(trade, isNotNull);
      expect(trade!.entry, closeTo(100 * (1 + _settings.slippageBps / 10000), 1e-9));
      expect(trade.stop, 97.5);
      // Entry after slippage is 100.05, so the risk is 2.55 and 500 / 2.55
      // rounds down to 196 shares.
      expect(trade.quantity, 196);
      expect(trade.reason, BacktestExit.horizon);
      expect(trade.costR, greaterThan(0));
      expect(trade.netPnl, isNot(0));
      expect(trade.barsHeld, 2);
    });

    test('a gap through the stop fills at the open', () {
      final BacktestTrade? trade = run(
        candles: <Candle>[
          bar(1, open: 100, high: 101, low: 99, close: 100),
          bar(2, open: 95, high: 96, low: 94, close: 95),
        ],
        direction: ScanDirection.buy,
      );
      expect(trade, isNotNull);
      expect(trade!.exit, 95);
      expect(trade.reason, BacktestExit.stop);
    });

    test('the stop is assumed first when stop and target share a bar', () {
      final BacktestTrade? trade = run(
        candles: <Candle>[
          bar(1, open: 100, high: 101, low: 99, close: 100),
          bar(2, open: 100, high: 111, low: 96, close: 105),
        ],
        direction: ScanDirection.buy,
      );
      expect(trade, isNotNull);
      expect(trade!.exit, 97.5);
      expect(trade.reason, BacktestExit.stop);
    });

    test('trailing stops only after Target 1 is reached', () {
      final BacktestTrade? trade = run(
        candles: <Candle>[
          bar(1, open: 100, high: 100.5, low: 99, close: 100),
          // Target 1 (110) is touched, so the stop trails to close - 2 ATR.
          bar(2, open: 100, high: 111, low: 99, close: 110),
          // The next bar trades down through the 108 trailing stop.
          bar(3, open: 109, high: 110, low: 107, close: 108),
          bar(4, open: 108, high: 109, low: 107, close: 108.5),
        ],
        direction: ScanDirection.buy,
        horizon: 5,
      );
      expect(trade, isNotNull);
      expect(trade!.reason, BacktestExit.trailing);
      expect(trade.exit, 108);
      expect(trade.rMultiple, greaterThan(2));
    });

    test('Target 2 closes the trade when it is realistic', () {
      final BacktestTrade? trade = run(
        candles: <Candle>[
          bar(1, open: 100, high: 101, low: 99, close: 100),
          bar(2, open: 100, high: 113, low: 99, close: 112),
        ],
        direction: ScanDirection.buy,
        horizon: 5,
      );
      expect(trade, isNotNull);
      expect(trade!.reason, BacktestExit.target2);
      expect(trade.exit, 112.5);
    });

    test('the horizon closes an unresolved trade at the close', () {
      final BacktestTrade? trade = run(
        candles: <Candle>[
          bar(1, open: 100, high: 101, low: 99, close: 100),
          bar(2, open: 100, high: 101, low: 99, close: 100.5),
          bar(3, open: 100.5, high: 101, low: 99.5, close: 100.7),
          bar(4, open: 100.7, high: 101, low: 100, close: 100.9),
        ],
        direction: ScanDirection.buy,
        horizon: 1,
      );
      expect(trade, isNotNull);
      expect(trade!.reason, BacktestExit.horizon);
      // Entry is the day-2 open; one session later the trade closes at the
      // day-3 close.
      expect(trade.exit, 100.7);
    });

    test('rejects a reward-to-risk ratio below the minimum after entry', () {
      final BacktestTrade? trade = run(
        candles: <Candle>[
          bar(1, open: 100, high: 101, low: 99, close: 100),
          bar(2, open: 100, high: 101, low: 99, close: 100.5),
        ],
        direction: ScanDirection.buy,
        setup: const TradeSetup(
          entry: 100,
          stop: 97.5,
          target: 101,
          atr: 1,
          range: 2,
        ),
      );
      expect(trade, isNull);
    });

    test('rejects a stop wider than the maximum distance', () {
      final BacktestTrade? trade = run(
        candles: <Candle>[
          bar(1, open: 100, high: 101, low: 99, close: 100),
          bar(2, open: 100, high: 101, low: 99, close: 100.5),
        ],
        direction: ScanDirection.buy,
        setup: const TradeSetup(
          entry: 100,
          stop: 80,
          target: 130,
          atr: 1,
          range: 10,
        ),
      );
      expect(trade, isNull);
    });

    test('rejects a size below one share', () {
      final BacktestTrade? trade = run(
        candles: <Candle>[
          bar(1, open: 100, high: 101, low: 99, close: 100),
          bar(2, open: 100, high: 101, low: 99, close: 100.5),
        ],
        direction: ScanDirection.buy,
        riskBudget: 1,
      );
      expect(trade, isNull);
    });

    test('resolves a SELL trade on the mirrored levels', () {
      final BacktestTrade? trade = run(
        candles: <Candle>[
          bar(1, open: 100, high: 101, low: 99, close: 100),
          bar(2, open: 100, high: 102, low: 99, close: 101),
        ],
        direction: ScanDirection.sell,
        setup: const TradeSetup(
          entry: 100,
          stop: 101.5,
          target: 90,
          target2: 87.5,
          atr: 1,
          range: 10,
        ),
      );
      expect(trade, isNotNull);
      expect(trade!.exit, 101.5);
      expect(trade.reason, BacktestExit.stop);
      expect(trade.netR, lessThan(0));
    });
  });
}
