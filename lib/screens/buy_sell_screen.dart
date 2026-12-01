import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/scan_result.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/status_view.dart';
import '../widgets/stock_card.dart';
import 'stock_detail_screen.dart';

/// Tab 2: Strong Buy and Strong Sell candidate lists.
class BuySellScreen extends StatefulWidget {
  const BuySellScreen({super.key});

  @override
  State<BuySellScreen> createState() => _BuySellScreenState();
}

class _BuySellScreenState extends State<BuySellScreen> {
  ScanDirection _tab = ScanDirection.buy;

  @override
  Widget build(BuildContext context) {
    final AppState state = context.watch<AppState>();
    final bool isBuy = _tab == ScanDirection.buy;
    final List<ScanResult> results =
        isBuy ? state.buyCandidates : state.sellCandidates;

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
            child: SegmentedButton<ScanDirection>(
              segments: <ButtonSegment<ScanDirection>>[
                ButtonSegment<ScanDirection>(
                  value: ScanDirection.buy,
                  label: Text('Strong Buy (${state.buyCandidates.length})'),
                  icon: const Icon(Icons.trending_up, size: 16),
                ),
                ButtonSegment<ScanDirection>(
                  value: ScanDirection.sell,
                  label: Text('Strong Sell (${state.sellCandidates.length})'),
                  icon: const Icon(Icons.trending_down, size: 16),
                ),
              ],
              selected: <ScanDirection>{_tab},
              showSelectedIcon: false,
              onSelectionChanged: (Set<ScanDirection> value) =>
                  setState(() => _tab = value.first),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => context.read<AppState>().refreshScan(),
              child: results.isEmpty
                  ? ListView(
                      children: <Widget>[
                        StatusView(
                          icon: isBuy ? Icons.trending_up : Icons.trending_down,
                          title: state.lastScan == null
                              ? 'No scan results yet'
                              : isBuy
                                  ? 'No strong buy candidates'
                                  : 'No strong sell candidates',
                          message: state.lastScan == null
                              ? 'Run a scan from the Dashboard to score the configured universe.'
                              : isBuy
                                  ? 'No stock met every buy gate at the current minimum score. '
                                      'Loosen the thresholds in Settings or scan after the close.'
                                  : 'No stock met every bearish gate at the current minimum score.',
                        ),
                      ],
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                      itemCount: results.length + 1,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (BuildContext context, int index) {
                        if (index == results.length) {
                          return Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              isBuy
                                  ? 'A strong buy label means the technical rules aligned, '
                                      'not that the stock will rise. No order can be placed here.'
                                  : 'Bearish setups are exit-watch information. This app does '
                                      'not recommend shorting or selling your holdings.',
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.muted,
                                height: 1.4,
                              ),
                            ),
                          );
                        }
                        final ScanResult result = results[index];
                        return StockCard(
                          result: result,
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => StockDetailScreen(result: result),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
