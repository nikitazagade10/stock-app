import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/scan_result.dart';
import '../models/scanner_settings.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/status_view.dart';
import '../widgets/stock_card.dart';
import 'stock_detail_screen.dart';

/// Which list the Buy & Sell tab is showing.
enum _View { buy, sell, below }

/// Tab 2: Strong Buy, Strong Sell and Below threshold.
///
/// Buy and sell show their candidates first and the stocks that scored but did
/// not clear the bar underneath. The Below tab collects every scored stock that
/// did not qualify, from both sides.
class BuySellScreen extends StatefulWidget {
  const BuySellScreen({super.key});

  @override
  State<BuySellScreen> createState() => _BuySellScreenState();
}

class _BuySellScreenState extends State<BuySellScreen> {
  _View _view = _View.buy;

  void _openDetail(ScanResult result) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => StockDetailScreen(result: result),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppState state = context.watch<AppState>();
    final ScannerSettings settings = state.settings;
    final List<ScanResult> buy = state.buyCandidates;
    final List<ScanResult> sell = state.sellCandidates;
    final List<ScanResult> below = state.nearMisses;

    final bool isBuy = _view == _View.buy;
    // Buy and Sell show only the stocks that qualified. Everything that scored
    // but did not clear the bar belongs to the Below tab.
    final List<ScanResult> candidates = switch (_view) {
      _View.buy => buy,
      _View.sell => sell,
      _View.below => const <ScanResult>[],
    };
    final List<ScanResult> watches =
        _view == _View.below ? below : const <ScanResult>[];

    final bool empty = candidates.isEmpty && watches.isEmpty;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Buy & Sell List'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Refresh scan',
            onPressed: state.isScanning
                ? null
                : () => context.read<AppState>().refreshScan(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: SegmentedButton<_View>(
              segments: <ButtonSegment<_View>>[
                ButtonSegment<_View>(
                  value: _View.buy,
                  label: Text('Buy (${buy.length})'),
                ),
                ButtonSegment<_View>(
                  value: _View.sell,
                  label: Text('Sell (${sell.length})'),
                ),
                ButtonSegment<_View>(
                  value: _View.below,
                  label: Text('Below (${below.length})'),
                ),
              ],
              selected: <_View>{_view},
              showSelectedIcon: false,
              style: const ButtonStyle(
                visualDensity: VisualDensity.compact,
                textStyle: WidgetStatePropertyAll<TextStyle>(
                  TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ),
              onSelectionChanged: (Set<_View> value) =>
                  setState(() => _view = value.first),
            ),
          ),
          Expanded(
            child: empty
                  ? ListView(
                      children: <Widget>[
                        StatusView(
                          icon: _view == _View.below
                              ? Icons.filter_alt_off_outlined
                              : isBuy
                                  ? Icons.trending_up
                                  : Icons.trending_down,
                          title: state.lastScan == null
                              ? 'No scan results yet'
                              : _view == _View.below
                                  ? 'Nothing below threshold'
                                  : isBuy
                                      ? 'No buy setups scored yet'
                                      : 'No sell setups scored yet',
                          message: state.lastScan == null
                              ? 'Add symbols to the Watch List — they are scored '
                                  'automatically and listed here.'
                              : _view == _View.below
                                  ? 'Every scored stock qualified in the last scan.'
                                  : 'No stock scored ${settings.minScore}+ on the '
                                      '${isBuy ? 'buy' : 'sell'} side in the latest scan. '
                                      'Everything that scored is in the Below tab.',
                        ),
                      ],
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                      children: <Widget>[
                        if (candidates.isNotEmpty) ...<Widget>[
                          _GroupHeader(
                            title: _view == _View.sell
                                ? 'Strong sell candidates'
                                : 'Strong buy candidates',
                            count: candidates.length,
                            subtitle: 'Scored ${settings.minScore}+ points on the '
                                'latest scan.',
                            color: _view == _View.sell
                                ? AppColors.bearish
                                : AppColors.bullish,
                          ),
                          ...candidates.map(
                            (ScanResult result) => Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: StockCard(
                                result: result,
                                live: state.liveQuoteFor(result.stock.ticker),
                                onTap: () => _openDetail(result),
                              ),
                            ),
                          ),
                        ],
                        if (watches.isNotEmpty) ...<Widget>[
                          _GroupHeader(
                            title: 'Below threshold',
                            count: watches.length,
                            subtitle: 'Scored under ${settings.minScore} or still '
                                'missing a required condition — not a signal.',
                            color: AppColors.warning,
                          ),
                          ...watches.map(
                            (ScanResult result) => Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: StockCard(
                                result: result,
                                live: state.liveQuoteFor(result.stock.ticker),
                                onTap: () => _openDetail(result),
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        Text(
                          _view == _View.sell
                              ? 'Bearish setups are exit-watch information. This app does '
                                  'not recommend shorting or selling your holdings.'
                              : 'Scores are a transparent technical ranking, not a '
                                  'probability of profit. No order can be placed here.',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.muted,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
          ),
        ],
      ),
    );
  }
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({
    required this.title,
    required this.count,
    required this.subtitle,
    required this.color,
  });

  final String title;
  final int count;
  final String subtitle;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 8, 2, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ),
              Text(
                '$count',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 11,
              color: AppColors.muted,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }
}
