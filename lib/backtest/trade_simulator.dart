import '../models/candle.dart';
import '../models/scan_result.dart';
import '../models/scanner_settings.dart';
import '../risk/trade_costs.dart';
import 'backtest_report.dart';

/// Resolves one planned trade on the bars after entry.
///
/// Exposed as its own class so the exit rules can be tested without the score
/// gates: gap fills, stop-before-target, trailing after Target 1 and the
/// holding-period close.
class TradeSimulator {
  const TradeSimulator._();

  /// Enters at the open of `candles[entryIndex]`, or at [entryPrice] when that
  /// price is given, and walks forward.
  ///
  /// V6 fills at the close of the confirmed 1H bar of the entry session, so
  /// [entryPrice] is passed then and the exit scan starts on the next daily
  /// bar: the earlier part of that day came before the entry.
  ///
  /// Returns null when the trade is not executable: a stop wider than the
  /// configured maximum, a reward-to-risk ratio below the minimum after the
  /// executable entry, or a position size below one share.
  static BacktestTrade? simulate({
    required String symbol,
    required ScanDirection direction,
    required int score,
    required List<Candle> candles,
    required int entryIndex,
    required TradeSetup setup,
    required ScannerSettings settings,
    required double riskBudget,
    required int horizonDays,
    double? entryPrice,
    String? regime,
    String? sector,
  }) {
    if (entryIndex < 0 || entryIndex >= candles.length) return null;
    final int last = candles.length - 1;
    final int firstExitIndex = entryPrice == null ? entryIndex : entryIndex + 1;
    final int horizonEnd = entryIndex + horizonDays;
    final int end = horizonEnd <= last ? horizonEnd : last;
    if (end < firstExitIndex) return null;

    final Candle entryBar = candles[entryIndex];
    final bool isBuy = direction == ScanDirection.buy;
    final double basePrice = entryPrice ?? entryBar.open;
    final double entry = isBuy
        ? basePrice * (1 + settings.slippageBps / 10000)
        : basePrice * (1 - settings.slippageBps / 10000);
    final double stop = setup.stop;
    final double target = setup.target;
    final double? target2 = setup.target2;
    final double risk = (entry - stop).abs();
    if (risk <= 0 || risk > entry * settings.maxStopDistancePct / 100) {
      return null;
    }
    final double plannedRr = (target - entry).abs() / risk;
    if (plannedRr < settings.minRewardRisk) return null;

    final double quantity = (riskBudget / risk).floorToDouble();
    if (quantity < 1) return null;

    double activeStop = stop;
    bool target1Hit = false;
    int? target1Index;

    int barIndex(Candle bar) {
      for (int i = candles.length - 1; i >= 0; i--) {
        if (candles[i].timestamp == bar.timestamp) return i;
      }
      return last;
    }

    BacktestTrade build(Candle bar, double exit, BacktestExit reason) {
      final CostBreakdown costs = TradeCosts.estimate(
        entry: entry,
        exit: exit,
        quantity: quantity,
        direction: direction,
        settings: settings,
      );
      final double move = isBuy ? exit - entry : entry - exit;
      final double netPnl = move * quantity - costs.total;
      return BacktestTrade(
        symbol: symbol,
        direction: direction,
        score: score,
        entryDate: entryBar.timestamp,
        entry: entry,
        stop: stop,
        target: target,
        target2: target2,
        exitDate: bar.timestamp,
        exit: exit,
        reason: reason,
        barsHeld: barIndex(bar) - entryIndex + 1,
        quantity: quantity,
        costR: costs.total / (risk * quantity),
        netPnl: netPnl,
        regime: regime,
        sector: sector,
        plannedRewardRisk: plannedRr,
      );
    }

    for (int j = firstExitIndex; j <= end; j++) {
      final Candle bar = candles[j];
      final bool afterTarget1 = target1Index != null && j > target1Index;

      // A gap through the stop fills at the open.
      if (isBuy && bar.open <= activeStop) {
        return build(bar, bar.open, BacktestExit.stop);
      }
      if (!isBuy && bar.open >= activeStop) {
        return build(bar, bar.open, BacktestExit.stop);
      }

      // Stop first when both levels are touched on the same bar.
      if (isBuy && bar.low <= activeStop) {
        return build(
          bar,
          activeStop,
          afterTarget1 ? BacktestExit.trailing : BacktestExit.stop,
        );
      }
      if (!isBuy && bar.high >= activeStop) {
        return build(
          bar,
          activeStop,
          afterTarget1 ? BacktestExit.trailing : BacktestExit.stop,
        );
      }

      if (isBuy) {
        if (target2 != null && bar.high >= target2) {
          return build(bar, target2, BacktestExit.target2);
        }
        if (!target1Hit && bar.high >= target) {
          target1Hit = true;
          target1Index = j;
          if (settings.trailingStopEnabled) {
            final double trail =
                bar.close - setup.atr * settings.trailingAtrMultiple;
            if (trail > activeStop) activeStop = trail;
          }
        }
      } else {
        if (target2 != null && bar.low <= target2) {
          return build(bar, target2, BacktestExit.target2);
        }
        if (!target1Hit && bar.low <= target) {
          target1Hit = true;
          target1Index = j;
          if (settings.trailingStopEnabled) {
            final double trail =
                bar.close + setup.atr * settings.trailingAtrMultiple;
            if (trail < activeStop) activeStop = trail;
          }
        }
      }

      if (j == end) return build(bar, bar.close, BacktestExit.horizon);
    }
    return null;
  }
}
