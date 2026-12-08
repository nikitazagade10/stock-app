import '../models/scan_result.dart';

/// How a simulated trade ended.
enum BacktestExit { stop, target, horizon }

/// One trade the scanner would have taken, resolved on the bars after entry.
class BacktestTrade {
  const BacktestTrade({
    required this.symbol,
    required this.direction,
    required this.score,
    required this.entryDate,
    required this.entry,
    required this.stop,
    required this.target,
    required this.exitDate,
    required this.exit,
    required this.reason,
    required this.barsHeld,
  });

  final String symbol;
  final ScanDirection direction;
  final int score;
  final DateTime entryDate;
  final double entry;
  final double stop;
  final double target;
  final DateTime exitDate;
  final double exit;
  final BacktestExit reason;
  final int barsHeld;

  double get risk => (entry - stop).abs();

  /// Realised result in R multiples (one unit of risk = 1R).
  double get rMultiple {
    if (risk <= 0) return 0;
    final double move =
        direction == ScanDirection.buy ? exit - entry : entry - exit;
    return move / risk;
  }

  bool get isWin => rMultiple > 0;

  @override
  String toString() =>
      '$symbol ${direction.shortLabel} ${_day(entryDate)} -> ${_day(exitDate)} '
      '${rMultiple.toStringAsFixed(2)}R (${reason.name})';

  static String _day(DateTime value) =>
      value.toIso8601String().split('T').first;
}

/// Aggregate result of one weight profile over the same candles.
class BacktestReport {
  const BacktestReport({
    required this.label,
    required this.trades,
    required this.decisions,
    required this.signals,
    required this.symbols,
    required this.horizonDays,
  });

  final String label;
  final List<BacktestTrade> trades;

  /// Bars where a full score could be computed.
  final int decisions;

  /// Decisions that passed every gate and the minimum score.
  final int signals;

  final int symbols;
  final int horizonDays;

  int get tradeCount => trades.length;

  int get wins => trades.where((BacktestTrade t) => t.isWin).length;

  int get stops =>
      trades.where((BacktestTrade t) => t.reason == BacktestExit.stop).length;

  int get targets =>
      trades.where((BacktestTrade t) => t.reason == BacktestExit.target).length;

  double get winRate => tradeCount == 0 ? 0 : wins / tradeCount * 100;

  double get totalR => trades.fold<double>(
      0, (double sum, BacktestTrade t) => sum + t.rMultiple);

  double get averageR => tradeCount == 0 ? 0 : totalR / tradeCount;

  /// Average R contributed by each signal, so a profile that simply fires more
  /// often is not rewarded for volume alone.
  double get averageRPerSignal => signals == 0 ? 0 : totalR / signals;

  double get grossWin => trades
      .where((BacktestTrade t) => t.rMultiple > 0)
      .fold<double>(0, (double sum, BacktestTrade t) => sum + t.rMultiple);

  double get grossLoss => trades
      .where((BacktestTrade t) => t.rMultiple < 0)
      .fold<double>(0, (double sum, BacktestTrade t) => sum - t.rMultiple);

  double get profitFactor {
    if (grossLoss > 0) return grossWin / grossLoss;
    return grossWin > 0 ? double.infinity : 0;
  }

  double get averageBarsHeld => tradeCount == 0
      ? 0
      : trades.fold<int>(0, (int sum, BacktestTrade t) => sum + t.barsHeld) /
          tradeCount;

  /// Trades in the order they were closed, which is the order equity moved.
  List<BacktestTrade> get ordered {
    final List<BacktestTrade> sorted = List<BacktestTrade>.of(trades)
      ..sort((BacktestTrade a, BacktestTrade b) =>
          a.exitDate.compareTo(b.exitDate));
    return sorted;
  }

  int get longestLosingStreak {
    int streak = 0;
    int worst = 0;
    for (final BacktestTrade trade in ordered) {
      if (trade.isWin) {
        streak = 0;
      } else {
        streak++;
        if (streak > worst) worst = streak;
      }
    }
    return worst;
  }

  /// Deepest peak-to-trough drawdown of the cumulative R curve.
  double get maxDrawdownR {
    double equity = 0;
    double peak = 0;
    double worst = 0;
    for (final BacktestTrade trade in ordered) {
      equity += trade.rMultiple;
      if (equity > peak) peak = equity;
      final double drawdown = peak - equity;
      if (drawdown > worst) worst = drawdown;
    }
    return worst;
  }

  String get profitFactorLabel =>
      profitFactor.isFinite ? profitFactor.toStringAsFixed(2) : '∞';

  /// Human-readable metrics, one per line.
  List<String> get lines => <String>[
        'Profile: $label',
        '  symbols ${symbols.toString()}, decisions ${decisions.toString()}, '
            'signals ${signals.toString()}, trades $tradeCount',
        '  win rate ${winRate.toStringAsFixed(1)}% '
            '($wins/$tradeCount), stops $stops, targets $targets, '
            'horizon ${tradeCount - stops - targets}',
        '  total ${_r(totalR)}, avg ${_r(averageR)}, '
            'avg per signal ${_r(averageRPerSignal)}',
        '  profit factor $profitFactorLabel, '
            'max drawdown ${maxDrawdownR.toStringAsFixed(2)}R, '
            'longest losing streak $longestLosingStreak',
        '  avg hold ${averageBarsHeld.toStringAsFixed(1)} of $horizonDays sessions',
      ];

  String format() => lines.join('\n');

  /// Verdict on whether [candidate] is worth keeping over [baseline].
  static String compare(BacktestReport baseline, BacktestReport candidate) {
    final double totalDelta = candidate.totalR - baseline.totalR;
    final double avgDelta = candidate.averageR - baseline.averageR;
    final double winDelta = candidate.winRate - baseline.winRate;
    final String sign = totalDelta >= 0 ? '+' : '';
    final String verdict = totalDelta > 0 && avgDelta > 0
        ? 'KEEP ${candidate.label}: it beat ${baseline.label} on both total R '
            'and average R over the same candles.'
        : totalDelta > 0
            ? 'MARGINAL: ${candidate.label} made more total R but a worse '
                'average R, so the gain came from firing more often, not from '
                'better picks.'
            : 'REVERT: ${baseline.label} made more R on the same candles; the '
                'new thresholds did not add edge here.';
    return '${candidate.label} vs ${baseline.label}: '
        'total R $sign${totalDelta.toStringAsFixed(2)}, '
        'avg R ${avgDelta >= 0 ? '+' : ''}${avgDelta.toStringAsFixed(2)}, '
        'win rate ${winDelta >= 0 ? '+' : ''}${winDelta.toStringAsFixed(1)} pts, '
        'trades ${candidate.tradeCount} vs ${baseline.tradeCount}.\n$verdict';
  }

  static String _r(double value) =>
      '${value >= 0 ? '+' : ''}${value.toStringAsFixed(2)}R';
}
