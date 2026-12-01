import '../config/app_config.dart';
import '../models/candle.dart';
import '../models/scan_result.dart';
import '../models/scanner_settings.dart';
import '../models/stock.dart';
import '../scanner/indicator_calculator.dart';
import '../scanner/stock_scanner.dart';
import '../services/fyers_auth_service.dart';
import '../services/fyers_market_data_service.dart';
import '../services/local_storage_service.dart';

/// Progress of a running scan.
class ScanProgress {
  const ScanProgress({
    required this.completed,
    required this.total,
    this.currentSymbol,
  });

  final int completed;
  final int total;
  final String? currentSymbol;

  double get fraction => total == 0 ? 0 : completed / total;
}

/// Result of one scan pass over the universe.
class ScanRun {
  const ScanRun({
    required this.results,
    required this.errors,
    required this.startedAt,
    required this.finishedAt,
    required this.marketTrendLabel,
    this.benchmarkLastSession,
    this.quotesFetchedAt,
    this.marketStatus,
  });

  final List<ScanResult> results;

  /// Symbol -> message for symbols that could not be scanned.
  final Map<String, String> errors;

  final DateTime startedAt;
  final DateTime finishedAt;
  final String marketTrendLabel;
  final DateTime? benchmarkLastSession;
  final DateTime? quotesFetchedAt;
  final MarketStatus? marketStatus;

  List<ScanResult> get buys => results
      .where((ScanResult r) =>
          r.status == ScanStatus.candidate && r.direction == ScanDirection.buy)
      .toList()
    ..sort((ScanResult a, ScanResult b) => b.score.compareTo(a.score));

  List<ScanResult> get sells => results
      .where((ScanResult r) =>
          r.status == ScanStatus.candidate && r.direction == ScanDirection.sell)
      .toList()
    ..sort((ScanResult a, ScanResult b) => b.score.compareTo(a.score));

  List<ScanResult> get nearMisses => results
      .where((ScanResult r) => r.status == ScanStatus.nearMiss)
      .toList()
    ..sort((ScanResult a, ScanResult b) => b.score.compareTo(a.score));

  ScanResult? resultFor(String ticker) {
    for (final ScanResult result in results) {
      if (result.stock.ticker == ticker) return result;
    }
    return null;
  }

  /// Compact "x minutes ago" description of the data freshness.
  String get quotesAgeLabel {
    final DateTime? at = quotesFetchedAt;
    if (at == null) return 'No quotes yet';
    final Duration age = DateTime.now().difference(at);
    if (age.inMinutes < 1) return 'just now';
    if (age.inMinutes < 60) return '${age.inMinutes} min ago';
    if (age.inHours < 24) return '${age.inHours} h ago';
    return '${age.inDays} d ago';
  }
}

/// Fetches and caches daily candles, then runs the scanner.
class MarketDataRepository {
  MarketDataRepository({
    required FyersMarketDataService api,
    required LocalStorageService storage,
    required FyersAuthService auth,
    StockScanner scanner = const StockScanner(),
  })  : _api = api,
        _storage = storage,
        _auth = auth,
        _scanner = scanner;

  final FyersMarketDataService _api;
  final LocalStorageService _storage;
  final FyersAuthService _auth;
  final StockScanner _scanner;

  static const Duration _cacheTtl = Duration(hours: 6);

  /// Candles for [stock], from cache when fresh, otherwise from FYERS.
  Future<({List<Candle> candles, bool fromCache, DateTime? fetchedAt})> candlesFor(
    Stock stock, {
    bool forceRefresh = false,
  }) async {
    final CachedCandles? cached = _storage.loadCandles(stock.ticker);
    final bool fresh = cached != null &&
        cached.isFresh(_cacheTtl, DateTime.now()) &&
        cached.candles.isNotEmpty;
    if (fresh && !forceRefresh) {
      return (
        candles: cached.candles,
        fromCache: true,
        fetchedAt: cached.fetchedAt,
      );
    }

    try {
      final DateTime to = DateTime.now();
      final DateTime from = to.subtract(const Duration(days: AppConfig.historyDays));
      final List<Candle> candles =
          await _api.fetchDailyCandles(stock.ticker, from: from, to: to);
      if (candles.isNotEmpty) {
        await _storage.saveCandles(stock.ticker, candles);
        return (candles: candles, fromCache: false, fetchedAt: DateTime.now());
      }
      if (cached != null && cached.candles.isNotEmpty) {
        return (
          candles: cached.candles,
          fromCache: true,
          fetchedAt: cached.fetchedAt,
        );
      }
      return (candles: <Candle>[], fromCache: false, fetchedAt: null);
    } on FyersApiException {
      if (cached != null && cached.candles.isNotEmpty) {
        return (
          candles: cached.candles,
          fromCache: true,
          fetchedAt: cached.fetchedAt,
        );
      }
      rethrow;
    }
  }

  Future<Map<String, StockQuote>> refreshQuotes(List<String> tickers) async {
    final Map<String, StockQuote> quotes = await _api.fetchQuotes(tickers);
    if (quotes.isNotEmpty) await _storage.saveQuotes(quotes);
    return quotes;
  }

  Future<MarketStatus?> fetchMarketStatus() async {
    final MarketStatus? status = await _api.fetchMarketStatus();
    if (status != null) {
      await _storage.saveMarketStatusLabel(status.label);
    }
    return status;
  }

  /// Resolves a user-typed symbol against the FYERS symbol master.
  ///
  /// An unknown symbol is not a scan-stopping problem — the scanner just skips
  /// it. This keeps a universe containing a symbol the master doesn't carry from
  /// aborting the whole scan.
  Future<Stock> resolveStock(String rawTicker) async {
    final String cleaned = rawTicker.trim().toUpperCase();
    if (cleaned.isEmpty) {
      throw const FormatException('Enter a symbol, for example RELIANCE.');
    }
    final String candidate =
        cleaned.contains(':') ? cleaned : 'NSE:$cleaned';
    final String ticker = candidate.contains('-') ? candidate : '$candidate-EQ';

    Map<String, String> names = _storage.loadSymbolMaster();
    if (names.isEmpty) {
      try {
        names = await _api.fetchSymbolMaster();
        await _storage.saveSymbolMaster(names);
      } on FyersApiException {
        names = <String, String>{}; // offline: accept the typed symbol
      }
    }
    if (names.isNotEmpty && !names.containsKey(ticker)) {
      // Don't throw — unknown symbols are skipped during the scan.
      return Stock.fromTicker(ticker, name: '');
    }
    return Stock.fromTicker(ticker, name: names[ticker] ?? '');
  }

  /// Runs a full scan over the configured universe plus [extraStocks]
  /// (the watchlist, so every watched symbol shows a fresh score).
  Future<ScanRun> runScan({
    required ScannerSettings settings,
    List<Stock> extraStocks = const <Stock>[],
    bool forceRefresh = false,
    void Function(ScanProgress progress)? onProgress,
  }) async {
    final String? token = await _auth.storedToken();
    if (token == null) {
      throw FyersApiException(
        'Not connected to FYERS. Connect in Settings to load market data.',
        authExpired: true,
      );
    }

    final DateTime startedAt = DateTime.now();
    final Map<String, Stock> stocks = <String, Stock>{};
    for (final String ticker in settings.universe) {
      final Stock stock = Stock.fromTicker(ticker);
      stocks[stock.ticker] = stock;
    }
    for (final Stock stock in extraStocks) {
      stocks[stock.ticker] = stock;
    }
    final List<Stock> ordered = stocks.values.toList();

    final List<Candle> benchmark = await _candlesForBenchmark(forceRefresh: forceRefresh);
    final (String trendLabel, DateTime? benchmarkSession) = _marketTrend(benchmark, settings);

    Map<String, StockQuote> quotes = <String, StockQuote>{};
    DateTime? quotesFetchedAt;
    MarketStatus? marketStatus;
    final Map<String, String> errors = <String, String>{};

    try {
      quotes = await refreshQuotes(ordered.map((Stock s) => s.ticker).toList());
      if (quotes.isNotEmpty) quotesFetchedAt = DateTime.now();
    } on FyersApiException catch (error) {
      if (error.authExpired) rethrow;
      errors['quotes'] = error.message;
    }
    try {
      marketStatus = await fetchMarketStatus();
    } on FyersApiException {
      marketStatus = null;
    }

    final List<ScanResult> results = <ScanResult>[];
    int completed = 0;
    for (final Stock stock in ordered) {
      onProgress?.call(ScanProgress(
        completed: completed,
        total: ordered.length,
        currentSymbol: stock.displaySymbol,
      ));
      try {
        await _pace();
        final ({List<Candle> candles, bool fromCache, DateTime? fetchedAt}) data =
            await candlesFor(stock, forceRefresh: forceRefresh);
        results.add(_scanner.scan(
          stock: stock,
          candles: data.candles,
          benchmarkCandles: benchmark,
          settings: settings,
          quote: quotes[stock.ticker],
          now: DateTime.now(),
        ));
      } on FyersApiException catch (error) {
        if (error.authExpired) rethrow;
        // An unknown symbol is not a scan problem — just skip it quietly.
        if (_isInvalidSymbol(error.message)) {
          errors[stock.ticker] = 'Symbol not recognised by FYERS: $error';
        } else {
          errors[stock.ticker] = error.message;
        }
      } catch (error) {
        errors[stock.ticker] = 'Unexpected error: $error';
      }
      completed++;
      // Stay polite with the FYERS data rate limits between symbols.
      await _pace();
    }
    onProgress?.call(ScanProgress(completed: ordered.length, total: ordered.length));

    results.sort((ScanResult a, ScanResult b) {
      if (a.isStrong != b.isStrong) return a.isStrong ? -1 : 1;
      return b.score.compareTo(a.score);
    });

    return ScanRun(
      results: results,
      errors: errors,
      startedAt: startedAt,
      finishedAt: DateTime.now(),
      marketTrendLabel: trendLabel,
      benchmarkLastSession: benchmarkSession,
      quotesFetchedAt: quotesFetchedAt,
      marketStatus: marketStatus,
    );
  }

  /// Request pacing for the Standard plan's 50 requests/minute data limit.
  ///
  /// The scan issues roughly 3-4 FYERS requests per symbol (history chunks +
  /// quotes + market status + symbol master), so a scan of 30 symbols can exceed
  /// the per-minute cap. Stay safely under it by spacing requests.
  static const Duration _requestPace = Duration(milliseconds: 1300);

  Future<void> _pace() async {
    await Future<void>.delayed(_requestPace);
  }

  bool _isInvalidSymbol(String message) {
    return message.toLowerCase().contains('invalid symbol') ||
        message.toLowerCase().contains('invalid symbol provided');
  }

  Future<List<Candle>> _candlesForBenchmark({required bool forceRefresh}) async {
    final Stock benchmark = Stock.fromTicker(AppConfig.niftySymbol,
        name: AppConfig.niftyDisplayName);
    try {
      final data = await candlesFor(benchmark, forceRefresh: forceRefresh);
      return data.candles;
    } on FyersApiException catch (error) {
      if (error.authExpired) rethrow;
      return <Candle>[];
    }
  }

  (String, DateTime?) _marketTrend(
    List<Candle> benchmark,
    ScannerSettings settings,
  ) {
    final List<Candle> clean = StockScanner.cleanCandles(benchmark);
    if (clean.length < 55) return ('Unknown (no benchmark data)', null);
    final List<double> closes =
        clean.map((Candle c) => c.close).toList(growable: false);
    final double close = closes.last;
    final double? ema20 = IndicatorCalculator.ema(closes, 20).last;
    final double? ema50 = IndicatorCalculator.ema(closes, 50).last;
    if (ema20 == null || ema50 == null) {
      return ('Unknown (no benchmark data)', clean.last.sessionDate);
    }
    final String label;
    if (close > ema20 && ema20 > ema50) {
      label = 'Bullish (Nifty above EMA20 and EMA20 above EMA50)';
    } else if (close < ema20 && ema20 < ema50) {
      label = 'Bearish (Nifty below EMA20 and EMA20 below EMA50)';
    } else {
      label = 'Mixed / range-bound';
    }
    return (label, clean.last.sessionDate);
  }
}
