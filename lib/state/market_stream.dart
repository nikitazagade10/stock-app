import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/market_index.dart';
import '../models/stock.dart';
import '../services/fyers_data_socket.dart';

/// Streamed FYERS prices, kept apart from `AppState`.
///
/// A tick only notifies this notifier, so the widgets that show a price rebuild
/// a few times a second while the MaterialApp, the tab shell, the scan lists
/// and the settings form stay untouched. Notifications are coalesced because
/// the socket pushes several ticks a second for every subscribed symbol.
class MarketStream extends ChangeNotifier {
  /// One rebuild per window, whatever the tick rate.
  static const Duration _notifyInterval = Duration(milliseconds: 300);

  final Map<String, StockQuote> _quotes = <String, StockQuote>{};
  List<MarketIndex> _indices = MarketIndex.defaults;
  List<MarketIndex> _sectors = MarketIndex.sectors;
  DateTime? _lastTickAt;
  Timer? _notifyTimer;

  /// Nifty 50, Bank Nifty and Sensex with their latest value.
  List<MarketIndex> get indices => _indices;

  /// NSE sectoral indices with today's move.
  List<MarketIndex> get sectors => _sectors;

  /// Streamed quote for [ticker], or null when nothing is streaming for it.
  StockQuote? quoteFor(String ticker) => _quotes[ticker];

  DateTime? get lastTickAt => _lastTickAt;

  /// True while ticks are arriving (a tick within the last 45 seconds).
  bool get isLive {
    final DateTime? last = _lastTickAt;
    return last != null &&
        DateTime.now().difference(last) < const Duration(seconds: 45);
  }

  /// Applies one socket tick and schedules a single coalesced rebuild.
  void applyTick(LiveTick tick) {
    _lastTickAt = tick.receivedAt;
    if (!tick.isIndex) {
      _quotes[tick.symbol] = StockQuote(
        ticker: tick.symbol,
        lastPrice: tick.lastPrice,
        change: tick.change ?? 0,
        changePercent: tick.changePercent ?? 0,
        updatedAt: tick.receivedAt,
      );
      _scheduleNotify();
      return;
    }

    final bool isHeadline =
        _indices.any((MarketIndex index) => index.ticker == tick.symbol);
    final List<MarketIndex> source = isHeadline ? _indices : _sectors;
    final int at =
        source.indexWhere((MarketIndex index) => index.ticker == tick.symbol);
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
    _scheduleNotify();
  }

  /// Folds REST-fetched quotes (sector lists, manual refresh) into the stream.
  void setQuotes(Map<String, StockQuote> quotes) {
    if (quotes.isEmpty) return;
    _quotes.addAll(quotes);
    _scheduleNotify();
  }

  /// Replaces the index values fetched over REST while the socket is quiet.
  void setIndices({
    required List<MarketIndex> indices,
    required List<MarketIndex> sectors,
  }) {
    _indices = indices;
    _sectors = sectors;
    _scheduleNotify();
  }

  void removeQuote(String ticker) {
    if (_quotes.remove(ticker) != null) _scheduleNotify();
  }

  /// Drops every streamed value and falls back to the built-in index list.
  void clear() {
    _quotes.clear();
    _indices = MarketIndex.defaults;
    _sectors = MarketIndex.sectors;
    _lastTickAt = null;
    _scheduleNotify();
  }

  void _scheduleNotify() {
    _notifyTimer ??= Timer(_notifyInterval, () {
      _notifyTimer = null;
      notifyListeners();
    });
  }

  @override
  void dispose() {
    _notifyTimer?.cancel();
    _notifyTimer = null;
    super.dispose();
  }
}
