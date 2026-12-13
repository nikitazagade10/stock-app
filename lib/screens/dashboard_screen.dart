import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/market_index.dart';
import '../state/app_state.dart';
import '../state/market_stream.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../widgets/status_view.dart';
import '../widgets/stock_card.dart' show SignalPill;
import 'sector_stocks_screen.dart';

/// Tab 1: live market indices, data connection and refresh. Scan results live
/// in Buy & Sell; the latest-scan row is a compact counts card on the
/// Dashboard.
class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final AppState state = context.watch<AppState>();
    final bool scanning = state.isScanning;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Swing Scanner'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Refresh scan',
            onPressed:
                scanning ? null : () => context.read<AppState>().refreshScan(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 28),
        children: <Widget>[
          _MarketIndicesCard(state: state),
          _SectorCard(state: state),
          if (scanning)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    LinearProgressIndicator(
                      value:
                          state.scanProgress == 0 ? null : state.scanProgress,
                      minHeight: 6,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      state.scanStage ?? 'Scanning…',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                      ),
                    ),
                  ]),
            ),
          if (state.lastError != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Card(
                color: AppColors.bearishSoft,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Icon(Icons.report_gmailerrorred,
                          color: AppColors.bearish, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          state.lastError!,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.bearish,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: SectionCard(
              title: 'Data connection',
              trailing: StatusPill(
                label: state.isConnected ? 'Connected' : 'Disconnected',
                color:
                    state.isConnected ? AppColors.bullish : AppColors.bearish,
                background: state.isConnected
                    ? AppColors.bullishSoft
                    : AppColors.bearishSoft,
                icon: state.isConnected ? Icons.link : Icons.link_off,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    state.connectionMessage ?? 'Not initialised.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.muted,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(children: <Widget>[
                    Expanded(
                      child: _Metric(
                        label: 'Last scan',
                        value: state.lastScan == null
                            ? 'Never'
                            : formatDateTime(state.lastScan!.finishedAt),
                      ),
                    ),
                    Expanded(
                      child: _Metric(
                        label: 'Quotes',
                        value: state.lastScan?.quotesAgeLabel ?? 'Not fetched',
                      ),
                    ),
                  ]),
                  _LiveSymbolsLine(count: state.liveSymbolCount),
                  if (state.lastScan?.marketRegime != null ||
                      state.lastScan?.marketBreadthPct != null) ...<Widget>[
                    const SizedBox(height: 10),
                    Text(
                      'Regime: ${state.lastScan?.marketRegime ?? 'unknown'} · '
                      'Breadth: '
                      '${state.lastScan?.marketBreadthPct == null ? '—' : '${state.lastScan!.marketBreadthPct!.toStringAsFixed(0)}% above EMA50'}',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                  if (state.lastScan != null &&
                      state.lastScan!.benchmarkLastSession != null) ...<Widget>[
                    const SizedBox(height: 10),
                    Text(
                      'Benchmark session: ${formatDate(state.lastScan!.benchmarkLastSession)} · '
                      'Daily candles only',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: FilledButton.icon(
              onPressed: scanning
                  ? null
                  : () => context.read<AppState>().refreshScan(),
              icon: scanning
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.play_circle_outline),
              label: Text(scanning ? 'Scanning…' : 'Refresh Scan'),
            ),
          ),
          if (state.lastScan == null && !scanning)
            StatusView(
              icon: Icons.query_stats,
              title: 'No scan yet',
              message: state.isConnected
                  ? 'Add symbols to the Watch List: it is scored automatically and '
                      'the results appear in Buy & Sell List.'
                  : 'Connect to FYERS in Settings, then add symbols to the Watch List.',
              action: OutlinedButton(
                onPressed: () => context.read<AppState>().refreshScan(),
                child: const Text('Try a scan'),
              ),
            ),
          if (state.lastScan != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Card(
                color: AppColors.warningSoft,
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: Text(
                    'Scores are a transparent technical ranking of how well a stock '
                    'matches the configured rules. They are not a probability of profit, '
                    'and this app cannot place orders.',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.warning,
                      height: 1.4,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Streamed-symbol line, shown only while ticks are actually arriving.
class _LiveSymbolsLine extends StatelessWidget {
  const _LiveSymbolsLine({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Selector<MarketStream, bool>(
      selector: (_, MarketStream stream) => stream.isLive,
      builder: (BuildContext context, bool live, Widget? _) {
        if (!live) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text(
            'Live prices streaming for $count symbols',
            style: TextStyle(fontSize: 11, color: AppColors.bullish),
          ),
        );
      },
    );
  }
}

/// Live Nifty 50, Bank Nifty and Sensex values.
class _MarketIndicesCard extends StatelessWidget {
  const _MarketIndicesCard({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final MarketStream stream = context.watch<MarketStream>();
    final bool open = state.isMarketOpenNow;
    final DateTime? updatedAt = state.indicesFetchedAt;
    final String subtitle;
    if (stream.isLive && updatedAt != null) {
      subtitle = 'Live stream · ${formatClockSeconds(updatedAt)}';
    } else if (updatedAt != null) {
      subtitle = 'Updated ${formatClock(updatedAt)}'
          '${open ? ' · polling' : ' · last close'}';
    } else if (state.isConnected) {
      subtitle = state.indicesError == null
          ? 'Loading the latest index values…'
          : 'Index values unavailable · retrying';
    } else {
      subtitle = 'Connect to FYERS in Settings to load index values.';
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: SectionCard(
        title: 'Market indices',
        subtitle: subtitle,
        trailing: StatusPill(
          label: stream.isLive ? 'LIVE' : (open ? 'POLLING' : 'CLOSED'),
          color: stream.isLive
              ? AppColors.bullish
              : (open ? AppColors.warning : AppColors.muted),
          background: stream.isLive
              ? AppColors.bullishSoft
              : (open ? AppColors.warningSoft : AppColors.background),
          icon: stream.isLive ? Icons.sensors : Icons.sensors_off,
        ),
        child: Column(
          children: <Widget>[
            for (int i = 0; i < stream.indices.length; i++) ...<Widget>[
              if (i > 0) const Divider(height: 22),
              _IndexRow(index: stream.indices[i]),
            ],
          ],
        ),
      ),
    );
  }
}

/// Sectoral indices with today's move and a bullish/bearish tag.
class _SectorCard extends StatelessWidget {
  const _SectorCard({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final MarketStream stream = context.watch<MarketStream>();
    final List<MarketIndex> sectors = List<MarketIndex>.of(stream.sectors)
      ..sort((MarketIndex a, MarketIndex b) =>
          (b.changePercent ?? 0).compareTo(a.changePercent ?? 0));
    final int up = sectors
        .where((MarketIndex sector) => (sector.changePercent ?? 0) > 0)
        .length;
    final int down = sectors
        .where((MarketIndex sector) => (sector.changePercent ?? 0) < 0)
        .length;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: SectionCard(
        title: 'Sector performance',
        subtitle: 'Ranked by today\'s move',
        trailing: StatusPill(
          label: '$up up · $down down',
          color: up >= down ? AppColors.bullish : AppColors.bearish,
          background:
              up >= down ? AppColors.bullishSoft : AppColors.bearishSoft,
        ),
        child: Column(
          children: <Widget>[
            for (int i = 0; i < sectors.length; i++) ...<Widget>[
              if (i > 0) const Divider(height: 18),
              _SectorRow(
                sector: sectors[i],
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => SectorStocksScreen(sector: sectors[i]),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SectorRow extends StatelessWidget {
  const _SectorRow({required this.sector, required this.onTap});

  final MarketIndex sector;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final double? percent = sector.changePercent;
    final Color tone = percent == null
        ? AppColors.muted
        : percent > 0
            ? AppColors.bullish
            : percent < 0
                ? AppColors.bearish
                : AppColors.muted;
    final Color soft = percent == null
        ? AppColors.background
        : percent > 0
            ? AppColors.bullishSoft
            : percent < 0
                ? AppColors.bearishSoft
                : AppColors.background;
    final String label = percent == null
        ? 'NO DATA'
        : percent > 0
            ? 'BULLISH'
            : percent < 0
                ? 'BEARISH'
                : 'FLAT';

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                sector.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
            ),
            Text(
              formatPercent(percent),
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: tone,
              ),
            ),
            const SizedBox(width: 8),
            SignalPill(label: label, color: tone, background: soft),
            Icon(Icons.chevron_right, size: 16, color: AppColors.muted),
          ],
        ),
      ),
    );
  }
}

class _IndexRow extends StatelessWidget {
  const _IndexRow({required this.index});

  final MarketIndex index;

  @override
  Widget build(BuildContext context) {
    final Color tone;
    if (!index.hasQuote) {
      tone = AppColors.muted;
    } else if (index.isUp) {
      tone = AppColors.bullish;
    } else if (index.isDown) {
      tone = AppColors.bearish;
    } else {
      tone = AppColors.muted;
    }

    return Row(
      children: <Widget>[
        Expanded(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  index.name,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${index.exchange} index',
                  style: TextStyle(fontSize: 10.5, color: AppColors.muted),
                ),
              ]),
        ),
        const SizedBox(width: 10),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            Text(
              formatPrice(index.lastPrice),
              style: TextStyle(
                fontSize: 15,
                height: 1.1,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 3),
            Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
              if (index.isUp || index.isDown)
                Icon(
                  index.isUp ? Icons.arrow_drop_up : Icons.arrow_drop_down,
                  size: 16,
                  color: tone,
                ),
              Text(
                index.hasQuote
                    ? '${formatSigned(index.change)} '
                        '(${formatPercent(index.changePercent)})'
                    : '—',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: tone,
                ),
              ),
            ]),
          ],
        ),
      ],
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label.toUpperCase(),
          style: TextStyle(
            fontSize: 9.5,
            letterSpacing: 0.6,
            color: AppColors.muted,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: AppColors.ink,
          ),
        ),
      ],
    );
  }
}
