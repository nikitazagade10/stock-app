// Walk-forward backtest comparing Strategy A, B and C.
//
// A: the previous daily score (legacy weights, legacy gates).
// B: the V4 daily score with mandatory filters.
// C: V4 daily score plus the 1H entry confirmation.
//
// It uses the same FYERS history endpoints and the same 400-day window the app
// fetches by default.
//
// Usage:
//   dart run tool/backtest.dart --token=<FYERS access token>
//   dart run tool/backtest.dart --token=... --symbols=NSE:RELIANCE-EQ,NSE:TCS-EQ
//   dart run tool/backtest.dart --token=... --horizon=10 --days=1500
//   dart run tool/backtest.dart --token=... --with-1h --hourly-days=120
//
// The token can also come from the FYERS_ACCESS_TOKEN environment variable, so
// it never has to appear in shell history.
import 'dart:io';

import 'package:swing_scanner/backtest/backtest_report.dart';
import 'package:swing_scanner/backtest/walk_forward_backtest.dart';
import 'package:swing_scanner/config/app_config.dart';
import 'package:swing_scanner/models/candle.dart';
import 'package:swing_scanner/models/scanner_settings.dart';
import 'package:swing_scanner/models/sector_members.dart';
import 'package:swing_scanner/scanner/score_weights.dart';
import 'package:swing_scanner/services/fyers_market_data_service.dart';

const String _usage = '''
Walk-forward backtest for the swing scanner.

  dart run tool/backtest.dart --token=<FYERS access token> [options]

Options:
  --symbols=NSE:A-EQ,NSE:B-EQ   symbols to replay (default: the app universe)
  --horizon=10                  sessions after entry before a trade is closed
  --days=400                    calendar days of daily history to fetch
  --min-score=80                strong-signal daily score floor
  --equity=100000               starting account equity in rupees
  --with-1h                     also evaluate Strategy C (1H confirmation)
  --hourly-days=120             calendar days of hourly history for Strategy C
  --token=<token>               FYERS access token (or FYERS_ACCESS_TOKEN)

Every decision uses only the candles up to that session. Entries fill at the
next bar's open, costs are charged, and the first 80% of trades are reported
separately from the last 20%.
''';

Future<void> main(List<String> args) async {
  final Map<String, String> options = <String, String>{};
  final Set<String> flags = <String>{};
  for (final String arg in args) {
    if (arg == '--help' || arg == '-h') {
      stdout.writeln(_usage);
      return;
    }
    if (!arg.startsWith('--')) {
      stderr.writeln('Unrecognised argument: $arg\n');
      stderr.writeln(_usage);
      exitCode = 64;
      return;
    }
    final String body = arg.substring(2);
    if (!body.contains('=')) {
      flags.add(body);
      continue;
    }
    final int split = body.indexOf('=');
    options[body.substring(0, split)] = body.substring(split + 1);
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
  final int hourlyDays = int.tryParse(options['hourly-days'] ?? '') ?? 120;
  final int? minScore = int.tryParse(options['min-score'] ?? '');
  final double? equity = double.tryParse(options['equity'] ?? '');
  if (horizon < 1) {
    stderr.writeln('--horizon must be at least 1.');
    exitCode = 64;
    return;
  }
  if (days < 400) {
    stderr.writeln('Warning: fewer than 400 calendar days is usually too '
        'short for EMA200 and a meaningful out-of-sample sample.');
  }

  ScannerSettings settings = const ScannerSettings();
  if (minScore != null) settings = settings.copyWith(minScoreStrong: minScore);
  if (equity != null) settings = settings.copyWith(accountEquity: equity);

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
  final Map<String, String> sectorBySymbol = <String, String>{};
  for (final String symbol in symbols) {
    try {
      final List<Candle> candles = await _fetch(api, symbol, from, to);
      if (candles.length < settings.requiredCandles) {
        stdout.writeln('  $symbol: ${candles.length} candles, skipped '
            '(needs ${settings.requiredCandles})');
        continue;
      }
      candlesBySymbol[symbol] = candles;
      final String? sector = sectorOfTicker(symbol);
      if (sector != null) {
        sectorBySymbol[symbol] = sectorName(sector) ?? sector;
      }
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

  // ---- Strategy A and B: daily only ---------------------------------------
  final BacktestConfig legacy = BacktestConfig(
    label: 'Strategy A: legacy daily score',
    settings: settings,
    weights: ScoreWeights.legacy,
    strategy: BacktestStrategy.legacyV3,
    horizonDays: horizon,
  );
  final BacktestConfig v4 = BacktestConfig(
    label: 'Strategy B: V4 daily score',
    settings: settings,
    strategy: BacktestStrategy.v4Daily,
    horizonDays: horizon,
  );

  final DateTime started = DateTime.now();
  final BacktestReport legacyReport = WalkForwardBacktest.run(
    candlesBySymbol: candlesBySymbol,
    benchmarkCandles: benchmark,
    config: legacy,
    sectorBySymbol: sectorBySymbol,
  );
  final BacktestReport v4Report = WalkForwardBacktest.run(
    candlesBySymbol: candlesBySymbol,
    benchmarkCandles: benchmark,
    config: v4,
    sectorBySymbol: sectorBySymbol,
  );

  // ---- Strategy C: daily + 1H ---------------------------------------------
  final Map<String, List<Candle>> hourlyBySymbol = <String, List<Candle>>{};
  if (flags.contains('with-1h')) {
    final DateTime hourlyFrom =
        to.subtract(Duration(days: hourlyDays));
    stdout.writeln('\nFetching $hourlyDays days of hourly candles for '
        'Strategy C...');
    for (final String symbol in candlesBySymbol.keys) {
      try {
        final List<Candle> hourly =
            await api.fetchHourlyCandles(symbol, from: hourlyFrom, to: to);
        if (hourly.isNotEmpty) hourlyBySymbol[symbol] = hourly;
        stdout.writeln('  $symbol: ${hourly.length} hourly candles');
      } on FyersApiException catch (error) {
        stdout.writeln('  $symbol: hourly skipped ($error)');
      }
      await Future<void>.delayed(const Duration(milliseconds: 1300));
    }
  }
  final BacktestConfig withHourly = BacktestConfig(
    label: 'Strategy C: V4 daily + 1H confirmation',
    settings: settings,
    strategy: BacktestStrategy.v4With1h,
    horizonDays: horizon,
  );
  final BacktestReport hourlyReport = WalkForwardBacktest.run(
    candlesBySymbol: candlesBySymbol,
    benchmarkCandles: benchmark,
    config: withHourly,
    hourlyBySymbol: hourlyBySymbol,
    sectorBySymbol: sectorBySymbol,
  );
  final Duration elapsed = DateTime.now().difference(started);

  stdout
    ..writeln('')
    ..writeln('Same candles, same gates, same minimum score '
        '(${settings.minScoreStrong}):')
    ..writeln('')
    ..writeln(legacyReport.format())
    ..writeln('')
    ..writeln(v4Report.format())
    ..writeln('')
    ..writeln(hourlyReport.format())
    ..writeln('')
    ..writeln(BacktestReport.compare(legacyReport, v4Report))
    ..writeln(BacktestReport.compare(v4Report, hourlyReport))
    ..writeln('')
    ..writeln('Replayed in ${elapsed.inSeconds}s. Profits are in R multiples '
        'and rupees after estimated costs; slippage and taxes are modelled but '
        'partial fills and real broker behaviour are not.');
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
