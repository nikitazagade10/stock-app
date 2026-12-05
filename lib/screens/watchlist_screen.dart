import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/scan_result.dart';
import '../models/stock.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../widgets/status_view.dart';
import '../widgets/stock_card.dart';
import 'stock_detail_screen.dart';

/// Tab 3: manually maintained, device-local watchlist.
class WatchlistScreen extends StatefulWidget {
  const WatchlistScreen({super.key});

  @override
  State<WatchlistScreen> createState() => _WatchlistScreenState();
}

class _WatchlistScreenState extends State<WatchlistScreen> {
  final TextEditingController _controller = TextEditingController();

  Timer? _debounce;
  List<Stock> _suggestions = <Stock>[];
  bool _searching = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  /// Debounced search against the FYERS symbol master.
  void _onQueryChanged(String value) {
    _debounce?.cancel();
    final String query = value.trim();
    if (query.length < 2) {
      if (_suggestions.isNotEmpty) {
        setState(() => _suggestions = <Stock>[]);
      }
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () => _search(query));
  }

  Future<void> _search(String query) async {
    final AppState state = context.read<AppState>();
    setState(() => _searching = true);
    final List<Stock> found = await state.searchSymbols(query);
    if (!mounted) return;
    setState(() {
      _suggestions = found;
      _searching = false;
    });
  }

  Future<void> _addSuggestion(Stock stock) async {
    final AppState state = context.read<AppState>();
    final String? error = await state.addToWatchlist(stock.ticker);
    if (!mounted) return;
    setState(() => _suggestions = <Stock>[]);
    _controller.clear();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(error ??
            '${stock.displaySymbol} added to the watchlist.'),
      ),
    );
  }

  Future<void> _add() async {
    final String raw = _controller.text.trim();
    if (raw.isEmpty) return;
    final String? error = await context.read<AppState>().addToWatchlist(raw);
    if (!mounted) return;
    if (error == null) {
      _controller.clear();
      setState(() => _suggestions = <Stock>[]);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${raw.toUpperCase()} added to the watchlist.')),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppState state = context.watch<AppState>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Watch List'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Refresh quotes',
            onPressed: state.isConnected && !state.isLoadingQuotes
                ? () => context.read<AppState>().refreshQuotes()
                : null,
            icon: state.isLoadingQuotes
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.sync),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: TextField(
              controller: _controller,
              textCapitalization: TextCapitalization.characters,
              textInputAction: TextInputAction.done,
              onChanged: _onQueryChanged,
              onSubmitted: (_) => _add(),
              decoration: const InputDecoration(
                hintText: 'Search symbol or company, e.g. TATA',
                prefixIcon: Icon(Icons.search, size: 18),
              ),
            ),
          ),
          if (_searching)
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 6),
              child: LinearProgressIndicator(minHeight: 2),
            ),
          if (_suggestions.isNotEmpty)
            Container(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              constraints: const BoxConstraints(maxHeight: 224),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.divider),
              ),
              child: SingleChildScrollView(
                child: Column(
                  children: _suggestions
                      .take(10)
                    .map(
                      (Stock stock) => InkWell(
                        onTap: () => _addSuggestion(stock),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 9),
                          child: Row(
                            children: <Widget>[
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      stock.displaySymbol,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.ink,
                                      ),
                                    ),
                                    if (stock.name.isNotEmpty)
                                      Text(
                                        stock.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: AppColors.muted,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              Icon(Icons.add_circle_outline,
                                  size: 18, color: AppColors.muted),
                            ],
                          ),
                        ),
                      ),
                    )
                      .toList(),
                ),
              ),
            ),
          Expanded(
            child: state.watchlist.isEmpty
                ? const StatusView(
                    icon: Icons.bookmark_border,
                    title: 'Watchlist is empty',
                    message: 'Add NSE symbols to see their last price, daily change '
                        'and scanner score. The list is stored on this device.',
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    itemCount: state.watchlist.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (BuildContext context, int index) {
                      final Stock stock = state.watchlist[index];
                      final ScanResult? result = state.resultForTicker(stock.ticker);
                      return _WatchRow(
                        stock: stock,
                        result: result,
                        live: state.liveQuoteFor(stock.ticker),
                        onRemove: () =>
                            context.read<AppState>().removeFromWatchlist(stock.ticker),
                        onOpen: result == null
                            ? () => ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                        'Run a scan to score this symbol first.'),
                                  ),
                                )
                            : () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => StockDetailScreen(result: result),
                                  ),
                                ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _WatchRow extends StatelessWidget {
  const _WatchRow({
    required this.stock,
    required this.result,
    this.live,
    required this.onRemove,
    required this.onOpen,
  });

  final Stock stock;
  final ScanResult? result;

  /// Streamed quote from the data socket; wins over the scan-time quote.
  final StockQuote? live;
  final VoidCallback onRemove;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final ScanResult? scored = result;
    final bool isBuy = (scored?.direction ?? ScanDirection.buy) == ScanDirection.buy;
    final Color tone = scored == null
        ? AppColors.muted
        : scored.isStrong
            ? (isBuy ? AppColors.bullish : AppColors.bearish)
            : AppColors.warning;
    final Color toneSoft = scored == null || !scored.isStrong
        ? AppColors.background
        : (isBuy ? AppColors.bullishSoft : AppColors.bearishSoft);
    final double? change = live?.changePercent ?? scored?.quote?.changePercent;
    final double? price =
        live?.lastPrice ?? scored?.quote?.lastPrice ?? scored?.metrics['close'];
    final String name = scored?.stock.displayName.isNotEmpty == true
        ? scored!.stock.displayName
        : stock.displayName;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  ScoreRing(score: scored?.score, color: tone, size: 46),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          stock.displaySymbol,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.2,
                            color: AppColors.ink,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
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
                        price == null ? '—' : '₹${formatPrice(price)}',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        change == null ? 'no quote' : formatPercent(change),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: change == null
                              ? AppColors.muted
                              : change < 0
                                  ? AppColors.bearish
                                  : AppColors.bullish,
                        ),
                      ),
                    ],
                  ),
                  IconButton(
                    tooltip: 'Remove',
                    visualDensity: VisualDensity.compact,
                    onPressed: onRemove,
                    icon: Icon(Icons.close, size: 17, color: AppColors.muted),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 5,
                children: <Widget>[
                  SignalPill(
                    label: scored == null
                        ? 'WATCHLIST'
                        : '${scored.direction.shortLabel} · WATCHLIST',
                    color: tone,
                    background: toneSoft,
                  ),
                  if (scored != null)
                    SignalPill(
                      label: scored.isStrong ? 'SIGNAL' : 'WATCH',
                      color: AppColors.muted,
                      background: AppColors.background,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
