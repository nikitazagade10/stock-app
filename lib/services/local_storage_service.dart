import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/candle.dart';
import '../models/scanner_settings.dart';
import '../models/stock.dart';

/// Cached daily candles for one symbol.
class CachedCandles {
  const CachedCandles({required this.candles, required this.fetchedAt});

  final List<Candle> candles;
  final DateTime fetchedAt;

  bool isFresh(Duration maxAge, DateTime now) =>
      now.difference(fetchedAt) < maxAge;
}

/// Local persistence: settings, watchlist and the candle/quote caches.
///
/// Everything is device-local for this release; nothing is uploaded.
class LocalStorageService {
  LocalStorageService(this._prefs);

  final SharedPreferences _prefs;

  static const String _settingsKey = 'scanner_settings';
  static const String _watchlistKey = 'watchlist';
  static const String _candlesPrefix = 'candles:';
  static const String _quotesKey = 'quotes_cache';
  static const String _symbolMasterKey = 'symbol_master';
  static const String _marketStatusKey = 'market_status';
  static const String _pendingAuthStateKey = 'fyers_pending_auth_state';

  static Future<LocalStorageService> create() async =>
      LocalStorageService(await SharedPreferences.getInstance());

  ScannerSettings loadSettings() =>
      ScannerSettings.decode(_prefs.getString(_settingsKey)) ??
      const ScannerSettings();

  Future<void> saveSettings(ScannerSettings settings) =>
      _prefs.setString(_settingsKey, settings.encode());

  List<Stock> loadWatchlist() {
    final String? raw = _prefs.getString(_watchlistKey);
    if (raw == null || raw.isEmpty) return <Stock>[];
    try {
      final dynamic decoded = jsonDecode(raw);
      if (decoded is! List) return <Stock>[];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(Stock.fromJson)
          .where((Stock stock) => stock.ticker.isNotEmpty)
          .toList();
    } catch (_) {
      return <Stock>[];
    }
  }

  Future<void> saveWatchlist(List<Stock> stocks) => _prefs.setString(
        _watchlistKey,
        jsonEncode(stocks.map((Stock s) => s.toJson()).toList()),
      );

  CachedCandles? loadCandles(String ticker) {
    final String? raw = _prefs.getString('$_candlesPrefix$ticker');
    if (raw == null || raw.isEmpty) return null;
    try {
      final dynamic decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final int? fetched = (decoded['fetchedAt'] as num?)?.toInt();
      final dynamic rows = decoded['candles'];
      if (fetched == null || rows is! List) return null;
      final List<Candle> candles = rows
          .whereType<Map<String, dynamic>>()
          .map(Candle.fromJson)
          .whereType<Candle>()
          .toList();
      return CachedCandles(
        candles: candles,
        fetchedAt: DateTime.fromMillisecondsSinceEpoch(fetched),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> saveCandles(String ticker, List<Candle> candles) =>
      _prefs.setString(
        '$_candlesPrefix$ticker',
        jsonEncode(<String, dynamic>{
          'fetchedAt': DateTime.now().millisecondsSinceEpoch,
          'candles': candles.map((Candle c) => c.toJson()).toList(),
        }),
      );

  Future<void> saveQuotes(Map<String, StockQuote> quotes) => _prefs.setString(
        _quotesKey,
        jsonEncode(<String, dynamic>{
          'savedAt': DateTime.now().millisecondsSinceEpoch,
          'quotes': quotes.values.map((StockQuote q) => q.toJson()).toList(),
        }),
      );

  ({Map<String, StockQuote> quotes, DateTime? savedAt}) loadQuotes() {
    final String? raw = _prefs.getString(_quotesKey);
    if (raw == null || raw.isEmpty) {
      return (quotes: <String, StockQuote>{}, savedAt: null);
    }
    try {
      final dynamic decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return (quotes: <String, StockQuote>{}, savedAt: null);
      }
      final List<StockQuote> quotes = (decoded['quotes'] as List<dynamic>? ??
              const <dynamic>[])
          .whereType<Map<String, dynamic>>()
          .map(StockQuote.fromJson)
          .whereType<StockQuote>()
          .toList();
      final int? savedAt = (decoded['savedAt'] as num?)?.toInt();
      return (
        quotes: <String, StockQuote>{for (final StockQuote q in quotes) q.ticker: q},
        savedAt: savedAt == null ? null : DateTime.fromMillisecondsSinceEpoch(savedAt),
      );
    } catch (_) {
      return (quotes: <String, StockQuote>{}, savedAt: null);
    }
  }

  Future<void> saveSymbolMaster(Map<String, String> names) =>
      _prefs.setString(_symbolMasterKey, jsonEncode(<String, dynamic>{
        'savedAt': DateTime.now().millisecondsSinceEpoch,
        'names': names,
      }));

  Map<String, String> loadSymbolMaster() {
    final String? raw = _prefs.getString(_symbolMasterKey);
    if (raw == null || raw.isEmpty) return <String, String>{};
    try {
      final dynamic decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return <String, String>{};
      final int? savedAt = (decoded['savedAt'] as num?)?.toInt();
      if (savedAt == null ||
          DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(savedAt)) >
              const Duration(hours: 24)) {
        return <String, String>{};
      }
      final dynamic names = decoded['names'];
      if (names is! Map) return <String, String>{};
      return names.map((dynamic key, dynamic value) =>
          MapEntry<String, String>('$key', '$value'));
    } catch (_) {
      return <String, String>{};
    }
  }

  Future<void> saveMarketStatusLabel(String label) =>
      _prefs.setString(_marketStatusKey, jsonEncode(<String, dynamic>{
        'label': label,
        'savedAt': DateTime.now().millisecondsSinceEpoch,
      }));

  ({String label, DateTime savedAt})? loadMarketStatusLabel() {
    final String? raw = _prefs.getString(_marketStatusKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final dynamic decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final String? label = decoded['label'] as String?;
      final int? savedAt = (decoded['savedAt'] as num?)?.toInt();
      if (label == null || savedAt == null) return null;
      return (
        label: label,
        savedAt: DateTime.fromMillisecondsSinceEpoch(savedAt)
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> savePendingAuthState(String state) =>
      _prefs.setString(_pendingAuthStateKey, state);

  String? loadPendingAuthState() {
    final String? value = _prefs.getString(_pendingAuthStateKey);
    return value == null || value.isEmpty ? null : value;
  }

  Future<void> clearPendingAuthState() =>
      _prefs.remove(_pendingAuthStateKey);

  Future<void> clearCaches() async {
    final List<String> keys = _prefs
        .getKeys()
        .where((String key) => key.startsWith(_candlesPrefix) || key == _quotesKey)
        .toList();
    for (final String key in keys) {
      await _prefs.remove(key);
    }
  }
}
