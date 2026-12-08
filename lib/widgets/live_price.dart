import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/stock.dart';
import '../state/market_stream.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';

/// Price text that listens to [MarketStream] for one symbol.
///
/// Only this widget rebuilds when the price changes: the card, the list and the
/// screen around it stay as they are.
class LivePrice extends StatelessWidget {
  const LivePrice({
    super.key,
    required this.ticker,
    required this.fallback,
    this.style,
  });

  final String ticker;

  /// Scan-time price, used until the socket sends a tick for [ticker].
  final double? fallback;

  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return Selector<MarketStream, double?>(
      selector: (_, MarketStream stream) =>
          stream.quoteFor(ticker)?.lastPrice ?? fallback,
      builder: (BuildContext context, double? price, Widget? _) => Text(
        price == null ? '—' : '₹${formatPrice(price)}',
        style: style,
      ),
    );
  }
}

/// Day-change text for one symbol, coloured by direction.
class LiveChange extends StatelessWidget {
  const LiveChange({
    super.key,
    required this.ticker,
    required this.fallback,
    this.fontSize = 11.5,
    this.fontWeight = FontWeight.w700,
    this.emptyText = '—',
  });

  final String ticker;

  /// Scan-time change percent, used until the socket sends a tick.
  final double? fallback;

  final double fontSize;
  final FontWeight fontWeight;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    return Selector<MarketStream, double?>(
      selector: (_, MarketStream stream) =>
          stream.quoteFor(ticker)?.changePercent ?? fallback,
      builder: (BuildContext context, double? change, Widget? _) => Text(
        change == null ? emptyText : formatPercent(change),
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: fontWeight,
          color: change == null
              ? AppColors.muted
              : change < 0
                  ? AppColors.bearish
                  : AppColors.bullish,
        ),
      ),
    );
  }
}

/// "1.2% today · live 14:32" under the price on the stock detail screen.
class LiveQuoteLine extends StatelessWidget {
  const LiveQuoteLine({
    super.key,
    required this.ticker,
    required this.fallbackPercent,
    required this.fallbackAt,
    this.fontSize = 11.5,
  });

  final String ticker;

  /// Scan-time quote used until the socket sends a tick.
  final double? fallbackPercent;
  final DateTime? fallbackAt;

  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Selector<MarketStream, (double?, DateTime?, String?)>(
      selector: (_, MarketStream stream) {
        final StockQuote? quote = stream.quoteFor(ticker);
        if (quote != null) {
          return (quote.changePercent, quote.updatedAt, 'live');
        }
        if (fallbackAt != null) {
          return (fallbackPercent, fallbackAt, 'quoted');
        }
        return (null, null, null);
      },
      builder: (
        BuildContext context,
        (double?, DateTime?, String?) value,
        Widget? _,
      ) {
        final (double?, DateTime?, String?) row = value;
        final double? change = row.$1;
        final DateTime? at = row.$2;
        final String? source = row.$3;
        if (source == null || at == null) {
          return Text(
            'Last close from daily candles',
            style: TextStyle(fontSize: fontSize, color: AppColors.muted),
          );
        }
        return Text(
          '${formatPercent(change)} today · $source ${formatClock(at)}',
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.w600,
            color: (change ?? 0) < 0 ? AppColors.bearish : AppColors.bullish,
          ),
        );
      },
    );
  }
}
