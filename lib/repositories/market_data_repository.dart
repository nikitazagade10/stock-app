import 'dart:convert';

import '../config/app_config.dart';
import '../models/candle.dart';
import '../models/market_index.dart';
import '../models/scan_result.dart';
import '../models/scanner_settings.dart';
import '../models/stock.dart';
import '../models/sector_members.dart';
import '../scanner/indicator_calculator.dart';
import '../scanner/market_context.dart';
import '../scanner/stock_scanner.dart';
import '../services/fyers_market_data_service.dart';
import '../services/local_storage_service.dart';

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
    this.marketRegime,
    this.marketBreadthPct,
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

  /// Nifty regime at scan time (`bullish`, `bearish`, `neutral`, `unknown`).
  final String? marketRegime;

  /// Percentage of scanned stocks above their EMA50.
  final double? marketBreadthPct;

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

  /// Scored stocks that still wait for the 1H entry or the 80-point floor.
  /// They pass the daily filters but are not signals yet.
  List<ScanResult> get buyWatchlist => results
      .where((ScanResult r) =>
          r.status == ScanStatus.watchlist && r.direction == ScanDirection.buy)
      .toList()
    ..sort((ScanResult a, ScanResult b) => b.score.compareTo(a.score));

  List<ScanResult> get sellWatchlist => results
      .where((ScanResult r) =>
          r.status == ScanStatus.watchlist && r.direction == ScanDirection.sell)
      .toList()
    ..sort((ScanResult a, ScanResult b) => b.score.compareTo(a.score));

  List<ScanResult> get nearMisses =>
      results.where((ScanResult r) => r.status == ScanStatus.nearMiss).toList()
        ..sort((ScanResult a, ScanResult b) => b.score.compareTo(a.score));

  ScanResult? resultFor(String ticker) {
    for (final ScanResult result in results) {
      if (result.stock.ticker == ticker) return result;
    }
    return null;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'results': results.map((ScanResult r) => r.toJson()).toList(),
        'errors': errors,
        'startedAt': startedAt.millisecondsSinceEpoch,
        'finishedAt': finishedAt.millisecondsSinceEpoch,
        'marketTrendLabel': marketTrendLabel,
        'benchmarkLastSession': benchmarkLastSession?.millisecondsSinceEpoch,
        'quotesFetchedAt': quotesFetchedAt?.millisecondsSinceEpoch,
        'marketStatus': marketStatus?.toJson(),
        if (marketRegime != null) 'marketRegime': marketRegime,
        if (marketBreadthPct != null) 'marketBreadthPct': marketBreadthPct,
      };

  String encode() => jsonEncode(toJson());

  /// Rebuilds a stored run; returns null when the payload is unusable.
  static ScanRun? decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final dynamic decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final int? started = (decoded['startedAt'] as num?)?.toInt();
      final int? finished = (decoded['finishedAt'] as num?)?.toInt();
      if (started == null || finished == null) return null;
      final dynamic results = decoded['results'];
      final dynamic errors = decoded['errors'];
      final dynamic status = decoded['marketStatus'];
      final int? benchmark = (decoded['benchmarkLastSession'] as num?)?.toInt();
      final int? quotes = (decoded['quotesFetchedAt'] as num?)?.toInt();
      return ScanRun(
        results: results is List
            ? results
                .whereType<Map<String, dynamic>>()
                .map(ScanResult.fromJson)
                .whereType<ScanResult>()
                .toList()
            : <ScanResult>[],
        errors: errors is Map
            ? errors.map((dynamic key, dynamic value) =>
                MapEntry<String, String>('$key', '$value'))
            : <String, String>{},
        startedAt: DateTime.fromMillisecondsSinceEpoch(started),
        finishedAt: DateTime.fromMillisecondsSinceEpoch(finished),
        marketTrendLabel: decoded['marketTrendLabel'] as String? ?? '',
        benchmarkLastSession: benchmark == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(benchmark),
        quotesFetchedAt:
            quotes == null ? null : DateTime.fromMillisecondsSinceEpoch(quotes),
        marketStatus: status is Map<String, dynamic>
            ? MarketStatus.fromJson(status)
            : null,
        marketRegime: decoded['marketRegime'] as String?,
        marketBreadthPct: (decoded['marketBreadthPct'] as num?)?.toDouble(),
      );
    } catch (_) {
      return null;
    }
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
    StockScanner scanner = const StockScanner(),
  })  : _api = api,
        _storage = storage,
        _scanner = scanner;

  final FyersMarketDataService _api;
  final LocalStorageService _storage;
  final StockScanner _scanner;

  static const Duration _cacheTtl = Duration(hours: 6);

  /// Hourly series are large, so they stay in memory for the session instead
  /// of going into shared preferences.
  final Map<String, ({List<Candle> candles, DateTime fetchedAt})> _hourlyCache =
      <String, ({List<Candle> candles, DateTime fetchedAt})>{};
  static const Duration _hourlyTtl = Duration(hours: 6);

  /// Sector index candles for context, fetched at most once per six hours.
  final Map<String, ({List<Candle> candles, DateTime fetchedAt})> _sectorCache =
      <String, ({List<Candle> candles, DateTime fetchedAt})>{};

  /// Candles for [stock], from cache when fresh, otherwise from FYERS.
  ///
  /// Every series also refreshes a compact chart copy, so the detail chart can
  /// be drawn later for an already-scored stock without another API call.
  Future<({List<Candle> candles, bool fromCache, DateTime? fetchedAt})>
      candlesFor(
    Stock stock, {
    bool forceRefresh = false,
  }) async {
    final ({List<Candle> candles, bool fromCache, DateTime? fetchedAt}) data =
        await _loadCandles(stock, forceRefresh: forceRefresh);
    if (data.candles.isNotEmpty) {
      await _storage.saveChartSeries(stock.ticker, data.candles);
    }
    return data;
  }

  /// Completed hourly candles for [stock], cached in memory for six hours.
  ///
  /// Only symbols that already passed the daily filters reach this call, so a
  /// scan pays for 1H data on a few names, not on the whole universe.
  Future<List<Candle>> hourlyFor(
    Stock stock, {
    bool forceRefresh = false,
  }) async {
    final ({List<Candle> candles, DateTime fetchedAt})? cached =
        _hourlyCache[stock.ticker];
    final bool fresh = cached != null &&
        DateTime.now().difference(cached.fetchedAt) < _hourlyTtl &&
        cached.candles.isNotEmpty;
    if (fresh && !forceRefresh) return cached.candles;
    try {
      final DateTime to = DateTime.now();
      final DateTime from =
          to.subtract(const Duration(days: AppConfig.hourlyHistoryDays));
      final List<Candle> candles =
          await _api.fetchHourlyCandles(stock.ticker, from: from, to: to);
      if (candles.isNotEmpty) {
        _hourlyCache[stock.ticker] = (candles: candles, fetchedAt: DateTime.now());
      }
      return candles;
    } on FyersApiException {
      if (cached != null && cached.candles.isNotEmpty) return cached.candles;
      rethrow;
    }
  }

  /// 20-session relative strength of each sector index versus Nifty.
  ///
  /// Context only by default; the score engine can make it a filter. The ten
  /// index histories are cached in memory for six hours.
  Future<Map<String, double>> fetchSectorStrength(
    List<Candle> benchmark, {
    bool forceRefresh = false,
  }) async {
    final Map<String, double> strength = <String, double>{};
    if (benchmark.isEmpty) return strength;
    for (final MarketIndex index in MarketIndex.sectors) {
      try {
        final ({List<Candle> candles, DateTime fetchedAt})? cached =
            _sectorCache[index.ticker];
        final bool fresh = cached != null &&
            DateTime.now().difference(cached.fetchedAt) < _cacheTtl &&
            cached.candles.isNotEmpty;
        List<Candle> candles;
        if (fresh && !forceRefresh) {
          candles = cached.candles;
        } else {
          final DateTime to = DateTime.now();
          final DateTime from = to.subtract(const Duration(days: 150));
          candles = await _api.fetchDailyCandles(index.ticker, from: from, to: to);
          if (candles.isNotEmpty) {
            _sectorCache[index.ticker] =
                (candles: candles, fetchedAt: DateTime.now());
          } else if (cached != null) {
            candles = cached.candles;
          }
        }
        final double? value = MarketContext.sectorStrength(
          sectorCandles: candles,
          benchmarkCandles: benchmark,
        );
        if (value != null) strength[index.ticker] = value;
      } on FyersApiException catch (error) {
        if (error.authExpired) rethrow;
        // Sector context is optional; a missing index must not stop the scan.
      }
    }
    return strength;
  }

  Future<({List<Candle> candles, bool fromCache, DateTime? fetchedAt})>
      _loadCandles(
    Stock stock, {
    required bool forceRefresh,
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
      final DateTime from =
          to.subtract(const Duration(days: AppConfig.historyDays));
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

  /// Latest quotes for [tickers] in batched requests.
  ///
  /// Used by the sector lists, whose symbols are not part of the data-socket
  /// subscription.
  Future<Map<String, StockQuote>> fetchQuotes(List<String> tickers) =>
      _api.fetchQuotes(tickers);

  /// Latest values for [indices] (by default the three headline indices).
  ///
  /// One quotes request covers all of them; quotes are not cached because the
  /// dashboard refreshes them while the market is open.
  Future<List<MarketIndex>> fetchIndexQuotes({
    List<MarketIndex> indices = MarketIndex.defaults,
  }) async {
    final Map<String, StockQuote> quotes = await _api.fetchQuotes(
      indices.map((MarketIndex i) => i.ticker).toList(),
    );
    return indices.map((MarketIndex index) {
      final StockQuote? quote = quotes[index.ticker];
      return quote == null ? index : index.withQuote(quote);
    }).toList();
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
    final String candidate = cleaned.contains(':') ? cleaned : 'NSE:$cleaned';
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

  /// Searches the FYERS symbol master (NSE cash symbols only).
  ///
  /// Uses the cached master and downloads it from FYERS when the cache is
  /// empty, so the search needs a network connection at most once per day.
  Future<List<Stock>> searchSymbols(String rawQuery, {int limit = 25}) async {
    final String query = rawQuery.trim().toUpperCase();
    if (query.isEmpty) return <Stock>[];

    Map<String, String> names = _storage.loadSymbolMaster();
    if (names.isEmpty) {
      try {
        names = await _api.fetchSymbolMaster();
        await _storage.saveSymbolMaster(names);
      } on FyersApiException {
        return <Stock>[];
      }
    }

    final List<Stock> prefix = <Stock>[];
    final List<Stock> contains = <Stock>[];
    for (final MapEntry<String, String> entry in names.entries) {
      final String ticker = entry.key;
      if (!ticker.startsWith('NSE:') || !ticker.endsWith('-EQ')) continue;
      final String symbol =
          ticker.substring('NSE:'.length, ticker.length - '-EQ'.length);
      final String name = entry.value.toUpperCase();
      if (symbol.startsWith(query)) {
        prefix.add(Stock(ticker: ticker, name: entry.value));
      } else if (symbol.contains(query) || name.contains(query)) {
        contains.add(Stock(ticker: ticker, name: entry.value));
      }
    }
    prefix
        .sort((Stock a, Stock b) => a.displaySymbol.compareTo(b.displaySymbol));
    contains
        .sort((Stock a, Stock b) => a.displaySymbol.compareTo(b.displaySymbol));
    return <Stock>[...prefix, ...contains].take(limit).toList();
  }

  /// The automatic universe: the most liquid NSE cash symbols.
  ///
  /// All `-EQ` symbols are ranked by today's traded volume using batched quote
  /// requests, then only the top [limit] are deep-scanned. A daily-history scan
  /// costs one paced request per symbol, so scanning all ~1,900 NSE names would
  /// take hours; the liquid subset finds real candidates in minutes.
  Future<List<Stock>> marketSymbols({int limit = 120}) async {
    final List<Stock> all = await _allCashSymbols();
    if (all.isEmpty) return all;

    Map<String, StockQuote> quotes;
    try {
      quotes = await _api
          .fetchQuotes(all.map((Stock s) => s.ticker).toList(growable: false));
    } on FyersApiException {
      // No ranking available: stay bounded rather than scanning every symbol.
      return all.take(limit).toList();
    }

    // Rank by today's traded value as a fast liquidity pre-filter. The scan
    // then applies the 20-session average traded value and volume check, so a
    // single unusually busy day cannot put a thin stock into the universe.
    double tradedValue(Stock s) {
      final StockQuote? quote = quotes[s.ticker];
      return quote == null ? 0 : quote.lastPrice * quote.volume;
    }

    final List<Stock> ranked = all
        .where((Stock s) => tradedValue(s) > 0)
        .toList()
      ..sort((Stock a, Stock b) => tradedValue(b).compareTo(tradedValue(a)));
    if (ranked.isEmpty) return all.take(limit).toList();
    return ranked.take(limit).toList();
  }

  /// Every NSE cash (`-EQ`) symbol in the FYERS master, ETFs excluded.
  Future<List<Stock>> _allCashSymbols() async {
    Map<String, String> names = _storage.loadSymbolMaster();
    if (names.isEmpty) {
      names = await _api.fetchSymbolMaster();
      await _storage.saveSymbolMaster(names);
    }
    final List<Stock> symbols = <Stock>[];
    for (final MapEntry<String, String> entry in names.entries) {
      final String ticker = entry.key;
      if (!ticker.startsWith('NSE:') || !ticker.endsWith('-EQ')) continue;
      if (entry.value.toUpperCase().contains('ETF')) continue;
      symbols.add(Stock(ticker: ticker, name: entry.value));
    }
    symbols
        .sort((Stock a, Stock b) => a.displaySymbol.compareTo(b.displaySymbol));
    return symbols;
  }

  /// Scores a batch of symbols, sharing one quote request, one benchmark and
  /// one 1H confirmation pass.
  ///
  /// Returns per-symbol errors so a failing name is reported instead of being
  /// dropped silently.
  Future<
      ({
        List<ScanResult> results,
        String trendLabel,
        DateTime? benchmarkSession,
        Map<String, String> errors
      })> scoreStocks(
    List<Stock> stocks, {
    required ScannerSettings settings,
    bool forceRefresh = false,
  }) async {
    if (stocks.isEmpty) {
      return (
        results: const <ScanResult>[],
        trendLabel: '',
        benchmarkSession: null,
        errors: const <String, String>{}
      );
    }
    final List<Candle> benchmark =
        await _candlesForBenchmark(forceRefresh: forceRefresh);
    final (String trendLabel, DateTime? benchmarkSession) =
        _marketTrend(benchmark, settings);

    Map<String, double> sectorStrength = <String, double>{};
    if (settings.sectorContextEnabled) {
      try {
        sectorStrength = await fetchSectorStrength(
          benchmark,
          forceRefresh: forceRefresh,
        );
      } catch (_) {
        sectorStrength = <String, double>{};
      }
    }

    Map<String, StockQuote> quotes = <String, StockQuote>{};
    try {
      quotes = await refreshQuotes(
          stocks.map((Stock s) => s.ticker).toList(growable: false));
    } on FyersApiException {
      quotes = <String, StockQuote>{}; // scores still work without quotes
    }

    final List<ScanResult> results = <ScanResult>[];
    final Map<String, Stock> byTicker = <String, Stock>{
      for (final Stock stock in stocks) stock.ticker: stock,
    };
    final Map<String, String> errors = <String, String>{};

    for (final Stock stock in stocks) {
      await _pace();
      try {
        final ({
          List<Candle> candles,
          bool fromCache,
          DateTime? fetchedAt
        }) data = await candlesFor(stock, forceRefresh: forceRefresh);
        final String? stockSector = sectorOfTicker(stock.ticker);
        results.add(_scanner.scan(
          stock: stock,
          candles: data.candles,
          benchmarkCandles: benchmark,
          settings: settings,
          quote: quotes[stock.ticker],
          sector:
              stockSector == null ? null : sectorName(stockSector),
          sectorStrength:
              stockSector == null ? null : sectorStrength[stockSector],
          now: DateTime.now(),
        ));
      } on FyersApiException catch (error) {
        if (error.authExpired) rethrow;
        errors[stock.ticker] = error.message;
      } catch (error) {
        errors[stock.ticker] = 'Unexpected error: $error';
      }
    }

    // ---- 1H confirmation pass --------------------------------------------
    // Only names that cleared every daily filter and the weak-score floor are
    // worth one extra hourly request.
    if (settings.hourlyConfirmationEnabled) {
      for (int i = 0; i < results.length; i++) {
        final ScanResult result = results[i];
        if (!result.passesFilters ||
            result.score < settings.minScoreWeak ||
            result.status != ScanStatus.watchlist) {
          continue;
        }
        final Stock? stock = byTicker[result.stock.ticker];
        if (stock == null) continue;
        try {
          await _pace();
          final List<Candle> hourly = await hourlyFor(stock);
          if (hourly.isEmpty) {
            // The scan still runs, so the result carries a clear warning and
            // the card keeps showing the check as pending.
            errors[stock.ticker] =
                'No hourly candles returned for the 1H confirmation.';
          }
          final ({
            List<Candle> candles,
            bool fromCache,
            DateTime? fetchedAt
          }) daily = await candlesFor(stock);
          final String? stockSector = sectorOfTicker(stock.ticker);
          results[i] = _scanner.scan(
            stock: stock,
            candles: daily.candles,
            benchmarkCandles: benchmark,
            settings: settings,
            quote: quotes[stock.ticker],
            hourlyCandles: hourly,
            sector: stockSector == null ? null : sectorName(stockSector),
            sectorStrength:
                stockSector == null ? null : sectorStrength[stockSector],
            now: DateTime.now(),
          );
        } on FyersApiException catch (error) {
          if (error.authExpired) rethrow;
          errors[result.stock.ticker] = '1H confirmation failed: ${error.message}';
        } catch (error) {
          errors[result.stock.ticker] = '1H confirmation failed: $error';
        }
      }
    }

    return (
      results: results,
      trendLabel: trendLabel,
      benchmarkSession: benchmarkSession,
      errors: errors,
    );
  }

  /// Scores a single symbol, fetching only the data it needs.
  ///
  /// Used right after a symbol is added to the watchlist so its row shows a
  /// price and a score without waiting for the next full scan.
  Future<ScanResult> scoreStock(
    Stock stock, {
    required ScannerSettings settings,
    bool forceRefresh = false,
  }) async {
    final List<Candle> benchmark =
        await _candlesForBenchmark(forceRefresh: forceRefresh);
    await _pace();
    final ({List<Candle> candles, bool fromCache, DateTime? fetchedAt}) data =
        await candlesFor(stock, forceRefresh: forceRefresh);

    StockQuote? quote;
    try {
      final Map<String, StockQuote> quotes =
          await refreshQuotes(<String>[stock.ticker]);
      quote = quotes[stock.ticker];
    } on FyersApiException {
      quote = null; // the score is still useful without a live quote
    }

    final ScanResult daily = _scanner.scan(
      stock: stock,
      candles: data.candles,
      benchmarkCandles: benchmark,
      settings: settings,
      quote: quote,
      now: DateTime.now(),
    );
    if (!settings.hourlyConfirmationEnabled ||
        daily.status != ScanStatus.watchlist ||
        !daily.passesFilters) {
      return daily;
    }
    try {
      await _pace();
      final List<Candle> hourly =
          await hourlyFor(stock, forceRefresh: forceRefresh);
      if (hourly.isEmpty) return daily;
      return _scanner.scan(
        stock: stock,
        candles: data.candles,
        benchmarkCandles: benchmark,
        settings: settings,
        quote: quote,
        hourlyCandles: hourly,
        now: DateTime.now(),
      );
    } on FyersApiException {
      return daily;
    }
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


  Future<List<Candle>> _candlesForBenchmark(
      {required bool forceRefresh}) async {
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
