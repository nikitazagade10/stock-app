import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import '../config/app_config.dart';
import '../models/candle.dart';
import '../models/market_index.dart';
import '../models/scan_result.dart';
import '../models/scanner_settings.dart';
import '../models/stock.dart';
import '../repositories/market_data_repository.dart';
import '../repositories/watchlist_repository.dart';
import '../services/credential_store.dart';
import '../services/deep_link_service.dart';
import '../services/fyers_auth_service.dart';
import '../services/fyers_data_socket.dart';
import '../services/fyers_market_data_service.dart';
import '../services/local_storage_service.dart';
import '../services/token_store.dart';

/// Single source of truth for the four screens (simple `ChangeNotifier` state).
class AppState extends ChangeNotifier {
  AppState({
    required LocalStorageService storage,
    required FyersAuthService auth,
    required MarketDataRepository repository,
    required WatchlistRepository watchlist,
    required CredentialStore credentials,
  })  : _storage = storage,
        _auth = auth,
        _repository = repository,
        _watchlistRepository = watchlist,
        _credentials = credentials;

  final LocalStorageService _storage;
  final FyersAuthService _auth;
  final MarketDataRepository _repository;
  final WatchlistRepository _watchlistRepository;
  final CredentialStore _credentials;

  ScannerSettings _settings = const ScannerSettings();
  List<Stock> _watchlist = <Stock>[];
  ScanRun? _lastScan;
  bool _isScanning = false;
  bool _isLoadingQuotes = false;
  double _scanProgress = 0;
  String? _scanStage;
  String? _connectionMessage;
  bool _connected = false;
  String? _lastError;
  bool _initialised = false;

  List<MarketIndex> _indices = MarketIndex.defaults;
  List<MarketIndex> _sectors = MarketIndex.sectors;
  DateTime? _indicesFetchedAt;
  String? _indicesError;
  bool _indicesLoading = false;
  Timer? _indexTimer;
  Timer? _indexNotifyTimer;
  FyersDataSocket? _indexSocket;
  DateTime? _lastIndexTickAt;

  /// Prices pushed by the data socket, keyed by FYERS symbol.
  final Map<String, StockQuote> _liveQuotes = <String, StockQuote>{};
  final Map<String, DateTime> _quotesFetchedAt = <String, DateTime>{};
  List<String> _liveSymbols = <String>[];

  /// FYERS Standard plan streams at most 100 symbols per user.
  static const int _liveSymbolLimit = 100;

  String? _pendingAuthState;
  bool _awaitingCallback = false;
  bool _exchangeInFlight = false;
  String? _lastExchangedCode;
  String? _loginNotice;

  ScannerSettings get settings => _settings;

  /// System / light / dark, chosen in Settings and saved with the settings.
  ThemeMode get themeMode => switch (_settings.themeMode) {
        ScannerSettings.themeLight => ThemeMode.light,
        ScannerSettings.themeDark => ThemeMode.dark,
        _ => ThemeMode.system,
      };

  Future<void> setThemeMode(String mode) async {
    if (!ScannerSettings.themeModes.contains(mode) ||
        mode == _settings.themeMode) {
      return;
    }
    await updateSettings(_settings.copyWith(themeMode: mode));
  }
  List<Stock> get watchlist => List<Stock>.unmodifiable(_watchlist);
  ScanRun? get lastScan => _lastScan;
  bool get isScanning => _isScanning;
  bool get isLoadingQuotes => _isLoadingQuotes;
  double get scanProgress => _scanProgress;
  String? get scanStage => _scanStage;
  String? get connectionMessage => _connectionMessage;
  bool get isConnected => _connected;
  bool get isInitialised => _initialised;
  String? get lastError => _lastError;
  AuthMethod get authMethod => _auth.method;

  /// True between opening the FYERS login page and receiving the callback.
  bool get awaitingFyersReturn => _awaitingCallback;

  /// One-shot message for a snack bar (set by the deep-link handler).
  String? get loginNotice => _loginNotice;

  /// Nifty 50, Bank Nifty and Sensex with their latest quote.
  List<MarketIndex> get marketIndices => _indices;

  /// NSE sectoral indices with today's move.
  List<MarketIndex> get sectorIndices => _sectors;

  /// When the index values on screen were last fetched.
  DateTime? get indicesFetchedAt => _indicesFetchedAt;

  bool get isLoadingIndices => _indicesLoading;

  /// Last failure while loading the index values, if any.
  String? get indicesError => _indicesError;

  /// True during NSE cash hours (09:15-15:30 IST, Monday to Friday).
  bool get isMarketOpenNow => _isMarketOpen(DateTime.now());

  /// Latest streamed quote for [ticker], or null when nothing is streaming.
  StockQuote? liveQuoteFor(String ticker) => _liveQuotes[ticker];

  /// How many symbols the data socket is subscribed to.
  int get liveSymbolCount => _liveSymbols.length;

  /// True while the FYERS data socket is pushing index prices (a tick in the
  /// last 45 seconds). REST quotes cover the dashboard when this is false.
  bool get isIndexStreamLive {
    final DateTime? last = _lastIndexTickAt;
    return last != null &&
        DateTime.now().difference(last) < const Duration(seconds: 45);
  }

  List<ScanResult> get buyCandidates => _lastScan?.buys ?? const <ScanResult>[];
  List<ScanResult> get sellCandidates => _lastScan?.sells ?? const <ScanResult>[];
  List<ScanResult> get nearMisses => _lastScan?.nearMisses ?? const <ScanResult>[];

  Future<void> init() async {
    _settings = _storage.loadSettings();
    _watchlist = _watchlistRepository.load();
    _pendingAuthState = _storage.loadPendingAuthState();
    try {
      _connected = await _auth.storedToken() != null;
    } catch (_) {
      _connected = false;
    }
    final ({String label, DateTime savedAt})? cachedStatus =
        _storage.loadMarketStatusLabel();
    if (!_connected) {
      _connectionMessage = _auth.method == AuthMethod.unavailable
          ? 'FYERS app id is not configured in this build.'
          : 'Not connected. Connect in Settings.';
    } else {
      _connectionMessage = cachedStatus == null
          ? 'Access token loaded. Run a scan to fetch data.'
          : 'Access token loaded. Last known market status: ${cachedStatus.label}.';
    }
    // Restore the previous scan so the lists are not empty after a restart.
    final ScanRun? storedScan = ScanRun.decode(_storage.loadLastScanJson());
    if (storedScan != null) _lastScan = storedScan;
    _initialised = true;
    notifyListeners();
    _startIndexUpdates();
    // One automatic market scan per day. After that only a manual refresh
    // runs, so the stored results are not replaced while they are in use.
    if (_connected && _storage.loadScanDay() != _dayKey(DateTime.now())) {
      unawaited(_autoScanForToday());
    }
  }

  /// Runs the daily automatic scan, recording the day first so an interrupted
  /// run does not scan again on the next launch.
  Future<void> _autoScanForToday() async {
    await _storage.saveScanDay(_dayKey(DateTime.now()));
    await refreshScan();
  }

  String _dayKey(DateTime time) => '${time.year}-'
      '${time.month.toString().padLeft(2, '0')}-'
      '${time.day.toString().padLeft(2, '0')}';

  /// Saves the FYERS app id and Secret ID typed in Settings.
  ///
  /// Returns null on success, or a message to show the user.
  Future<String?> saveFyersCredentials({
    required String clientId,
    required String secret,
  }) async {
    final List<String> errors = CredentialStore.validate(
      clientId: clientId,
      secret: secret,
    );
    if (errors.isNotEmpty) return errors.first;

    try {
      await _credentials.save(clientId: clientId, secret: secret);
    } catch (error) {
      return 'Could not save the credentials on this device: $error';
    }

    // A token issued for the old app id is no longer usable.
    TokenStore.expectedClientId = AppConfig.fyersClientId;
    _lastExchangedCode = null;
    try {
      _connected = await _auth.storedToken() != null;
    } catch (_) {
      _connected = false;
    }
    _lastError = null;
    _connectionMessage = _connected
        ? 'Credentials saved. The saved token is still valid.'
        : 'Credentials saved. Connect FYERS to get an access token.';
    notifyListeners();
    return null;
  }

  /// Removes credentials saved in Settings and falls back to the build defines.
  Future<void> clearFyersCredentials() async {
    try {
      await _credentials.clear();
    } catch (_) {
      // Nothing stored, or no keystore: fall through to the build values.
    }
    TokenStore.expectedClientId = AppConfig.fyersClientId;
    _lastExchangedCode = null;
    try {
      _connected = await _auth.storedToken() != null;
    } catch (_) {
      _connected = false;
    }
    _connectionMessage = AppConfig.hasClientId
        ? 'Secret ID removed. Using the configuration built into the app.'
        : 'Secret ID removed. This build has no FYERS app id.';
    notifyListeners();
  }

  Future<void> updateSettings(ScannerSettings next) async {
    _settings = next;
    await _storage.saveSettings(next);
    notifyListeners();
  }

  Future<void> restoreDefaultSettings() async {
    await updateSettings(const ScannerSettings());
  }

  /// Starts the FYERS login and returns the URL to open in a browser.
  ///
  /// The OAuth `state` is persisted so the callback can still be verified when
  /// the operating system restarted the app to deliver the deep link.
  Future<String> beginLogin() async {
    final String state = FyersAuthService.newState();
    _pendingAuthState = state;
    await _storage.savePendingAuthState(state);
    _awaitingCallback = true;
    _lastError = null;
    notifyListeners();
    try {
      return _auth.buildLoginUrl(state: state);
    } catch (error) {
      _awaitingCallback = false;
      _lastError = error.toString();
      _pendingAuthState = null;
      await _storage.clearPendingAuthState();
      notifyListeners();
      rethrow;
    }
  }

  /// Abandons a login that was never completed.
  Future<void> cancelLogin() async {
    _awaitingCallback = false;
    _pendingAuthState = null;
    await _storage.clearPendingAuthState();
    notifyListeners();
  }

  /// Handles a link that opened the app. Returns false for unrelated links.
  Future<bool> handleDeepLink(Uri uri) async {
    final AuthCallback? callback = AuthCallback.tryParse(uri);
    if (callback == null) return false;

    _awaitingCallback = false;
    if (callback.error != null) {
      return _failLogin('FYERS login failed: ${callback.error}');
    }
    final String? code = callback.code;
    if (code == null || code.isEmpty) {
      return _failLogin(
          'The FYERS redirect did not include an auth code. Check the registered redirect URL.');
    }
    return _exchangeAuthCode(code: code, returnedState: callback.state);
  }

  /// Completes the login with a redirect URL or bare auth code the user pasted
  /// (manual fallback when a browser cannot hand the link back to the app).
  Future<bool> completeLogin(String pastedValue) async {
    try {
      final ({String code, String? state}) parsed =
          FyersAuthService.parseRedirect(pastedValue);
      return await _exchangeAuthCode(
        code: parsed.code,
        returnedState: parsed.state,
      );
    } catch (error) {
      return _failLogin(error.toString());
    }
  }

  Future<bool> _exchangeAuthCode({
    required String code,
    String? returnedState,
  }) async {
    if (_exchangeInFlight) return false;
    if (code == _lastExchangedCode && _connected) return true;
    _exchangeInFlight = true;
    try {
      final String? expectedState =
          _pendingAuthState ?? _storage.loadPendingAuthState();
      await _auth.exchangeCode(
        authCode: code,
        returnedState: returnedState,
        expectedState: expectedState,
      );
      _lastExchangedCode = code;
      _connected = true;
      _lastError = null;
      _pendingAuthState = null;
      await _storage.clearPendingAuthState();
      _awaitingCallback = false;
      _connectionMessage = 'Connected to FYERS. Run a scan to fetch data.';
      _loginNotice = 'Connected to FYERS.';
      notifyListeners();
      // Streaming can start as soon as a token exists.
      _syncLiveSubscription();
      unawaited(refreshIndices());
      return true;
    } catch (error) {
      return _failLogin(error.toString());
    } finally {
      _exchangeInFlight = false;
    }
  }

  bool _failLogin(String message) {
    _lastError = message;
    _connectionMessage = 'Connection failed.';
    _loginNotice = message;
    _awaitingCallback = false;
    notifyListeners();
    return false;
  }

  void consumeLoginNotice() {
    if (_loginNotice == null) return;
    _loginNotice = null;
    notifyListeners();
  }

  Future<void> signOut() async {
    await _indexSocket?.dispose();
    _indexSocket = null;
    _lastIndexTickAt = null;
    await _auth.signOut();
    await _storage.clearPendingAuthState();
    _pendingAuthState = null;
    _lastExchangedCode = null;
    _connected = false;
    _connectionMessage = 'Signed out.';
    _lastScan = null;
    await _storage.clearLastScan();
    notifyListeners();
  }

  /// Scores every NSE cash symbol, in batches.
  ///
  /// The app finds candidates itself instead of relying on a hand-typed list;
  /// each batch is merged immediately so Buy & Sell fills in as the scan runs.
  /// [force] refetches each symbol's daily candles instead of reusing the
  /// 6-hour cache, so a rescan always scores fresh data for every stock.
  Future<void> refreshScan({bool force = true}) async {
    if (_isScanning) return;
    if (!_connected) {
      _lastError =
          'Not connected to FYERS. Connect in Settings first.';
      notifyListeners();
      return;
    }
    _isScanning = true;
    _scanProgress = 0;
    _scanStage = 'Loading the FYERS symbol list…';
    _lastError = null;
    notifyListeners();

    try {
      final List<Stock> symbols = await _repository.marketSymbols();
      if (symbols.isEmpty) {
        _lastError = 'The FYERS symbol list could not be loaded.';
        return;
      }

      MarketStatus? marketStatus;
      try {
        marketStatus = await _repository.fetchMarketStatus();
      } on FyersApiException {
        marketStatus = null;
      }

      // Start empty: a fresh scan replaces the stored results completely
      // instead of merging yesterday's stocks into today's lists.
      final Map<String, ScanResult> merged = <String, ScanResult>{};
      final DateTime startedAt = DateTime.now();
      const int batchSize = 20;
      int scored = 0;

      for (int start = 0; start < symbols.length; start += batchSize) {
        final int end = start + batchSize < symbols.length
            ? start + batchSize
            : symbols.length;
        final ({
          List<ScanResult> results,
          String trendLabel,
          DateTime? benchmarkSession
        }) batch = await _repository.scoreStocks(
          symbols.sublist(start, end),
          settings: _settings,
          forceRefresh: force,
        );
        for (final ScanResult result in batch.results) {
          merged[result.stock.ticker] = result;
        }
        scored += end - start;
        _scanProgress = scored / symbols.length;
        _scanStage = 'Scoring $scored of ${symbols.length} symbols…';
        _lastScan = _buildRun(
            merged, startedAt, marketStatus, batch.trendLabel,
            batch.benchmarkSession);
        // Checkpoint periodically so a long scan survives an app restart.
        if (scored % (batchSize * 10) == 0) {
          await _storage.saveLastScanJson(_lastScan!.encode());
        }
        notifyListeners();
      }

      _connected = true;
      await _storage.saveLastScanJson(_lastScan!.encode());
      await _storage.saveScanDay(_dayKey(DateTime.now()));
      final String status = marketStatus?.label ?? 'status unavailable';
      _connectionMessage = 'Market scan finished ${_clock(DateTime.now())} · '
          '${merged.length} symbols scored · $status';
    } on FyersApiException catch (error) {
      if (error.authExpired) {
        _connected = false;
        _connectionMessage = 'Access token expired. Connect again in Settings.';
      } else {
        _connectionMessage = 'Data request failed.';
      }
      _lastError = error.message;
    } catch (error) {
      _connectionMessage = 'Scan failed.';
      _lastError = error.toString();
    } finally {
      _isScanning = false;
      _scanStage = null;
      // The scan produced a new universe worth streaming.
      _syncLiveSubscription();
      notifyListeners();
    }
  }

  /// Builds the run shown in the UI from the merged per-symbol results.
  ScanRun _buildRun(
    Map<String, ScanResult> merged,
    DateTime startedAt,
    MarketStatus? marketStatus,
    String trendLabel,
    DateTime? benchmarkSession,
  ) {
    final List<ScanResult> results = merged.values.toList()
      ..sort((ScanResult a, ScanResult b) {
        if (a.isStrong != b.isStrong) return a.isStrong ? -1 : 1;
        return b.score.compareTo(a.score);
      });
    final DateTime now = DateTime.now();
    return ScanRun(
      results: results,
      errors: _lastScan?.errors ?? const <String, String>{},
      startedAt: startedAt,
      finishedAt: now,
      marketTrendLabel: trendLabel.isEmpty
          ? (_lastScan?.marketTrendLabel ?? '')
          : trendLabel,
      benchmarkLastSession: benchmarkSession ?? _lastScan?.benchmarkLastSession,
      quotesFetchedAt: now,
      marketStatus: marketStatus ?? _lastScan?.marketStatus,
    );
  }

  /// Refreshes only the quotes shown on the dashboard and watchlist.
  Future<void> refreshQuotes() async {
    if (_isLoadingQuotes || !_connected) return;
    final List<String> tickers = <String>{
      ..._settings.universe,
      ..._watchlist.map((Stock s) => s.ticker),
    }.toList();
    if (tickers.isEmpty) return;
    _isLoadingQuotes = true;
    notifyListeners();
    try {
      final Map<String, StockQuote> quotes = await _repository.refreshQuotes(tickers);
      final ScanRun? run = _lastScan;
      if (run != null && quotes.isNotEmpty) {
        _lastScan = ScanRun(
          results: run.results
              .map((ScanResult result) => quotes.containsKey(result.stock.ticker)
                  ? _replaceQuote(result, quotes[result.stock.ticker]!)
                  : result)
              .toList(),
          errors: run.errors,
          startedAt: run.startedAt,
          finishedAt: run.finishedAt,
          marketTrendLabel: run.marketTrendLabel,
          benchmarkLastSession: run.benchmarkLastSession,
          quotesFetchedAt: DateTime.now(),
          marketStatus: run.marketStatus,
        );
      }
      _lastError = null;
    } on FyersApiException catch (error) {
      _lastError = error.message;
      if (error.authExpired) _connected = false;
    } finally {
      _isLoadingQuotes = false;
      notifyListeners();
    }
  }

  ScanResult _replaceQuote(ScanResult result, StockQuote quote) => ScanResult(
        stock: result.stock,
        status: result.status,
        direction: result.direction,
        score: result.score,
        factors: result.factors,
        lastCandleDate: result.lastCandleDate,
        evaluatedAt: result.evaluatedAt,
        quote: quote,
        setup: result.setup,
        warnings: result.warnings,
        metrics: result.metrics,
      );

  /// Symbol search backed by the FYERS symbol master.
  Future<List<Stock>> searchSymbols(String query) async {
    try {
      return await _repository.searchSymbols(query);
    } catch (_) {
      return <Stock>[];
    }
  }

  Future<String?> addToWatchlist(String rawTicker) async {
    try {
      final Stock stock = await _repository.resolveStock(rawTicker);
      _watchlist = await _watchlistRepository.add(stock);
      _lastError = null;
      _syncLiveSubscription();
      notifyListeners();
      // Score the new symbol straight away so its row is not blank.
      unawaited(_scoreAddedStock(stock));
      return null;
    } catch (error) {
      _lastError = error.toString();
      notifyListeners();
      return _lastError;
    }
  }

  /// Scores a freshly added symbol and folds it into the last scan run.
  Future<void> _scoreAddedStock(Stock stock) async {
    try {
      final ScanResult result =
          await _repository.scoreStock(stock, settings: _settings);
      final ScanRun? previous = _lastScan;
      final List<ScanResult> results = <ScanResult>[
        ...(previous?.results ?? const <ScanResult>[])
            .where((ScanResult r) => r.stock.ticker != stock.ticker),
        result,
      ]..sort((ScanResult a, ScanResult b) => b.score.compareTo(a.score));
      final Map<String, String> errors =
          Map<String, String>.of(previous?.errors ?? <String, String>{})
            ..remove(stock.ticker);
      final DateTime now = DateTime.now();
      _lastScan = ScanRun(
        results: results,
        errors: errors,
        startedAt: previous?.startedAt ?? now,
        finishedAt: previous?.finishedAt ?? now,
        marketTrendLabel: previous?.marketTrendLabel ?? '',
        benchmarkLastSession: previous?.benchmarkLastSession,
        quotesFetchedAt: now,
        marketStatus: previous?.marketStatus,
      );
      await _storage.saveLastScanJson(_lastScan!.encode());
      notifyListeners();
    } catch (_) {
      // Best effort: the symbol is already on the watchlist and the next full
      // scan will pick it up.
    }
  }

  Future<void> removeFromWatchlist(String ticker) async {
    _watchlist = await _watchlistRepository.remove(ticker);
    _liveQuotes.remove(ticker);
    _syncLiveSubscription();
    notifyListeners();
  }

  Future<void> clearCaches() async {
    await _storage.clearCaches();
    _lastScan = null;
    _connectionMessage = 'Cached candles, quotes and scan results cleared.';
    notifyListeners();
  }

  ScanResult? resultForTicker(String ticker) => _lastScan?.resultFor(ticker);

  /// Pulls quotes for symbols the data socket does not stream (sector lists)
  /// and caches them in the live map, so cards and the detail screen reuse them.
  Future<void> ensureQuotes(
    List<String> tickers, {
    bool force = false,
    Duration maxAge = const Duration(seconds: 45),
  }) async {
    if (tickers.isEmpty) return;
    final DateTime now = DateTime.now();
    final List<String> missing = tickers.where((String ticker) {
      if (force) return true;
      final DateTime? at = _quotesFetchedAt[ticker];
      return _liveQuotes[ticker] == null ||
          at == null ||
          now.difference(at) > maxAge;
    }).toList(growable: false);
    if (missing.isEmpty) return;
    try {
      final Map<String, StockQuote> quotes = await _repository.fetchQuotes(missing);
      if (quotes.isEmpty) return;
      final DateTime fetchedAt = DateTime.now();
      _liveQuotes.addAll(quotes);
      for (final String ticker in quotes.keys) {
        _quotesFetchedAt[ticker] = fetchedAt;
      }
      notifyListeners();
    } on FyersApiException {
      // Offline or rate-limited: the list falls back to scan-time data.
    }
  }

  /// Cached daily candles for the detail chart. Never triggers an API call:
  /// the chart copy saved while scoring is used first, then the candle cache.
  List<Candle> chartCandlesFor(String ticker) {
    final List<Candle>? chart = _storage.loadChartSeries(ticker);
    if (chart != null && chart.isNotEmpty) return chart;
    return _storage.loadCandles(ticker)?.candles ?? const <Candle>[];
  }

  /// Keeps the dashboard index values live while the market is open.
  ///
  /// One fetch runs immediately (so the last close is visible outside market
  /// hours); the timer only hits the API during session hours.
  void _startIndexUpdates() {
    _indexTimer?.cancel();
    _syncLiveSubscription();
    unawaited(refreshIndices());
    _indexTimer = Timer.periodic(const Duration(seconds: 15), (Timer timer) {
      // The socket keeps the values live; REST only fills the gaps.
      if (isIndexStreamLive) return;
      // Outside market hours only the first successful load is repeated, so a
      // launch with a bad connection recovers without polling all evening.
      if (!_isMarketOpen(DateTime.now()) && _indicesFetchedAt != null) return;
      unawaited(refreshIndices());
    });
  }

  /// Symbols worth streaming: the indices, the watchlist, then the scanned
  /// universe in score order, capped at the plan's 100-symbol limit.
  List<String> _liveSymbolsDesired() {
    final List<String> ordered = <String>[
                ...MarketIndex.defaults.map((MarketIndex index) => index.ticker),
      ...MarketIndex.sectors.map((MarketIndex index) => index.ticker),
      ..._watchlist.map((Stock stock) => stock.ticker),
      ...?_lastScan?.results.map((ScanResult result) => result.stock.ticker),
    ];
    final List<String> unique = <String>[];
    final Set<String> seen = <String>{};
    for (final String symbol in ordered) {
      if (!seen.add(symbol)) continue;
      unique.add(symbol);
      if (unique.length >= _liveSymbolLimit) break;
    }
    return unique;
  }

  /// (Re)subscribes when the set of symbols worth streaming has changed.
  void _syncLiveSubscription() {
    final List<String> desired = _liveSymbolsDesired();
    if (_indexSocket != null && listEquals(desired, _liveSymbols)) return;
    _liveSymbols = desired;
    final FyersDataSocket? previous = _indexSocket;
    _indexSocket = FyersDataSocket(
      tokenProvider: _auth.storedToken,
      onTick: _applyLiveTick,
      onLog: (String message) => debugPrint('[FYERS socket] $message'),
    );
    if (previous != null) unawaited(previous.dispose());
    unawaited(_indexSocket!.connect(symbols: desired));
  }

  /// Applies one streamed index price. Rebuilds are throttled because the
  /// socket can push several ticks a second.
  void _applyLiveTick(LiveTick tick) {
    if (!tick.isIndex) {
      _liveQuotes[tick.symbol] = StockQuote(
        ticker: tick.symbol,
        lastPrice: tick.lastPrice,
        change: tick.change ?? 0,
        changePercent: tick.changePercent ?? 0,
        updatedAt: tick.receivedAt,
      );
      _scheduleNotify();
      return;
    }
    final bool isHeadline = _indices
        .any((MarketIndex index) => index.ticker == tick.symbol);
    final List<MarketIndex> source = isHeadline ? _indices : _sectors;
    final int at = source
        .indexWhere((MarketIndex index) => index.ticker == tick.symbol);
    if (at < 0) return;
    final MarketIndex current = source[at];
    final List<MarketIndex> next = List<MarketIndex>.of(source);
    next[at] = MarketIndex(
      ticker: current.ticker,
      name: current.name,
      lastPrice: tick.lastPrice,
      change: tick.change ?? current.change,
      changePercent: tick.changePercent ?? current.changePercent,
      updatedAt: tick.receivedAt,
    );
    if (isHeadline) {
      _indices = next;
    } else {
      _sectors = next;
    }
    _indicesFetchedAt ??= tick.receivedAt;
    _indicesError = null;
    _lastIndexTickAt = tick.receivedAt;
    _scheduleNotify();
  }

  void _scheduleNotify() {
    if (_indexNotifyTimer != null) return;
    _indexNotifyTimer = Timer(const Duration(milliseconds: 250), () {
      _indexNotifyTimer = null;
      notifyListeners();
    });
  }

  /// Fetches Nifty 50, Bank Nifty and Sensex from FYERS.
  Future<void> refreshIndices() async {
    if (_indicesLoading || !_connected) return;
    _indicesLoading = true;
    try {
      final List<MarketIndex> next = await _repository.fetchIndexQuotes(
        indices: <MarketIndex>[...MarketIndex.defaults, ...MarketIndex.sectors],
      );
      if (next.any((MarketIndex index) => index.hasQuote)) {
        final int headline = MarketIndex.defaults.length;
        _indices = next.sublist(0, headline);
        _sectors = next.sublist(headline);
        _indicesFetchedAt = DateTime.now();
        _indicesError = null;
        notifyListeners();
      }
    } on FyersApiException catch (error) {
      if (error.authExpired) {
        _connected = false;
        _connectionMessage = 'Access token expired. Connect again in Settings.';
      }
      // Index values are informational: keep the last good values on failure.
      _indicesError = error.message;
      notifyListeners();
    } catch (error) {
      // Same as above — a failed quote refresh must not disturb the app.
      _indicesError = error.toString();
      notifyListeners();
    } finally {
      _indicesLoading = false;
    }
  }

  static bool _isMarketOpen(DateTime now) {
    final DateTime ist = now.toUtc().add(const Duration(hours: 5, minutes: 30));
    if (ist.weekday == DateTime.saturday || ist.weekday == DateTime.sunday) {
      return false;
    }
    final int minutes = ist.hour * 60 + ist.minute;
    return minutes >= 9 * 60 + 15 && minutes <= 15 * 60 + 30;
  }

  @override
  void dispose() {
    _indexTimer?.cancel();
    _indexNotifyTimer?.cancel();
    unawaited(_indexSocket?.dispose());
    super.dispose();
  }

  bool get hasAppConfig => AppConfig.hasClientId;

  static String _clock(DateTime value) =>
      '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';
}
