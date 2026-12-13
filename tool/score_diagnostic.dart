// Daily score diagnostic: which V4 block or mandatory filter keeps scores
// below the 80-point strong-signal floor.
//
// Usage:
//   dart run tool/score_diagnostic.dart [--symbols=120] [--bars=300]
//
// The tool replays a deterministic, seeded set of synthetic daily series so the
// result is reproducible without a FYERS token. It is a structural check of the
// scoring rules, not a market measurement: real NSE data must come from the
// backtest tool or the app.
// ignore_for_file: avoid_print

import 'dart:math' as math;

import 'package:swing_scanner/models/candle.dart';
import 'package:swing_scanner/models/scan_result.dart';
import 'package:swing_scanner/models/scanner_settings.dart';
import 'package:swing_scanner/scanner/indicator_calculator.dart';
import 'package:swing_scanner/scanner/score_calculator.dart';
import 'package:swing_scanner/scanner/v4_weights.dart';

void main(List<String> args) {
  int symbols = 120;
  int bars = 300;
  for (final String arg in args) {
    final List<String> parts = arg.split('=');
    if (parts.length != 2) continue;
    if (parts[0] == '--symbols') symbols = int.tryParse(parts[1]) ?? symbols;
    if (parts[0] == '--bars') bars = int.tryParse(parts[1]) ?? bars;
  }

  const ScannerSettings settings = ScannerSettings();
  final math.Random random = math.Random(20261213);
  final List<Candle> benchmark = _series(random, bars: bars, drift: 0.04, vol: 0.7);

  final Map<String, int> filterFailures = <String, int>{};
  final Map<String, List<int>> blockLoss = <String, List<int>>{};
  final List<int> scores = <int>[];
  final Map<String, int> qualityPasses = <String, int>{
    'volatility contraction': 0,
    'base-volume contraction': 0,
    'close near the high': 0,
    'entry within 3% of the level': 0,
    'entry within 8% of EMA20': 0,
  };
  int evaluated = 0;
  int passedAll = 0;

  for (int s = 0; s < symbols; s++) {
    // Each symbol gets its own drift regime: some trend, some chop, some fall.
    final double drift = -0.10 + random.nextDouble() * 0.35;
    final List<Candle> candles =
        _series(random, bars: bars, drift: drift, vol: 1.2 + random.nextDouble() * 1.3);
    // Score the last 120 sessions of each symbol, the window that matters for
    // swing entries, so one random last bar does not decide the answer.
    for (int i = bars - 120; i < bars; i++) {
      if (i < 220) continue;
      final List<Candle> window = candles.sublist(0, i + 1);
      final List<Candle> benchWindow = benchmark.sublist(0, i + 1);
      final IndicatorSnapshot snapshot = IndicatorCalculator.snapshot(
        candles: window,
        benchmarkCandles: benchWindow,
        settings: settings,
      );
      if (!snapshot.hasIndicators) continue;
      final ScoreEvaluation buy =
          ScoreCalculator.evaluate(snapshot: snapshot, settings: settings, direction: ScanDirection.buy);
      final ScoreEvaluation sell =
          ScoreCalculator.evaluate(snapshot: snapshot, settings: settings, direction: ScanDirection.sell);
      final ScoreEvaluation chosen =
          buy.passesFilters == sell.passesFilters ? (buy.score >= sell.score ? buy : sell) : (buy.passesFilters ? buy : sell);
      evaluated++;
      for (final FilterCheck filter in chosen.filters) {
        if (!filter.passed) {
          filterFailures[filter.key] = (filterFailures[filter.key] ?? 0) + 1;
        }
      }
      if (!chosen.passesFilters) continue;
      passedAll++;
      scores.add(chosen.score);
      final double? contractionAtr = snapshot.atrContraction;
      final double? contractionRange = snapshot.rangeCompression;
      if ((contractionAtr != null && contractionAtr <= 0.85) ||
          (contractionRange != null && contractionRange <= 0.75)) {
        qualityPasses['volatility contraction'] =
            qualityPasses['volatility contraction']! + 1;
      }
      if (snapshot.baseVolumeRatio != null &&
          snapshot.baseVolumeRatio! <= 0.85) {
        qualityPasses['base-volume contraction'] =
            qualityPasses['base-volume contraction']! + 1;
      }
      final bool isBuy = chosen.direction == ScanDirection.buy;
      final double? closeLocation = snapshot.closeLocationValue;
      if (closeLocation != null && (isBuy ? closeLocation : 1 - closeLocation) >= 0.75) {
        qualityPasses['close near the high'] = qualityPasses['close near the high']! + 1;
      }
      final double? prior = isBuy ? snapshot.priorHigh : snapshot.priorLow;
      if (prior != null) {
        final double extensionPct = isBuy
            ? (snapshot.close - prior) / prior * 100
            : (prior - snapshot.close) / prior * 100;
        if (extensionPct >= 0 && extensionPct <= 3) {
          qualityPasses['entry within 3% of the level'] =
              qualityPasses['entry within 3% of the level']! + 1;
        }
      }
      final double? emaDistance = snapshot.distanceFromEmaShortPct;
      if (emaDistance != null) {
        final double emaExtension = isBuy ? emaDistance : -emaDistance;
        if (emaExtension >= 0 && emaExtension <= 8) {
          qualityPasses['entry within 8% of EMA20'] =
              qualityPasses['entry within 8% of EMA20']! + 1;
        }
      }
      for (final ScoreFactor factor in chosen.factors) {
        final int lost = factor.max - factor.earned;
        if (lost <= 0) continue;
        (blockLoss[factor.key] ??= <int>[]).add(lost);
      }
    }
  }

  scores.sort();
  final int strong = scores.where((int s) => s >= settings.minScoreStrong).length;
  final int watch = scores.where((int s) => s >= settings.minScoreWatchlist && s < settings.minScoreStrong).length;
  final int weak = scores.where((int s) => s >= settings.minScoreWeak && s < settings.minScoreWatchlist).length;
  final int rejected = scores.where((int s) => s < settings.minScoreWeak).length;

  String pct(int n, int total) => total == 0 ? '—' : '${(n * 100 / total).toStringAsFixed(1)}%';

  print('Synthetic replay: $symbols symbols x last 120 sessions');
  print('Evaluations: $evaluated   passed all daily filters: $passedAll (${pct(passedAll, evaluated)})');
  if (scores.isNotEmpty) {
    print('Score of filter-passing setups: median ${scores[scores.length ~/ 2]}, '
        'max ${scores.last}, min ${scores.first}');
  }
  print('');
  print('Score bands (of filter-passing setups)');
  print('  80+     : $strong (${pct(strong, passedAll)})');
  print('  70-79   : $watch (${pct(watch, passedAll)})');
  print('  60-69   : $weak (${pct(weak, passedAll)})');
  print('  below 60: $rejected (${pct(rejected, passedAll)})');
  print('');
  print('Points lost per block, filter-passing setups (max points in brackets)');
  final List<String> keys = blockLoss.keys.toList()
    ..sort((String a, String b) {
      final double la = _mean(blockLoss[a]!);
      final double lb = _mean(blockLoss[b]!);
      return lb.compareTo(la);
    });
  for (final String key in keys) {
    final List<int> losses = blockLoss[key]!;
    final int max = _maxFor(key);
    print('  ${key.padRight(18)} lost points on ${losses.length} setups, '
        'mean ${_mean(losses).toStringAsFixed(2)} of $max');
  }
  print('');
  print('Setup-quality sub-rules passed (of $passedAll filter-passing setups)');
  for (final MapEntry<String, int> entry in qualityPasses.entries) {
    print('  ${entry.key.padRight(30)} ${entry.value} (${pct(entry.value, passedAll)})');
  }
  print('');
  print('Mandatory filter failures (all evaluations)');
  final List<String> filterKeys = filterFailures.keys.toList()
    ..sort((String a, String b) => filterFailures[b]!.compareTo(filterFailures[a]!));
  for (final String key in filterKeys) {
    final int failures = filterFailures[key]!;
    print('  ${key.padRight(18)} $failures (${pct(failures, evaluated)})');
  }
}

double _mean(List<int> values) =>
    values.isEmpty ? 0 : values.reduce((int a, int b) => a + b) / values.length;

int _maxFor(String key) {
  switch (key) {
    case 'trend':
      return V4Weights.trendMax;
    case 'relative_strength':
      return V4Weights.relativeStrengthMax;
    case 'breakout':
      return V4Weights.breakoutMax;
    case 'volume':
      return V4Weights.volumeMax;
    case 'momentum':
      return V4Weights.momentumMax;
    case 'setup_quality':
      return V4Weights.qualityMax;
    case 'reward_risk':
      return V4Weights.rewardRiskMax;
  }
  return 0;
}

/// Seeded geometric walk with a volume profile; drift and volatility in percent.
List<Candle> _series(
  math.Random random, {
  required int bars,
  required double drift,
  required double vol,
}) {
  double price = 100 + random.nextDouble() * 900;
  double baseVolume = 300000 + random.nextDouble() * 2500000;
  final List<Candle> candles = <Candle>[];
  final DateTime start = DateTime(2025, 1, 1);
  for (int i = 0; i < bars; i++) {
    final double shock = _gaussian(random) * vol / 100;
    final double open = price;
    price *= 1 + drift / 100 + shock;
    if (price < 5) price = 5;
    final double high = math.max(open, price) * (1 + random.nextDouble() * vol / 200);
    final double low = math.min(open, price) * (1 - random.nextDouble() * vol / 200);
    // Real breakouts trade heavier: volume grows with the size of the move.
    final double moveMultiple = 1 + (shock.abs() / (vol / 100)) * 0.9;
    final double spike = random.nextDouble() < 0.08 ? 1.5 + random.nextDouble() : 1.0;
    final double volume =
        baseVolume * (0.6 + random.nextDouble() * 0.8) * moveMultiple * spike;
    candles.add(Candle(
      timestamp: start.add(Duration(days: i)),
      open: open,
      high: high,
      low: low,
      close: price,
      volume: volume,
    ));
  }
  return candles;
}

double _gaussian(math.Random random) {
  double u = 0;
  while (u == 0) {
    u = random.nextDouble();
  }
  final double v = random.nextDouble();
  return math.sqrt(-2 * math.log(u)) * math.cos(2 * math.pi * v);
}
