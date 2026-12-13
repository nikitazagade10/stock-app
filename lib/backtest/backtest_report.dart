import '../models/scan_result.dart';

/// How a simulated trade ended.
enum BacktestExit { stop, target, target2, trailing, horizon }

/// One trade the strategy would have taken, resolved on later bars.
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
    this.target2,
    this.quantity = 0,
    this.costR = 0,
    this.netPnl = 0,
    this.regime,
    this.sector,
    this.plannedRewardRisk = 0,
    this.entrySource = 'next open',
  });

  final String symbol;
  final ScanDirection direction;
  final int score;
  final DateTime entryDate;
  final double entry;
  final double stop;
  final double target;
  final double? target2;
  final DateTime exitDate;
  final double exit;
  final BacktestExit reason;
  final int barsHeld;

  /// Whole shares taken, from the risk-based size at the time of entry.
  final double quantity;

  /// Round-trip costs expressed in R.
  final double costR;

  /// Realised rupees after costs.
  final double netPnl;

  final String? regime;
  final String? sector;

  /// Reward-to-risk at entry, before costs.
  final double plannedRewardRisk;

  final String entrySource;

  double get risk => (entry - stop).abs();

  /// Gross result in R multiples.
  double get rMultiple {
    if (risk <= 0) return 0;
    final double move =
        direction == ScanDirection.buy ? exit - entry : entry - exit;
    return move / risk;
  }

  /// Result after estimated costs, in R.
  double get netR => rMultiple - costR;

  bool get isWin => netR > 0;

  @override
  String toString() =>
      '$symbol ${direction.shortLabel} ${_day(entryDate)} -> ${_day(exitDate)} '
      '${netR.toStringAsFixed(2)}R net (${reason.name})';

  static String _day(DateTime value) =>
      value.toIso8601String().split('T').first;
}

/// Metrics for a group of trades (a regime, a sector, in- or out-of-sample).
class BacktestGroup {
  const BacktestGroup({required this.label, required this.trades});

  final String label;
  final List<BacktestTrade> trades;

  int get count => trades.length;

  int get wins => trades.where((BacktestTrade t) => t.isWin).length;

  double get winRate => count == 0 ? 0 : wins / count * 100;

  double get totalR =>
      trades.fold<double>(0, (double sum, BacktestTrade t) => sum + t.netR);

  double get expectancyR => count == 0 ? 0 : totalR / count;

  double get totalPnl =>
      trades.fold<double>(0, (double sum, BacktestTrade t) => sum + t.netPnl);
}

/// Aggregate result of one strategy over one candle set.
class BacktestReport {
  const BacktestReport({
    required this.label,
    required this.trades,
    required this.decisions,
    required this.signals,
    required this.symbols,
    required this.horizonDays,
    this.skippedByRisk = 0,
    this.inSampleFraction = 0.8,
    this.hourlyAvailable = true,
    this.note,
    this.initialEquity = 100000,
  });

  final String label;
  final List<BacktestTrade> trades;

  /// Bars where a full score could be computed.
  final int decisions;

  /// Decisions that passed every gate and the minimum score.
  final int signals;

  final int symbols;
  final int horizonDays;

  /// Signals dropped by the portfolio limits (positions or combined risk).
  final int skippedByRisk;

  /// Fraction of the date range used for the in-sample report.
  final double inSampleFraction;

  /// False when the strategy needed hourly data that was not supplied.
  final bool hourlyAvailable;

  final String? note;
  final double initialEquity;

  int get tradeCount => trades.length;

  int get wins => trades.where((BacktestTrade t) => t.isWin).length;

  int get losses => tradeCount - wins;

  double get winRate => tradeCount == 0 ? 0 : wins / tradeCount * 100;

  double get grossProfit => trades
      .where((BacktestTrade t) => t.netPnl > 0)
      .fold<double>(0, (double sum, BacktestTrade t) => sum + t.netPnl);

  double get grossLoss => trades
      .where((BacktestTrade t) => t.netPnl < 0)
      .fold<double>(0, (double sum, BacktestTrade t) => sum - t.netPnl);

  double get profitFactor {
    if (grossLoss > 0) return grossProfit / grossLoss;
    return grossProfit > 0 ? double.infinity : 0;
  }

  double get netProfit => grossProfit - grossLoss;

  double get netReturnPct =>
      initialEquity <= 0 ? 0 : netProfit / initialEquity * 100;

  double get totalR =>
      trades.fold<double>(0, (double sum, BacktestTrade t) => sum + t.netR);

  double get averageR => tradeCount == 0 ? 0 : totalR / tradeCount;

  /// Net expectancy in R per trade, and in rupees per trade.
  double get expectancyR => averageR;

  double get expectancyRupees => tradeCount == 0 ? 0 : netProfit / tradeCount;

  double get averageWinR {
    final List<BacktestTrade> winners =
        trades.where((BacktestTrade t) => t.netR > 0).toList();
    if (winners.isEmpty) return 0;
    return winners.fold<double>(0, (double sum, BacktestTrade t) => sum + t.netR) /
        winners.length;
  }

  double get averageLossR {
    final List<BacktestTrade> losers =
        trades.where((BacktestTrade t) => t.netR < 0).toList();
    if (losers.isEmpty) return 0;
    return losers.fold<double>(0, (double sum, BacktestTrade t) => sum + t.netR) /
        losers.length;
  }

  double get averagePlannedRewardRisk => tradeCount == 0
      ? 0
      : trades.fold<double>(
              0, (double sum, BacktestTrade t) => sum + t.plannedRewardRisk) /
          tradeCount;

  double get averageBarsHeld => tradeCount == 0
      ? 0
      : trades.fold<int>(0, (int sum, BacktestTrade t) => sum + t.barsHeld) /
          tradeCount;

  double get stops => trades.where((BacktestTrade t) => t.reason == BacktestExit.stop).length.toDouble();

  double get targets => trades
      .where((BacktestTrade t) =>
          t.reason == BacktestExit.target || t.reason == BacktestExit.target2)
      .length
      .toDouble();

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
      equity += trade.netR;
      if (equity > peak) peak = equity;
      final double drawdown = peak - equity;
      if (drawdown > worst) worst = drawdown;
    }
    return worst;
  }

  /// Deepest peak-to-trough drawdown in rupees.
  double get maxDrawdownRupees {
    double equity = initialEquity;
    double peak = equity;
    double worst = 0;
    for (final BacktestTrade trade in ordered) {
      equity += trade.netPnl;
      if (equity > peak) peak = equity;
      final double drawdown = peak - equity;
      if (drawdown > worst) worst = drawdown;
    }
    return worst;
  }

  double get maxDrawdownPct =>
      initialEquity <= 0 ? 0 : maxDrawdownRupees / initialEquity * 100;

  /// Date that separates in-sample from out-of-sample trades.
  DateTime? get splitDate {
    if (trades.isEmpty) return null;
    final List<DateTime> dates =
        trades.map((BacktestTrade t) => t.entryDate).toList()..sort();
    final int index = ((dates.length - 1) * inSampleFraction).round();
    return dates[index];
  }

  List<BacktestTrade> get inSample {
    final DateTime? split = splitDate;
    if (split == null) return const <BacktestTrade>[];
    return trades
        .where((BacktestTrade t) => !t.entryDate.isAfter(split))
        .toList();
  }

  List<BacktestTrade> get outOfSample {
    final DateTime? split = splitDate;
    if (split == null) return const <BacktestTrade>[];
    return trades
        .where((BacktestTrade t) => t.entryDate.isAfter(split))
        .toList();
  }

  BacktestGroup get inSampleGroup =>
      BacktestGroup(label: 'In-sample', trades: inSample);

  BacktestGroup get outOfSampleGroup =>
      BacktestGroup(label: 'Out-of-sample', trades: outOfSample);

  /// Performance split by market regime at entry.
  List<BacktestGroup> get byRegime {
    final Map<String, List<BacktestTrade>> grouped =
        <String, List<BacktestTrade>>{};
    for (final BacktestTrade trade in trades) {
      grouped.putIfAbsent(trade.regime ?? 'unknown', () => <BacktestTrade>[])
          .add(trade);
    }
    return grouped.entries
        .map((MapEntry<String, List<BacktestTrade>> e) =>
            BacktestGroup(label: e.key, trades: e.value))
        .toList();
  }

  /// Performance split by sector at entry.
  List<BacktestGroup> get bySector {
    final Map<String, List<BacktestTrade>> grouped =
        <String, List<BacktestTrade>>{};
    for (final BacktestTrade trade in trades) {
      grouped.putIfAbsent(trade.sector ?? 'unknown', () => <BacktestTrade>[])
          .add(trade);
    }
    return grouped.entries
        .map((MapEntry<String, List<BacktestTrade>> e) =>
            BacktestGroup(label: e.key, trades: e.value))
        .toList();
  }

  /// Human-readable summary with the trade count behind every number.
  String format() {
    final StringBuffer buffer = StringBuffer()
      ..writeln('Strategy: $label')
      ..writeln('Symbols replayed: $symbols, decisions: $decisions, '
          'signals: $signals, skipped by risk limits: $skippedByRisk')
      ..writeln('Trades: $tradeCount (wins $wins, losses $losses)');
    if (!hourlyAvailable) {
      buffer.writeln('1H data unavailable: this strategy was not evaluated.');
    }
    if (tradeCount == 0) {
      buffer.writeln('No trades were produced.');
      return buffer.toString();
    }
    buffer
      ..writeln('Win rate: ${winRate.toStringAsFixed(1)}%')
      ..writeln('Net profit: ₹${netProfit.toStringAsFixed(0)} '
          '(${netReturnPct.toStringAsFixed(2)}% of equity)')
      ..writeln('Profit factor: ${profitFactor.toStringAsFixed(2)}')
      ..writeln('Expectancy: ${expectancyR.toStringAsFixed(2)}R '
          'per trade (₹${expectancyRupees.toStringAsFixed(0)})')
      ..writeln('Average win: ${averageWinR.toStringAsFixed(2)}R, '
          'average loss: ${averageLossR.toStringAsFixed(2)}R')
      ..writeln('Average planned R:R: '
          '${averagePlannedRewardRisk.toStringAsFixed(2)}')
      ..writeln('Max drawdown: ${maxDrawdownR.toStringAsFixed(2)}R / '
          '₹${maxDrawdownRupees.toStringAsFixed(0)} '
          '(${maxDrawdownPct.toStringAsFixed(2)}%)')
      ..writeln('Longest losing streak: $longestLosingStreak')
      ..writeln('Average holding: ${averageBarsHeld.toStringAsFixed(1)} sessions');
    final DateTime? split = splitDate;
    if (split != null) {
      buffer
        ..writeln('In-sample: ${inSampleGroup.count} trades, '
            '${inSampleGroup.expectancyR.toStringAsFixed(2)}R expectancy, '
            '${inSampleGroup.winRate.toStringAsFixed(1)}% wins')
        ..writeln('Out-of-sample: ${outOfSampleGroup.count} trades, '
            '${outOfSampleGroup.expectancyR.toStringAsFixed(2)}R expectancy, '
            '${outOfSampleGroup.winRate.toStringAsFixed(1)}% wins');
    }
    for (final BacktestGroup group in byRegime) {
      if (group.count < 2) continue;
      buffer.writeln('Regime ${group.label}: ${group.count} trades, '
          '${group.expectancyR.toStringAsFixed(2)}R expectancy');
    }
    for (final BacktestGroup group in bySector) {
      if (group.count < 2) continue;
      buffer.writeln('Sector ${group.label}: ${group.count} trades, '
          '${group.expectancyR.toStringAsFixed(2)}R expectancy');
    }
    if (note != null) buffer.writeln('Note: $note');
    buffer.writeln('All figures are after estimated transaction costs. '
        'Sample size: $tradeCount trades.');
    return buffer.toString();
  }

  /// Short verdict when two reports are compared on identical candles.
  static String compare(BacktestReport baseline, BacktestReport candidate) {
    if (candidate.tradeCount < 30 || baseline.tradeCount < 30) {
      return 'The sample is too small to compare strategies '
          '(${baseline.tradeCount} vs ${candidate.tradeCount} trades).';
    }
    final double delta = candidate.expectancyR - baseline.expectancyR;
    final bool betterOutOfSample = candidate.outOfSampleGroup.count >= 10 &&
        candidate.outOfSampleGroup.expectancyR >
            baseline.outOfSampleGroup.expectancyR;
    final String verdict = delta.abs() < 0.05
        ? 'MARGINAL'
        : delta > 0
            ? 'BETTER'
            : 'WORSE';
    return '$verdict: ${candidate.label} expectancy '
        '${candidate.expectancyR.toStringAsFixed(2)}R vs '
        '${baseline.expectancyR.toStringAsFixed(2)}R for ${baseline.label} '
        '(${candidate.tradeCount} vs ${baseline.tradeCount} trades). '
        '${betterOutOfSample ? 'It also holds out of sample.' : 'It does not clearly hold out of sample.'}';
  }
}
