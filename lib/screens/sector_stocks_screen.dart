import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/market_index.dart';
import '../models/scan_result.dart';
import '../models/sector_members.dart';
import '../models/stock.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../widgets/status_view.dart';
import '../widgets/stock_card.dart';
import 'stock_detail_screen.dart';

/// Stocks of one sector, filtered to the side the sector is trading on.
///
/// A bearish sector lists its bearish stocks, a bullish sector its bullish
/// ones. Scored stocks come first (with their score and the strongest reason);
/// the rest are filled from live quotes for the sector's constituents, so the
/// list still shows ten names when the scanner only covers a few of them.
class SectorStocksScreen extends StatefulWidget {
  const SectorStocksScreen({super.key, required this.sector, this.limit = 10});

  final MarketIndex sector;
  final int limit;

  @override
  State<SectorStocksScreen> createState() => _SectorStocksScreenState();
}

class _SectorStocksScreenState extends State<SectorStocksScreen> {
  bool _loading = true;

  bool get _bullish => widget.sector.isBullish ?? true;

  List<String> get _memberTickers =>
      (sectorMembers[widget.sector.ticker] ?? const <String>[])
          .map((String symbol) => 'NSE:$symbol-EQ')
          .toList(growable: false);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load({bool force = false}) async {
    if (!mounted) return;
    setState(() => _loading = true);
    await context.read<AppState>().ensureQuotes(_memberTickers, force: force);
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final AppState state = context.watch<AppState>();
    final bool bullish = _bullish;
    final Color tone = bullish ? AppColors.bullish : AppColors.bearish;
    final Color soft = bullish ? AppColors.bullishSoft : AppColors.bearishSoft;

    // Scored stocks first, best score first.
    final List<ScanResult> scanned = sectorStocks(
      results: state.lastScan?.results ?? const <ScanResult>[],
      sectorTicker: widget.sector.ticker,
      bullish: bullish,
      limit: widget.limit,
    );
    final List<_Pick> picks = <_Pick>[
      for (final ScanResult result in scanned)
        _Pick(
          result: result,
          quote: state.liveQuoteFor(result.stock.ticker) ?? result.quote,
        ),
    ];
    final Set<String> seen =
        scanned.map((ScanResult r) => r.stock.ticker).toSet();

    // Fill the remaining rows with constituents that are moving the same way.
    for (final String ticker in _memberTickers) {
      if (picks.length >= widget.limit) break;
      if (seen.contains(ticker)) continue;
      final StockQuote? quote = state.liveQuoteFor(ticker);
      if (quote == null) continue;
      final double percent = quote.changePercent;
      if ((percent > 0) != bullish) continue;
      picks.add(
        _Pick(
          result: null,
          quote: quote,
          ticker: ticker,
          symbol: Stock.fromTicker(ticker).displaySymbol,
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.sector.name),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(26),
          child: Padding(
            padding: const EdgeInsets.only(left: 16, bottom: 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '${formatPercent(widget.sector.changePercent)} today · '
                '${bullish ? 'bullish' : 'bearish'} sector',
                style: const TextStyle(fontSize: 12, color: Colors.white70),
              ),
            ),
          ),
        ),
      ),
      body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
          children: <Widget>[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            '${bullish ? 'Bullish' : 'Bearish'} stocks in '
                            '${widget.sector.name}',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            picks.isEmpty
                                ? 'No stock in this sector is moving '
                                    '${bullish ? 'up' : 'down'} right now.'
                                : 'Top ${picks.length} names, '
                                    '${bullish ? 'up' : 'down'} today.',
                            style: TextStyle(
                              fontSize: 11,
                              height: 1.35,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    SignalPill(
                      label: bullish ? 'BULLISH' : 'BEARISH',
                      color: tone,
                      background: soft,
                    ),
                  ],
                ),
              ),
            ),
            if (_loading && picks.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 40),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (picks.isEmpty)
              StatusView(
                icon: Icons.query_stats,
                title: 'No matching stocks',
                message: 'Could not load quotes for this sector yet. Pull down to '
                    'retry, or check the data connection on the Dashboard.',
                action: OutlinedButton(
                  onPressed: () => _load(force: true),
                  child: const Text('Retry'),
                ),
              )
            else
              ...picks.map(
                (_Pick pick) => Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: _SectorStockTile(
                    pick: pick,
                    tone: tone,
                    onTap: pick.result == null
                        ? null
                        : () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    StockDetailScreen(result: pick.result!),
                              ),
                            ),
                  ),
                ),
              ),
            const SizedBox(height: 12),
            Text(
              'First ${widget.limit} ${bullish ? 'bullish' : 'bearish'} names of '
              'this sector. Sector membership is a fixed list; scored stocks also '
              'show their technical score. Not investment advice.',
              style: TextStyle(
                fontSize: 10.5,
                height: 1.4,
                color: AppColors.muted,
              ),
            ),
          ],
        ),
    );
  }
}

/// One row's data: a scored result, or a quote-only constituent.
class _Pick {
  const _Pick({
    required this.result,
    required this.quote,
    this.ticker,
    this.symbol,
  });

  final ScanResult? result;
  final StockQuote? quote;
  final String? ticker;
  final String? symbol;

  String get displaySymbol => result?.stock.displaySymbol ?? symbol ?? '';
  String get displayName => result?.stock.displayName ?? displaySymbol;
}

/// Compact row: score or day move, symbol, live price and a short description.
class _SectorStockTile extends StatelessWidget {
  const _SectorStockTile({
    required this.pick,
    required this.tone,
    required this.onTap,
  });

  final _Pick pick;
  final Color tone;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ScanResult? result = pick.result;
    final double? change = pick.quote?.changePercent;
    final bool up = (change ?? 0) >= 0;
    final Color moveTone = up ? AppColors.bullish : AppColors.bearish;

    final bool hasDetail = onTap != null;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 11, 10, 11),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  if (result != null)
                    ScoreRing(score: result.score, color: tone, size: 42)
                  else
                    Icon(Icons.show_chart, size: 20, color: moveTone),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          pick.displaySymbol,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                          ),
                        ),
                        if (pick.displayName != pick.displaySymbol)
                          Text(
                            pick.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              color: AppColors.muted,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: <Widget>[
                      Text(
                        '₹${formatPrice(pick.quote?.lastPrice)}',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                        ),
                      ),
                      Text(
                        formatPercent(change),
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: moveTone,
                        ),
                      ),
                    ],
                  ),
                  if (hasDetail)
                    Icon(Icons.chevron_right, size: 16, color: AppColors.muted),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  SignalPill(
                    label: result == null
                        ? 'MOVE ONLY'
                        : result.isStrong
                            ? '${result.direction.shortLabel} SIGNAL'
                            : 'BELOW THRESHOLD',
                    color: result == null
                        ? AppColors.muted
                        : result.isStrong
                            ? tone
                            : AppColors.muted,
                    background: result == null || !result.isStrong
                        ? AppColors.background
                        : (result.direction == ScanDirection.buy
                            ? AppColors.bullishSoft
                            : AppColors.bearishSoft),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    result == null
                        ? 'Quote only'
                        : 'Score ${result.score}',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                _description(pick),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  height: 1.35,
                  color: AppColors.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The strongest scored factor, or the day's quote for unscored names.
  static String _description(_Pick pick) {
    final ScanResult? result = pick.result;
    if (result != null) {
      final List<ScoreFactor> scored = result.factors
          .where((ScoreFactor factor) => factor.note.trim().isNotEmpty)
          .toList()
        ..sort((ScoreFactor a, ScoreFactor b) => b.earned.compareTo(a.earned));
      return scored.isEmpty ? result.statusLabel : scored.first.note;
    }
    final double percent = pick.quote?.changePercent ?? 0;
    return '${formatPercent(percent)} today at '
        '₹${formatPrice(pick.quote?.lastPrice)} · moving with the sector, '
        'not in the latest scan.';
  }
}
