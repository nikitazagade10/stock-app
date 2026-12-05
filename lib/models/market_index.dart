import 'stock.dart';

/// A headline index (Nifty 50, Bank Nifty, Sensex) with its latest quote.
class MarketIndex {
  const MarketIndex({
    required this.ticker,
    required this.name,
    this.lastPrice,
    this.change,
    this.changePercent,
    this.updatedAt,
  });

  /// Full FYERS symbol, for example `NSE:NIFTY50-INDEX`.
  final String ticker;

  /// Display name, for example `NIFTY 50`.
  final String name;

  final double? lastPrice;
  final double? change;
  final double? changePercent;
  final DateTime? updatedAt;

  /// Exchange shown under the name.
  String get exchange {
    final int colon = ticker.indexOf(':');
    return colon > 0 ? ticker.substring(0, colon) : 'NSE';
  }

  bool get hasQuote => lastPrice != null;
  bool get isUp => (change ?? 0) > 0;
  bool get isDown => (change ?? 0) < 0;

  /// Sector direction for the day (null when no quote is available yet).
  bool? get isBullish {
    final double? percent = changePercent;
    if (percent == null) return null;
    return percent > 0;
  }

  /// The indices shown on the dashboard, in display order.
  static const List<MarketIndex> defaults = <MarketIndex>[
    MarketIndex(ticker: 'NSE:NIFTY50-INDEX', name: 'NIFTY 50'),
    MarketIndex(ticker: 'NSE:NIFTYBANK-INDEX', name: 'BANK NIFTY'),
    MarketIndex(ticker: 'BSE:SENSEX-INDEX', name: 'SENSEX'),
  ];

  /// Sectoral indices shown on the Dashboard's sector card.
  static const List<MarketIndex> sectors = <MarketIndex>[
    MarketIndex(ticker: 'NSE:NIFTYIT-INDEX', name: 'NIFTY IT'),
    MarketIndex(ticker: 'NSE:NIFTYAUTO-INDEX', name: 'NIFTY AUTO'),
    MarketIndex(ticker: 'NSE:NIFTYFMCG-INDEX', name: 'NIFTY FMCG'),
    MarketIndex(ticker: 'NSE:NIFTYPHARMA-INDEX', name: 'NIFTY PHARMA'),
    MarketIndex(ticker: 'NSE:NIFTYMETAL-INDEX', name: 'NIFTY METAL'),
    MarketIndex(ticker: 'NSE:NIFTYREALTY-INDEX', name: 'NIFTY REALTY'),
    MarketIndex(ticker: 'NSE:NIFTYENERGY-INDEX', name: 'NIFTY ENERGY'),
    MarketIndex(ticker: 'NSE:NIFTYPSUBANK-INDEX', name: 'NIFTY PSU BANK'),
    MarketIndex(ticker: 'NSE:FINNIFTY-INDEX', name: 'FIN SERVICE'),
    MarketIndex(ticker: 'NSE:NIFTYMEDIA-INDEX', name: 'NIFTY MEDIA'),
  ];

  /// This index with a live quote applied.
  MarketIndex withQuote(StockQuote quote) => MarketIndex(
        ticker: ticker,
        name: name,
        lastPrice: quote.lastPrice,
        change: quote.change,
        changePercent: quote.changePercent,
        updatedAt: quote.updatedAt,
      );
}
