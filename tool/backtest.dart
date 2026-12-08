// Walk-forward backtest comparing the live weights against the legacy ones.
//
// It uses the same FYERS history endpoint and the same 400-day window the app
// fetches, so the candles are the ones the scanner already sees.
//
// Usage:
//   dart run tool/backtest.dart --token=<FYERS access token>
//   dart run tool/backtest.dart --token=... --symbols=NSE:RELIANCE-EQ,NSE:TCS-EQ
//   dart run tool/backtest.dart --token=... --horizon=15 --days=400 --min-score=55
//
// The token can also come from the FYERS_ACCESS_TOKEN environment variable, so
// it never has to appear in shell history.
import 'dart:io';

import 'package:swing_scanner/backtest/backtest_report.dart';
import 'package:swing_scanner/backtest/walk_forward_backtest.dart';
import 'package:swing_scanner/config/app_config.dart';
import 'package:swing_scanner/models/candle.dart';
import 'package:swing_scanner/models/scanner_settings.dart';
import 'package:swing_scanner/scanner/score_weights.dart';
import 'package:swing_scanner/services/fyers_market_data_service.dart';

const String _usage = '''
Walk-forward backtest for the swing scanner.

  dart run tool/backtest.dart --token=<FYERS access token> [options]

Options:
  --symbols=NSE:A-EQ,NSE:B-EQ   symbols to replay (default: the app universe)
  --horizon=10                  sessions after entry before a trade is closed
  --days=400                    calendar days of history to fetch
  --min-score=60                minimum score for a signal to count
  --token=<token>               FYERS access token (or FYERS_ACCESS_TOKEN)

Every decision uses only the candles up to that session, and each signal is
then simulated on the bars that follow, so the comparison is out of sample.
''';

Future<void> main(List<String> args) async {
  final Map<String, String> options = <String, String>{};
  for (final String arg in args) {
    if (arg == '--help' || arg == '-h') {
      stdout.writeln(_usage);
      return;
    }
    if (!arg.startsWith('--') || !arg.contains('=')) {
      stderr.writeln('Unrecognised argument: $arg\n');
      stderr.writeln(_usage);
      exitCode = 64;
      return;
    }
    final int split = arg.indexOf('=');
    options[arg.substring(2, split)] = arg.substring(split + 1);
  }

  final String token =
      (options['token'] ?? Platform.environment['FYERS_ACCESS_TOKEN'] ?? '')
          .trim();
  if (token.isEmpty) {
    stderr.writeln('No FYERS access token: pass --token=... or set '
        'FYERS_ACCESS_TOKEN.\n');
    stderr.writeln(_usage);
    exitCode = 64;
    return;
  }

  final int horizon = int.tryParse(options['horizon'] ?? '') ?? 10;
  final int days = int.tryParse(options['days'] ?? '') ?? AppConfig.historyDays;
  final int? minScore = int.tryParse(options['min-score'] ?? '');
  if (horizon < 1) {
    stderr.writeln('--horizon must be at least 1.');
    exitCode = 64;
    return;
  }

  final ScannerSettings settings = minScore == null
      ? const ScannerSettings()
      : const ScannerSettings().copyWith(minScore: minScore);

  final List<String> symbols = (options['symbols'] ?? '').trim().isEmpty
      ? settings.universe
      : options['symbols']!
          .split(',')
          .map((String s) => s.trim())
          .where((String s) => s.isNotEmpty)
          .toList();

  final FyersMarketDataService api =
      FyersMarketDataService(tokenProvider: () async => token);
  final DateTime to = DateTime.now();
  final DateTime from = to.subtract(Duration(days: days));

  stdout.writeln('Fetching $days days of daily candles for '
      '${symbols.length} symbols plus the Nifty benchmark...');

  List<Candle> benchmark;
  try {
    benchmark = await _fetch(api, AppConfig.niftySymbol, from, to);
  } on FyersApiException catch (error) {
    stderr.writeln('Benchmark fetch failed: $error');
    exitCode = 1;
    return;
  }
  if (benchmark.length < settings.rsLongLookback + 5) {
    stderr.writeln('Benchmark returned only ${benchmark.length} candles; '
        'relative strength cannot be computed.');
    exitCode = 1;
    return;
  }

  final Map<String, List<Candle>> candlesBySymbol = <String, List<Candle>>{};
  for (final String symbol in symbols) {
    try {
      final List<Candle> candles = await _fetch(api, symbol, from, to);
      if (candles.isEmpty) {
        stdout.writeln('  $symbol: no candles, skipped');
        continue;
      }
      candlesBySymbol[symbol] = candles;
      stdout.writeln('  $symbol: ${candles.length} candles');
    } on FyersApiException catch (error) {
      stdout.writeln('  $symbol: skipped ($error)');
    }
    await Future<void>.delayed(const Duration(milliseconds: 1300));
  }
  if (candlesBySymbol.isEmpty) {
    stderr.writeln('No candles to replay.');
    exitCode = 1;
    return;
  }

  final BacktestConfig live = BacktestConfig(
    label: 'rebalanced + setup quality',
    settings: settings,
    horizonDays: horizon,
  );
  final BacktestConfig legacy = BacktestConfig(
    label: 'legacy weights (no setup quality)',
    settings: settings,
    weights: ScoreWeights.legacy,
    horizonDays: horizon,
  );

  final DateTime started = DateTime.now();
  final BacktestReport legacyReport = WalkForwardBacktest.run(
    candlesBySymbol: candlesBySymbol,
    benchmarkCandles: benchmark,
    config: legacy,
  );
  final BacktestReport liveReport = WalkForwardBacktest.run(
    candlesBySymbol: candlesBySymbol,
    benchmarkCandles: benchmark,
    config: live,
  );
  final Duration elapsed = DateTime.now().difference(started);

  stdout
    ..writeln('')
    ..writeln(
        'Same candles, same gates, same minimum score (${settings.minScore}):')
    ..writeln('')
    ..writeln(legacyReport.format())
    ..writeln('')
    ..writeln(liveReport.format())
    ..writeln('')
    ..writeln(BacktestReport.compare(legacyReport, liveReport))
    ..writeln('')
    ..writeln('Replayed in ${elapsed.inSeconds}s. Profits here are in R '
        'multiples, not rupees; costs, slippage and taxes are not modelled.');
}

Future<List<Candle>> _fetch(
  FyersMarketDataService api,
  String symbol,
  DateTime from,
  DateTime to,
) async {
  final List<Candle> candles =
      await api.fetchDailyCandles(symbol, from: from, to: to);
  candles.sort((Candle a, Candle b) => a.timestamp.compareTo(b.timestamp));
  return candles;
}
