import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/scan_result.dart';
import '../models/stock.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../widgets/status_view.dart';
import 'stock_detail_screen.dart';

/// Tab 3: manually maintained, device-local watchlist.
class WatchlistScreen extends StatefulWidget {
  const WatchlistScreen({super.key});

  @override
  State<WatchlistScreen> createState() => _WatchlistScreenState();
}

class _WatchlistScreenState extends State<WatchlistScreen> {
  final TextEditingController _controller = TextEditingController();
  bool _adding = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final String raw = _controller.text.trim();
    if (raw.isEmpty) return;
    setState(() => _adding = true);
    final String? error = await context.read<AppState>().addToWatchlist(raw);
    if (!mounted) return;
    setState(() => _adding = false);
    if (error == null) {
      _controller.clear();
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
            child: Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    controller: _controller,
                    textCapitalization: TextCapitalization.characters,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _add(),
                    decoration: const InputDecoration(
                      hintText: 'Add symbol, e.g. RELIANCE',
                      prefixIcon: Icon(Icons.search, size: 18),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _adding ? null : _add,
                  child: _adding
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Add'),
                ),
              ],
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
    required this.onRemove,
    required this.onOpen,
  });

  final Stock stock;
  final ScanResult? result;
  final VoidCallback onRemove;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final Color scoreColor = result == null
        ? AppColors.muted
        : result!.isStrong
            ? (result!.direction == ScanDirection.buy
                ? AppColors.bullish
                : AppColors.bearish)
            : AppColors.warning;
    final double? change = result?.quote?.changePercent;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      stock.displaySymbol,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.navy,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      result?.stock.displayName.isNotEmpty == true
                          ? result!.stock.displayName
                          : stock.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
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
                    formatPrice(result?.quote?.lastPrice ?? result?.metrics['close']),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.navy,
                    ),
                  ),
                  Text(
                    result?.quote == null ? 'no quote' : formatPercent(change),
                    style: TextStyle(
                      fontSize: 11.5,
                      color: (change ?? 0) < 0
                          ? AppColors.bearish
                          : AppColors.bullish,
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  color: scoreColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  result == null ? '—' : '${result!.score}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: scoreColor,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Remove',
                onPressed: onRemove,
                icon: const Icon(Icons.close, size: 18, color: AppColors.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
