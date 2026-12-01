import 'package:flutter/foundation.dart';

import '../config/app_config.dart';
import '../models/scan_result.dart';
import '../models/scanner_settings.dart';
import '../models/stock.dart';
import '../repositories/market_data_repository.dart';
import '../repositories/watchlist_repository.dart';
import '../services/credential_store.dart';
import '../services/deep_link_service.dart';
import '../services/fyers_auth_service.dart';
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

  String? _pendingAuthState;
  bool _awaitingCallback = false;
  bool _exchangeInFlight = false;
  String? _lastExchangedCode;
  String? _loginNotice;

  ScannerSettings get settings => _settings;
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
    _initialised = true;
    notifyListeners();
  }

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
    await _auth.signOut();
    await _storage.clearPendingAuthState();
    _pendingAuthState = null;
    _lastExchangedCode = null;
    _connected = false;
    _connectionMessage = 'Signed out.';
    _lastScan = null;
    notifyListeners();
  }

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
    _scanStage = 'Preparing scan…';
    _lastError = null;
    notifyListeners();

    try {
      final ScanRun run = await _repository.runScan(
        settings: _settings,
        extraStocks: _watchlist,
        forceRefresh: force,
        onProgress: (ScanProgress progress) {
          _scanProgress = progress.fraction;
          _scanStage = progress.currentSymbol == null
              ? 'Finishing…'
              : 'Scanning ${progress.currentSymbol} '
                  '(${progress.completed + 1}/${progress.total})';
          notifyListeners();
        },
      );
      _lastScan = run;
      _connected = true;
      final String status = run.marketStatus?.label ?? 'status unavailable';
      _connectionMessage =
          'Scan finished ${_clock(run.finishedAt)} · quotes ${run.quotesAgeLabel} · $status';
      if (run.errors.isNotEmpty) {
        _lastError = '${run.errors.length} symbol(s) could not be scanned.';
      }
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
      notifyListeners();
    }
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

  Future<String?> addToWatchlist(String rawTicker) async {
    try {
      final Stock stock = await _repository.resolveStock(rawTicker);
      _watchlist = await _watchlistRepository.add(stock);
      _lastError = null;
      notifyListeners();
      return null;
    } catch (error) {
      _lastError = error.toString();
      notifyListeners();
      return _lastError;
    }
  }

  Future<void> removeFromWatchlist(String ticker) async {
    _watchlist = await _watchlistRepository.remove(ticker);
    notifyListeners();
  }

  Future<void> clearCaches() async {
    await _storage.clearCaches();
    _connectionMessage = 'Cached candles and quotes cleared.';
    notifyListeners();
  }

  ScanResult? resultForTicker(String ticker) => _lastScan?.resultFor(ticker);

  bool get hasAppConfig => AppConfig.hasClientId;

  static String _clock(DateTime value) =>
      '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';
}
