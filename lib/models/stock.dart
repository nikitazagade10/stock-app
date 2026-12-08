/// A tradeable NSE instrument in FYERS `EXCHANGE:SYMBOL-SERIES` form.
class Stock {
  const Stock({required this.ticker, required this.name, this.series = 'EQ'});

  /// Full FYERS symbol, for example `NSE:RELIANCE-EQ`.
  final String ticker;

  /// Company name from the FYERS symbol master when available.
  final String name;

  final String series;

  /// `NSE:RELIANCE-EQ` -> `RELIANCE`.
  String get displaySymbol {
    String value = ticker;
    final int colon = value.indexOf(':');
    if (colon >= 0) value = value.substring(colon + 1);
    final int dash = value.lastIndexOf('-');
    if (dash > 0) value = value.substring(0, dash);
    return value;
  }

  String get exchange {
    final int colon = ticker.indexOf(':');
    return colon > 0 ? ticker.substring(0, colon) : 'NSE';
  }

  String get displayName => name.isNotEmpty ? name : displaySymbol;

  factory Stock.fromTicker(String ticker, {String? name}) {
    final String trimmed = ticker.trim().toUpperCase();
    final String withExchange =
        trimmed.contains(':') ? trimmed : 'NSE:$trimmed';
    final int dash = withExchange.lastIndexOf('-');
    final String series = dash > 0 ? withExchange.substring(dash + 1) : '';
    return Stock(
      ticker: dash > 0 ? withExchange : '$withExchange-EQ',
      name: name ?? '',
      series: series.isEmpty ? 'EQ' : series,
    );
  }

  Map<String, dynamic> toJson() => {'t': ticker, 'n': name, 's': series};

  static Stock fromJson(Map<String, dynamic> json) => Stock(
        ticker: json['t'] as String? ?? '',
        name: json['n'] as String? ?? '',
        series: json['s'] as String? ?? 'EQ',
      );

  @override
  bool operator ==(Object other) => other is Stock && other.ticker == ticker;

  @override
  int get hashCode => ticker.hashCode;

  @override
  String toString() => displaySymbol;
}

/// Latest market quote for a symbol.
class StockQuote {
  const StockQuote({
    required this.ticker,
    required this.lastPrice,
    required this.change,
    required this.changePercent,
    required this.updatedAt,
    this.volume = 0,
  });

  final String ticker;
  final double lastPrice;
  final double change;
  final double changePercent;
  final DateTime updatedAt;

  /// Traded quantity today, used only to rank symbols by liquidity.
  final double volume;

  bool get isUp => change > 0;
  bool get isDown => change < 0;

  Map<String, dynamic> toJson() => {
        't': ticker,
        'lp': lastPrice,
        'ch': change,
        'chp': changePercent,
        'u': updatedAt.millisecondsSinceEpoch,
        'v': volume,
      };

  static StockQuote? fromJson(Map<String, dynamic> json) {
    final double? last = (json['lp'] as num?)?.toDouble();
    final int? time = (json['u'] as num?)?.toInt();
    if (last == null || time == null) return null;
    return StockQuote(
      ticker: json['t'] as String? ?? '',
      lastPrice: last,
      change: (json['ch'] as num?)?.toDouble() ?? 0,
      changePercent: (json['chp'] as num?)?.toDouble() ?? 0,
      updatedAt: DateTime.fromMillisecondsSinceEpoch(time),
      volume: (json['v'] as num?)?.toDouble() ?? 0,
    );
  }
}

/// Market open/closed status for one exchange segment.
class MarketStatus {
  const MarketStatus({
    required this.exchange,
    required this.segment,
    required this.isOpen,
    required this.message,
  });

  final String exchange;
  final String segment;
  final bool isOpen;
  final String message;

  String get label => isOpen ? 'Market open' : 'Market closed';

  Map<String, dynamic> toJson() => <String, dynamic>{
        'exchange': exchange,
        'segment': segment,
        'isOpen': isOpen,
        'message': message,
      };

  static MarketStatus? fromJson(Map<String, dynamic> json) => MarketStatus(
        exchange: json['exchange'] as String? ?? '',
        segment: json['segment'] as String? ?? '',
        isOpen: json['isOpen'] as bool? ?? false,
        message: json['message'] as String? ?? '',
      );
}
