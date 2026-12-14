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

  /// How many filter-failing stocks each side lists as "closest".
  static const int _closestLimit = 10;

  /// The stocks that nearly qualified: this side's direction, all filters not
  /// passed, ranked by that side's score. They fill the tab when nothing else
  /// qualifies, so the screen never looks broken after a real scan.
  List<ScanResult> _closest(
    List<ScanResult> results,
    ScanDirection direction,
  ) {
    int sideScore(ScanResult r) =>
        (direction == ScanDirection.buy ? r.buyScore : r.sellScore) ??
            r.score;
    final List<ScanResult> list = results
        .where((ScanResult r) =>
            r.hasData &&
            r.status == ScanStatus.nearMiss &&
            r.direction == direction)
        .toList()
      ..sort((ScanResult a, ScanResult b) =>
          sideScore(b).compareTo(sideScore(a)));
    return list.take(_closestLimit).toList();
  }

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
    final List<ScanResult> buyWatches = state.buyWatchlist;
    final List<ScanResult> sellWatches = state.sellWatchlist;
    final List<ScanResult> allResults =
        state.lastScan?.results ?? const <ScanResult>[];
    final List<ScanResult> buyClosest =
        _closest(allResults, ScanDirection.buy);
    final List<ScanResult> sellClosest =
        _closest(allResults, ScanDirection.sell);
    // The tab count must match the stocks listed in that tab: candidates,
    // watches and the closest near-miss setups.
    final int buyCount = buy.length + buyWatches.length + buyClosest.length;
    final int sellCount = sell.length + sellWatches.length + sellClosest.length;
    // Only stocks with real data count as scored; stale or short series do not.
    final List<ScanResult> scoredResults = state.lastScan == null
        ? const <ScanResult>[]
        : state.lastScan!.results
            .where((ScanResult r) => r.hasData)
            .toList();
    final int scoredCount = scoredResults.length;
    final int passedDailyCount =
        scoredResults.where((ScanResult r) => r.passesFilters).length;
    final Map<String, int> failureCounts = <String, int>{};
    for (final ScanResult result in scoredResults) {
      for (final FilterCheck filter in result.failedFilters) {
        failureCounts[filter.label] = (failureCounts[filter.label] ?? 0) + 1;
      }
    }
    String? topFailure;
    int topFailureCount = 0;
    for (final MapEntry<String, int> entry in failureCounts.entries) {
      if (entry.value > topFailureCount) {
        topFailure = entry.key;
        topFailureCount = entry.value;
      }
    }

    final bool isBuy = _view == _View.buy;
    // Buy and Sell show the qualified stocks and, under them, the stocks that
    // pass the daily filters but are not a signal yet (1H entry pending or
    // score under 80). The Below tab holds the rest with their failed filters.
    final List<ScanResult> candidates = switch (_view) {
      _View.buy => buy,
      _View.sell => sell,
      _View.below => const <ScanResult>[],
    };
    final List<ScanResult> watches = switch (_view) {
      _View.buy => buyWatches,
      _View.sell => sellWatches,
      _View.below => below,
    };
    final List<ScanResult> closest = switch (_view) {
      _View.buy => buyClosest,
      _View.sell => sellClosest,
      _View.below => const <ScanResult>[],
    };

    final bool empty =
        candidates.isEmpty && watches.isEmpty && closest.isEmpty;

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
                  label: Text('Buy ($buyCount)'),
                ),
                ButtonSegment<_View>(
                  value: _View.sell,
                  label: Text('Sell ($sellCount)'),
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
          if (state.lastScan != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
              child: Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  scoredCount == 0
                      ? 'No stock was scored in the latest scan.'
                      : 'Scored $scoredCount · passed all daily filters '
                          '$passedDailyCount'
                          '${topFailure == null ? '' : ' · most failed check: '
                              '$topFailure ($topFailureCount stocks)'}',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.muted,
                    height: 1.35,
                  ),
                ),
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
                                    ? 'No buy setup qualified yet'
                                    : 'No sell setup qualified yet',
                        message: state.lastScan == null
                            ? 'Add symbols to the Watch List — they are scored '
                                'automatically and listed here.'
                            : _view == _View.below
                                ? 'Every scored stock appears in the Buy or Sell tab.'
                                : scoredCount == 0
                                    ? 'No stock was scored in the latest scan.'
                                    : 'All $scoredCount scored stocks failed at least '
                                        'one mandatory ${isBuy ? 'buy' : 'sell'} filter '
                                        'or the 1H entry. Open a card in the Below '
                                        'tab to see which check failed.',
                      ),
                    ],
                  )
                // Built lazily: only the cards on screen exist, so a scan
                // update does not build the whole list.
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    itemCount: _itemCount(candidates, watches, closest),
                    itemBuilder: (BuildContext context, int index) => _itemAt(
                      index,
                      candidates,
                      watches,
                      closest,
                      settings.minScoreCandidate,
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  /// Header + cards for the buy/sell group, header + cards for the below
  /// group, then the footnote.
  int _itemCount(
    List<ScanResult> candidates,
    List<ScanResult> watches,
    List<ScanResult> closest,
  ) =>
      (candidates.isEmpty ? 0 : candidates.length + 1) +
      (watches.isEmpty ? 0 : watches.length + 1) +
      (closest.isEmpty ? 0 : closest.length + 1) +
      1;

  Widget _itemAt(
    int index,
    List<ScanResult> candidates,
    List<ScanResult> watches,
    List<ScanResult> closest,
    int minScore,
  ) {
    int cursor = index;
    if (candidates.isNotEmpty) {
      if (cursor == 0) {
        return _GroupHeader(
          title: _view == _View.sell
              ? 'Sell candidates'
              : 'Buy candidates',
          count: candidates.length,
          subtitle: 'Scored $minScore+ points on the latest scan.',
          color: _view == _View.sell ? AppColors.bearish : AppColors.bullish,
        );
      }
      cursor -= 1;
      if (cursor < candidates.length) return _card(candidates[cursor]);
      cursor -= candidates.length;
    }
    if (watches.isNotEmpty) {
      if (cursor == 0) {
        return _GroupHeader(
          title: _view == _View.below ? 'Below threshold' : 'Not a signal yet',
          count: watches.length,
          subtitle: _view == _View.below
              ? 'Scored under $minScore or still missing a required '
                  'condition — not a signal.'
              : 'Passed the daily filters, but the 1H entry or the '
                  '$minScore-point floor is not ready — not a signal yet.',
          color: AppColors.warning,
        );
      }
      cursor -= 1;
      if (cursor < watches.length) return _card(watches[cursor]);
      cursor -= watches.length;
    }
    if (closest.isNotEmpty) {
      if (cursor == 0) {
        return _GroupHeader(
          title: _view == _View.sell
              ? 'Closest sell setups'
              : 'Closest buy setups',
          count: closest.length,
          subtitle: 'Highest scores that missed at least one mandatory filter — '
              'not a signal. Open a card to see which check failed.',
          color: AppColors.warning,
        );
      }
      cursor -= 1;
      if (cursor < closest.length) return _card(closest[cursor]);
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(
        _view == _View.sell
            ? 'Bearish setups are exit-watch information. This app does not '
                'recommend shorting or selling your holdings.'
            : 'Scores are a transparent technical ranking, not a probability '
                'of profit. No order can be placed here.',
        style: TextStyle(
          fontSize: 11,
          color: AppColors.muted,
          height: 1.4,
        ),
      ),
    );
  }

  Widget _card(ScanResult result) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: StockCard(result: result, onTap: () => _openDetail(result)),
      );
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
