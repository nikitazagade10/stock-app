import 'stock.dart';

/// Which side of the market a setup is looking at.
enum ScanDirection { buy, sell }

extension ScanDirectionLabel on ScanDirection {
  String get label => this == ScanDirection.buy ? 'Strong Buy' : 'Strong Sell';

  String get shortLabel => this == ScanDirection.buy ? 'BUY' : 'SELL';
}

/// Where a symbol ended up after a scan.
enum ScanStatus {
  /// Passed every gate and the score threshold.
  candidate,

  /// Scored, but at least one gate or the score threshold failed.
  nearMiss,

  /// Not enough history to compute the indicators.
  insufficientData,

  /// The last completed session is too old to be a fresh signal.
  staleData,
}

/// One row of the 100-point score breakdown.
class ScoreFactor {
  const ScoreFactor({
    required this.key,
    required this.label,
    required this.earned,
    required this.max,
    required this.note,
    this.passed = false,
  });

  final String key;
  final String label;
  final int earned;
  final int max;
  final String note;

  /// Whether the factor's condition is fully met (used for the gates).
  final bool passed;

  double get ratio => max == 0 ? 0 : earned / max;
}

/// Documented entry / stop / target for the setup.
class TradeSetup {
  const TradeSetup({
    required this.entry,
    required this.stop,
    required this.target,
    required this.atr,
    required this.range,
  });

  final double entry;
  final double stop;
  final double target;
  final double atr;

  /// Measured move (prior range) used for the target.
  final double range;

  double get risk => (entry - stop).abs();

  double get reward => (target - entry).abs();

  /// Reward-to-risk ratio; 0 when the risk distance is unusable.
  double get rewardRisk => risk <= 0 ? 0 : reward / risk;
}

/// Outcome of scanning one symbol.
class ScanResult {
  const ScanResult({
    required this.stock,
    required this.status,
    required this.direction,
    required this.score,
    required this.factors,
    required this.lastCandleDate,
    required this.evaluatedAt,
    this.quote,
    this.setup,
    this.warnings = const <String>[],
    this.metrics = const <String, double>{},
  });

  final Stock stock;
  final ScanStatus status;
  final ScanDirection direction;
  final int score;
  final List<ScoreFactor> factors;
  final DateTime? lastCandleDate;
  final DateTime evaluatedAt;
  final StockQuote? quote;
  final TradeSetup? setup;
  final List<String> warnings;
  final Map<String, double> metrics;

  bool get isStrong => status == ScanStatus.candidate;

  bool get hasData => status != ScanStatus.insufficientData;

  /// One-line status used by the UI.
  String get statusLabel => switch (status) {
        ScanStatus.candidate => direction.label,
        ScanStatus.nearMiss => 'Watch (score $score)',
        ScanStatus.insufficientData => 'Insufficient data',
        ScanStatus.staleData => 'Stale data',
      };

  static ScanResult insufficient({
    required Stock stock,
    required DateTime evaluatedAt,
    required String reason,
  }) =>
      ScanResult(
        stock: stock,
        status: ScanStatus.insufficientData,
        direction: ScanDirection.buy,
        score: 0,
        factors: const <ScoreFactor>[],
        lastCandleDate: null,
        evaluatedAt: evaluatedAt,
        warnings: <String>[reason],
      );

  static ScanResult stale({
    required Stock stock,
    required DateTime evaluatedAt,
    required DateTime lastCandleDate,
    required String reason,
  }) =>
      ScanResult(
        stock: stock,
        status: ScanStatus.staleData,
        direction: ScanDirection.buy,
        score: 0,
        factors: const <ScoreFactor>[],
        lastCandleDate: lastCandleDate,
        evaluatedAt: evaluatedAt,
        warnings: <String>[reason],
      );
}
