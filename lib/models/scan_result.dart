import 'stock.dart';

/// Which side of the market a setup is looking at.
enum ScanDirection { buy, sell }

extension ScanDirectionLabel on ScanDirection {
  String get label => this == ScanDirection.buy ? 'Strong Buy' : 'Strong Sell';

  String get shortLabel => this == ScanDirection.buy ? 'BUY' : 'SELL';
}

/// Where a symbol ended up after a scan.
enum ScanStatus {
  /// Every mandatory filter passed, the daily and 1H scores met the bar.
  candidate,

  /// Passed the daily filters but the 1H confirmation is missing or below the
  /// bar, or the daily score is in the watchlist band.
  watchlist,

  /// Scored, but at least one mandatory filter or the score threshold failed.
  nearMiss,

  /// Not enough history to compute the indicators.
  insufficientData,

  /// The last completed session is too old to be a fresh signal.
  staleData,
}

/// One mandatory filter with its outcome, so the UI can show why a stock was
/// rejected instead of hiding it.
class FilterCheck {
  const FilterCheck({
    required this.key,
    required this.label,
    required this.passed,
    required this.detail,
  });

  final String key;
  final String label;
  final bool passed;
  final String detail;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'key': key,
        'label': label,
        'passed': passed,
        'detail': detail,
      };

  static FilterCheck fromJson(Map<String, dynamic> json) => FilterCheck(
        key: json['key'] as String? ?? '',
        label: json['label'] as String? ?? '',
        passed: json['passed'] as bool? ?? false,
        detail: json['detail'] as String? ?? '',
      );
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

  /// Whether the factor's condition is fully met (used by the display icons).
  final bool passed;

  double get ratio => max == 0 ? 0 : earned / max;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'key': key,
        'label': label,
        'earned': earned,
        'max': max,
        'note': note,
        'passed': passed,
      };

  static ScoreFactor fromJson(Map<String, dynamic> json) => ScoreFactor(
        key: json['key'] as String? ?? '',
        label: json['label'] as String? ?? '',
        earned: (json['earned'] as num?)?.toInt() ?? 0,
        max: (json['max'] as num?)?.toInt() ?? 0,
        note: json['note'] as String? ?? '',
        passed: json['passed'] as bool? ?? false,
      );
}

/// Documented entry / stop / targets for the setup.
class TradeSetup {
  const TradeSetup({
    required this.entry,
    required this.stop,
    required this.target,
    required this.atr,
    required this.range,
    this.target2,
    this.entrySource = 'daily close',
    this.structureLevel,
    this.trailingStop,
  });

  final double entry;
  final double stop;
  final double target;
  final double atr;

  /// Structural range used for the measured move.
  final double range;

  /// Optional second target at approximately 3R.
  final double? target2;

  /// Where the entry price came from: the daily close or the confirmed 1H close.
  final String entrySource;

  /// The breakout/breakdown or swing level the stop was built from.
  final double? structureLevel;

  /// Trailing stop suggestion, when trailing is enabled.
  final double? trailingStop;

  double get risk => (entry - stop).abs();

  double get reward => (target - entry).abs();

  /// Reward-to-risk ratio of Target 1; 0 when the risk distance is unusable.
  double get rewardRisk => risk <= 0 ? 0 : reward / risk;

  /// Reward-to-risk ratio of Target 2, when present.
  double? get rewardRiskTarget2 {
    final double? second = target2;
    if (second == null || risk <= 0) return null;
    return (second - entry).abs() / risk;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'entry': entry,
        'stop': stop,
        'target': target,
        'atr': atr,
        'range': range,
        if (target2 != null) 'target2': target2,
        'entrySource': entrySource,
        if (structureLevel != null) 'structureLevel': structureLevel,
        if (trailingStop != null) 'trailingStop': trailingStop,
      };

  static TradeSetup fromJson(Map<String, dynamic> json) => TradeSetup(
        entry: (json['entry'] as num?)?.toDouble() ?? 0,
        stop: (json['stop'] as num?)?.toDouble() ?? 0,
        target: (json['target'] as num?)?.toDouble() ?? 0,
        atr: (json['atr'] as num?)?.toDouble() ?? 0,
        range: (json['range'] as num?)?.toDouble() ?? 0,
        target2: (json['target2'] as num?)?.toDouble(),
        entrySource: json['entrySource'] as String? ?? 'daily close',
        structureLevel: (json['structureLevel'] as num?)?.toDouble(),
        trailingStop: (json['trailingStop'] as num?)?.toDouble(),
      );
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
    this.buyScore,
    this.sellScore,
    this.factorsSell = const <ScoreFactor>[],
    this.filters = const <FilterCheck>[],
    this.hourlyScore,
    this.hourlyFactors = const <ScoreFactor>[],
    this.hourlyTimestamp,
    this.hourlyNote,
    this.positionSize,
    this.riskAmount,
    this.marketRegime,
    this.marketBreadthPct,
    this.sector,
    this.sectorStrength,
    this.dataTimestamp,
    this.setupType,
  });

  final Stock stock;
  final ScanStatus status;
  final ScanDirection direction;

  /// Score of [direction].
  final int score;

  final List<ScoreFactor> factors;
  final DateTime? lastCandleDate;
  final DateTime evaluatedAt;
  final StockQuote? quote;
  final TradeSetup? setup;
  final List<String> warnings;
  final Map<String, double> metrics;

  /// Both daily scores, so the UI can show BUY and SELL side by side.
  final int? buyScore;
  final int? sellScore;

  /// Factors of the opposite direction (kept out of the card, used on detail).
  final List<ScoreFactor> factorsSell;

  /// Mandatory filters for [direction].
  final List<FilterCheck> filters;

  /// 1H confirmation score, null when hourly data was not evaluated.
  final int? hourlyScore;
  final List<ScoreFactor> hourlyFactors;
  final DateTime? hourlyTimestamp;
  final String? hourlyNote;

  /// Whole-share quantity from the risk engine, when a setup exists.
  final double? positionSize;

  /// Rupee risk for [positionSize] at the setup stop.
  final double? riskAmount;

  /// Nifty regime at the signal time.
  final String? marketRegime;

  /// Percentage of the scanned universe above EMA50, when computed.
  final double? marketBreadthPct;

  final String? sector;
  final double? sectorStrength;

  /// Timestamp of the daily data the signal was built from.
  final DateTime? dataTimestamp;

  /// `Breakout` or `Pullback`: the setup that scored higher.
  final String? setupType;

  bool get isStrong => status == ScanStatus.candidate;

  bool get hasData =>
      status != ScanStatus.insufficientData && status != ScanStatus.staleData;

  bool get passesFilters =>
      filters.isNotEmpty && filters.every((FilterCheck f) => f.passed);

  List<FilterCheck> get failedFilters =>
      filters.where((FilterCheck f) => !f.passed).toList();

  bool get hourlyConfirmed =>
      hourlyScore != null && hourlyScore! >= 0 && status == ScanStatus.candidate;

  /// One-line status used by the UI.
  String get statusLabel => switch (status) {
        ScanStatus.candidate => direction == ScanDirection.buy
            ? (score >= 78 ? 'STRONG CANDIDATE' : 'CANDIDATE')
            : (score >= 78 ? 'STRONG SELL' : 'SELL CANDIDATE'),
        ScanStatus.watchlist => 'WATCHLIST',
        ScanStatus.nearMiss => score >= 50 ? 'NOT A SIGNAL YET' : 'NO TRADE',
        ScanStatus.insufficientData => 'INSUFFICIENT DATA',
        ScanStatus.staleData => 'STALE DATA',
      };

  static ScanResult insufficient({
    required Stock stock,
    required DateTime evaluatedAt,
    required String reason,
    List<FilterCheck> filters = const <FilterCheck>[],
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
        filters: filters,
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

  Map<String, dynamic> toJson() => <String, dynamic>{
        'stock': stock.toJson(),
        'status': status.name,
        'direction': direction.name,
        'score': score,
        'factors': factors.map((ScoreFactor f) => f.toJson()).toList(),
        'lastCandleDate': lastCandleDate?.millisecondsSinceEpoch,
        'evaluatedAt': evaluatedAt.millisecondsSinceEpoch,
        'quote': quote?.toJson(),
        'setup': setup?.toJson(),
        'warnings': warnings,
        'metrics': metrics,
        if (buyScore != null) 'buyScore': buyScore,
        if (sellScore != null) 'sellScore': sellScore,
        if (factorsSell.isNotEmpty)
          'factorsSell': factorsSell.map((ScoreFactor f) => f.toJson()).toList(),
        if (filters.isNotEmpty)
          'filters': filters.map((FilterCheck f) => f.toJson()).toList(),
        if (hourlyScore != null) 'hourlyScore': hourlyScore,
        if (hourlyFactors.isNotEmpty)
          'hourlyFactors':
              hourlyFactors.map((ScoreFactor f) => f.toJson()).toList(),
        if (hourlyTimestamp != null)
          'hourlyTimestamp': hourlyTimestamp!.millisecondsSinceEpoch,
        if (hourlyNote != null) 'hourlyNote': hourlyNote,
        if (positionSize != null) 'positionSize': positionSize,
        if (riskAmount != null) 'riskAmount': riskAmount,
        if (marketRegime != null) 'marketRegime': marketRegime,
        if (marketBreadthPct != null) 'marketBreadthPct': marketBreadthPct,
        if (sector != null) 'sector': sector,
        if (sectorStrength != null) 'sectorStrength': sectorStrength,
        if (dataTimestamp != null)
          'dataTimestamp': dataTimestamp!.millisecondsSinceEpoch,
        if (setupType != null) 'setupType': setupType,
      };

  static ScanResult? fromJson(Map<String, dynamic> json) {
    final dynamic stock = json['stock'];
    if (stock is! Map<String, dynamic>) return null;
    final dynamic factors = json['factors'];
    final dynamic factorsSell = json['factorsSell'];
    final dynamic hourlyFactors = json['hourlyFactors'];
    final dynamic filters = json['filters'];
    final dynamic quote = json['quote'];
    final dynamic setup = json['setup'];
    final dynamic metrics = json['metrics'];
    final int? lastCandle = (json['lastCandleDate'] as num?)?.toInt();
    final int? evaluated = (json['evaluatedAt'] as num?)?.toInt();
    final int? hourlyAt = (json['hourlyTimestamp'] as num?)?.toInt();
    final int? dataAt = (json['dataTimestamp'] as num?)?.toInt();
    if (evaluated == null) return null;
    return ScanResult(
      stock: Stock.fromJson(stock),
      status: _statusFrom(json['status'] as String?),
      direction: json['direction'] == ScanDirection.sell.name
          ? ScanDirection.sell
          : ScanDirection.buy,
      score: (json['score'] as num?)?.toInt() ?? 0,
      factors: _factors(factors),
      lastCandleDate: lastCandle == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(lastCandle),
      evaluatedAt: DateTime.fromMillisecondsSinceEpoch(evaluated),
      quote: quote is Map<String, dynamic> ? StockQuote.fromJson(quote) : null,
      setup: setup is Map<String, dynamic> ? TradeSetup.fromJson(setup) : null,
      warnings: (json['warnings'] as List<dynamic>? ?? const <dynamic>[])
          .whereType<String>()
          .toList(),
      metrics: metrics is Map
          ? metrics
              .map((dynamic key, dynamic value) => MapEntry<String, double>(
                    '$key',
                    value is num ? value.toDouble() : 0,
                  ))
          : const <String, double>{},
      buyScore: (json['buyScore'] as num?)?.toInt(),
      sellScore: (json['sellScore'] as num?)?.toInt(),
      factorsSell: _factors(factorsSell),
      filters: filters is List
          ? filters
              .whereType<Map<String, dynamic>>()
              .map(FilterCheck.fromJson)
              .toList()
          : const <FilterCheck>[],
      hourlyScore: (json['hourlyScore'] as num?)?.toInt(),
      hourlyFactors: _factors(hourlyFactors),
      hourlyTimestamp: hourlyAt == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(hourlyAt),
      hourlyNote: json['hourlyNote'] as String?,
      positionSize: (json['positionSize'] as num?)?.toDouble(),
      riskAmount: (json['riskAmount'] as num?)?.toDouble(),
      marketRegime: json['marketRegime'] as String?,
      marketBreadthPct: (json['marketBreadthPct'] as num?)?.toDouble(),
      sector: json['sector'] as String?,
      sectorStrength: (json['sectorStrength'] as num?)?.toDouble(),
      dataTimestamp:
          dataAt == null ? null : DateTime.fromMillisecondsSinceEpoch(dataAt),
      setupType: json['setupType'] as String?,
    );
  }

  static List<ScoreFactor> _factors(dynamic raw) => raw is List
      ? raw
          .whereType<Map<String, dynamic>>()
          .map(ScoreFactor.fromJson)
          .toList()
      : const <ScoreFactor>[];

  static ScanStatus _statusFrom(String? name) {
    for (final ScanStatus status in ScanStatus.values) {
      if (status.name == name) return status;
    }
    return ScanStatus.nearMiss;
  }
}
