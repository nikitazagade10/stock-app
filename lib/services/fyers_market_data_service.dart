import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../models/candle.dart';
import '../models/stock.dart';

/// A FYERS API failure with enough detail for a useful message.
class FyersApiException implements Exception {
  FyersApiException(
    this.message, {
    this.statusCode,
    this.errorCode,
    this.authExpired = false,
    this.rateLimited = false,
    this.permissionDenied = false,
  });

  final String message;
  final int? statusCode;
  final int? errorCode;
  final bool authExpired;
  final bool rateLimited;
  final bool permissionDenied;

  @override
  String toString() => message;
}

/// Thin FYERS API v3 data client.
///
/// Only data endpoints are used: history, quotes, market status and the symbol
/// master. No order endpoint is implemented or referenced anywhere.
class FyersMarketDataService {
  FyersMarketDataService({
    http.Client? client,
    Future<String?> Function()? tokenProvider,
  })  : _client = client ?? http.Client(),
        _tokenProvider = tokenProvider;

  final http.Client _client;
  final Future<String?> Function()? _tokenProvider;

  /// FYERS caps one daily-history request at 366 days; stay under it.
  static const int _historyChunkDays = 350;

  /// Quotes GET supports 50 symbols per request on the standard plan.
  static const int _quoteBatchSize = 50;

  static const Duration _timeout = Duration(seconds: 25);

  /// Matches a FYERS symbol such as `NSE:RELIANCE-EQ`.
  static final RegExp _symbolPattern = RegExp(r'^[A-Z0-9&]+:[A-Z0-9&\-]+$');

  Future<Map<String, String>> _authHeaders() async {
    final String? token = await _tokenProvider?.call();
    if (token == null || token.isEmpty) {
      throw FyersApiException(
          'Not connected to FYERS. Add an access token first.',
          authExpired: true);
    }
    return <String, String>{
      'Authorization': '${AppConfig.fyersClientId}:$token',
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
  }

  /// GET with a bounded retry/backoff for transient failures.
  Future<Map<String, dynamic>> _getJson(
    String path, {
    Map<String, String>? query,
    int attempts = 3,
  }) async {
    final Map<String, String> headers = await _authHeaders();
    final Uri uri = Uri.parse('${AppConfig.fyersApiBaseUrl}$path')
        .replace(queryParameters: query);
    FyersApiException? lastError;

    for (int attempt = 0; attempt < attempts; attempt++) {
      try {
        final http.Response response =
            await _client.get(uri, headers: headers).timeout(_timeout);
        final Map<String, dynamic>? body = _decodeMap(response.body);
        if (response.statusCode == 200 && body != null) {
          final String status = '${body['s'] ?? 'ok'}';
          if (status.toLowerCase() == 'error') {
            final FyersApiException error =
                _errorFromBody(body, response.statusCode);
            if (error.authExpired || error.permissionDenied) throw error;
            lastError = error;
          } else {
            return body;
          }
        } else {
          final FyersApiException error = _errorFromBody(
            body ?? <String, dynamic>{},
            response.statusCode,
          );
          if (error.authExpired || error.permissionDenied) throw error;
          lastError = error;
        }
      } on TimeoutException {
        lastError = FyersApiException('FYERS request timed out.');
      } on FyersApiException {
        rethrow;
      } catch (error) {
        lastError = FyersApiException('Network error talking to FYERS: $error');
      }

      final bool retryable = lastError.rateLimited ||
          (lastError.statusCode != null && lastError.statusCode! >= 500) ||
          lastError.statusCode == null;
      if (!retryable || attempt == attempts - 1) break;
      await Future<void>.delayed(Duration(milliseconds: 400 * (1 << attempt)));
    }
    throw lastError ?? FyersApiException('FYERS request failed.');
  }

  /// Daily candles for [ticker] between [from] and [to] (inclusive).
  ///
  /// Results are sorted ascending and de-duplicated by session date.
  Future<List<Candle>> fetchDailyCandles(
    String ticker, {
    required DateTime from,
    required DateTime to,
  }) async {
    final Map<DateTime, Candle> byDay = <DateTime, Candle>{};
    DateTime cursor = DateTime(from.year, from.month, from.day);
    final DateTime end = DateTime(to.year, to.month, to.day);

    while (!cursor.isAfter(end)) {
      final DateTime chunkEnd =
          cursor.add(const Duration(days: _historyChunkDays));
      final DateTime rangeTo = chunkEnd.isAfter(end) ? end : chunkEnd;
      final Map<String, dynamic> body = await _getJson(
        '/data/history',
        query: <String, String>{
          'symbol': ticker,
          'resolution': 'D',
          'date_format': '1',
          'range_from': _isoDate(cursor),
          'range_to': _isoDate(rangeTo),
          'cont_flag': '1',
          'oi_flag': '1',
        },
      );
      final dynamic rows = body['candles'];
      if (rows is List) {
        for (final dynamic row in rows) {
          if (row is! List) continue;
          final Candle? candle = Candle.fromFyersRow(row);
          if (candle != null) byDay[candle.sessionDate] = candle;
        }
      }
      cursor = rangeTo.add(const Duration(days: 1));
    }

    final List<Candle> candles = byDay.values.toList();
    candles.sort((Candle a, Candle b) => a.timestamp.compareTo(b.timestamp));
    return candles;
  }

  /// Hourly candles for [ticker], used only for entry confirmation.
  ///
  /// FYERS resolution `60` returns one candle per hour for the cash session.
  /// Small chunks keep the response size and the rate-limit cost predictable.
  Future<List<Candle>> fetchHourlyCandles(
    String ticker, {
    required DateTime from,
    required DateTime to,
  }) async {
    final Map<DateTime, Candle> byTime = <DateTime, Candle>{};
    DateTime cursor = DateTime(from.year, from.month, from.day);
    final DateTime end = DateTime(to.year, to.month, to.day);
    const int chunkDays = 60;

    while (!cursor.isAfter(end)) {
      final DateTime chunkEnd = cursor.add(const Duration(days: chunkDays));
      final DateTime rangeTo = chunkEnd.isAfter(end) ? end : chunkEnd;
      final Map<String, dynamic> body = await _getJson(
        '/data/history',
        query: <String, String>{
          'symbol': ticker,
          'resolution': '60',
          'date_format': '1',
          'range_from': _isoDate(cursor),
          'range_to': _isoDate(rangeTo),
          'cont_flag': '1',
        },
      );
      final dynamic rows = body['candles'];
      if (rows is List) {
        for (final dynamic row in rows) {
          if (row is! List) continue;
          final Candle? candle = Candle.fromFyersRow(row);
          if (candle != null) byTime[candle.timestamp] = candle;
        }
      }
      cursor = rangeTo.add(const Duration(days: 1));
    }

    final List<Candle> candles = byTime.values.toList()
      ..sort((Candle a, Candle b) => a.timestamp.compareTo(b.timestamp));
    return candles;
  }

  /// Latest quotes for up to [_quoteBatchSize] symbols per request.
  Future<Map<String, StockQuote>> fetchQuotes(List<String> tickers) async {
    final Map<String, StockQuote> quotes = <String, StockQuote>{};
    for (int start = 0; start < tickers.length; start += _quoteBatchSize) {
      final List<String> batch = tickers.sublist(
          start, (start + _quoteBatchSize).clamp(0, tickers.length));
      final Map<String, dynamic> body = await _getJson(
        '/data/quotes',
        query: <String, String>{'symbols': batch.join(',')},
      );
      final dynamic data = body['d'];
      if (data is List) {
        for (final dynamic entry in data) {
          if (entry is! Map) continue;
          final String symbol = '${entry['n'] ?? ''}';
          if (symbol.isEmpty) continue;
          final dynamic values = entry['v'];
          if (values is! Map) continue;
          final double? last = _toDouble(values['lp']);
          if (last == null) continue;
          quotes[symbol] = StockQuote(
            ticker: symbol,
            lastPrice: last,
            change: _toDouble(values['ch']) ?? 0,
            changePercent: _toDouble(values['chp']) ?? 0,
            updatedAt: DateTime.now(),
            volume: _toDouble(values['volume']) ?? 0,
          );
        }
      }
    }
    return quotes;
  }

  /// Market open/closed status, when the app has the permission for it.
  Future<MarketStatus?> fetchMarketStatus() async {
    try {
      final Map<String, dynamic> body = await _getJson('/data/marketStatus');
      final dynamic list = body['marketStatus'] ?? body['exchanges'];
      if (list is! List) return null;
      for (final dynamic entry in list) {
        if (entry is! Map) continue;
        final String exchange = '${entry['exchange'] ?? 'NSE'}';
        final dynamic segments = entry['segmentStatus'];
        if (segments is List) {
          for (final dynamic segment in segments) {
            if (segment is! Map) continue;
            final String name = '${segment['segment'] ?? 'CM'}';
            if (name != 'CM' && name != 'Capital Market') continue;
            final String status =
                '${segment['status'] ?? segment['marketStatus'] ?? entry['marketStatus'] ?? ''}';
            final String message =
                '${segment['msg'] ?? segment['message'] ?? ''}';
            return MarketStatus(
              exchange: exchange,
              segment: 'CM',
              isOpen: status.toLowerCase() == 'open',
              message: message,
            );
          }
        }
        final String status = '${entry['marketStatus'] ?? ''}';
        if (status.isNotEmpty) {
          return MarketStatus(
            exchange: exchange,
            segment: 'CM',
            isOpen: status.toLowerCase() == 'open',
            message: '${entry['msg'] ?? ''}',
          );
        }
      }
      return null;
    } on FyersApiException catch (error) {
      if (error.authExpired || error.permissionDenied) rethrow;
      return null; // market status is optional; do not fail the scan
    }
  }

  /// `ticker -> company name` from the official NSE cash symbol master.
  Future<Map<String, String>> fetchSymbolMaster() async {
    final http.Response response = await _client
        .get(Uri.parse(AppConfig.nseSymbolMasterUrl))
        .timeout(const Duration(seconds: 40));
    if (response.statusCode != 200) {
      throw FyersApiException(
          'Could not download the FYERS symbol master (HTTP ${response.statusCode}).');
    }
    final Map<String, String> names = <String, String>{};
    for (final String line in const LineSplitter().convert(response.body)) {
      if (line.trim().isEmpty) continue;
      final List<String> columns = line.split(',');
      if (columns.length < 10) continue;
      // The ticker is the first column shaped EXCHANGE:SYMBOL-SERIES (column 9
      // in the NSE cash master); column 1 is the company name.
      int tickerIndex = -1;
      for (int i = 0; i < columns.length && i < 14; i++) {
        if (_symbolPattern.hasMatch(columns[i].trim())) {
          tickerIndex = i;
          break;
        }
      }
      if (tickerIndex < 0) continue;
      final String ticker = columns[tickerIndex].trim();
      final String name = columns[1].trim();
      names[ticker] = name;
    }
    if (names.isEmpty) {
      throw FyersApiException(
          'The FYERS symbol master was empty or malformed.');
    }
    return names;
  }

  static FyersApiException _errorFromBody(
    Map<String, dynamic> body,
    int statusCode,
  ) {
    final int? code = _toInt(body['code']);
    final String message =
        '${body['message'] ?? body['error_description'] ?? body['error'] ?? 'FYERS request failed'}';
    final bool authExpired = code == -8 ||
        code == -15 ||
        code == -16 ||
        code == -17 ||
        statusCode == 401;
    return FyersApiException(
      message,
      statusCode: statusCode,
      errorCode: code,
      authExpired: authExpired,
      rateLimited: statusCode == 429 || code == -429,
      permissionDenied: statusCode == 403,
    );
  }

  static Map<String, dynamic>? _decodeMap(String body) {
    try {
      final dynamic decoded = jsonDecode(body);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  static double? _toDouble(dynamic value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value);
    return null;
  }

  static int? _toInt(dynamic value) {
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }

  static String _isoDate(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';
}
