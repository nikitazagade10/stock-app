import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/scan_result.dart';
import '../models/scanner_settings.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../widgets/status_view.dart';

/// Tab 1: market status, Nifty trend, candidate counts and refresh.
class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final AppState state = context.watch<AppState>();
    final bool scanning = state.isScanning;
    final ScannerSettings settings = state.settings;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Swing Scanner'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Refresh scan',
            onPressed: scanning ? null : () => context.read<AppState>().refreshScan(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => context.read<AppState>().refreshScan(),
        child: ListView(
          padding: const EdgeInsets.only(bottom: 28),
          children: <Widget>[
            _SummaryHeader(state: state),
            if (scanning)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    LinearProgressIndicator(
                      value: state.scanProgress == 0 ? null : state.scanProgress,
                      minHeight: 6,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      state.scanStage ?? 'Scanning…',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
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
                        const Icon(Icons.report_gmailerrorred,
                            color: AppColors.bearish, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            state.lastError!,
                            style: const TextStyle(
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
                  color: state.isConnected ? AppColors.bullish : AppColors.bearish,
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
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.muted,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: <Widget>[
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
                      ],
                    ),
                    if (state.lastScan != null &&
                        state.lastScan!.benchmarkLastSession != null) ...<Widget>[
                      const SizedBox(height: 10),
                      Text(
                        'Benchmark session: ${formatDate(state.lastScan!.benchmarkLastSession)} · '
                        'Daily candles only',
                        style: const TextStyle(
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
                    ? 'Tap Refresh Scan to fetch daily candles from FYERS and score '
                        'the configured universe. Results appear in Buy & Sell List.'
                    : 'Connect to FYERS in Settings, then tap Refresh Scan.',
                action: OutlinedButton(
                  onPressed: () => context.read<AppState>().refreshScan(),
                  child: const Text('Try a scan'),
                ),
              ),
            if (state.lastScan != null) ...<Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: SectionCard(
                  title: 'Latest scan',
                  subtitle:
                      '${state.lastScan!.results.length} symbols evaluated · '
                      '${state.lastScan!.errors.length} skipped',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      _Row(
                        label: 'Strong buy candidates',
                        value: '${state.buyCandidates.length}',
                        color: AppColors.bullish,
                      ),
                      const SizedBox(height: 8),
                      _Row(
                        label: 'Strong sell / exit-watch',
                        value: '${state.sellCandidates.length}',
                        color: AppColors.bearish,
                      ),
                      const SizedBox(height: 8),
                      _Row(
                        label: 'Below threshold (watch)',
                        value: '${state.nearMisses.length}',
                        color: AppColors.warning,
                      ),
                      if (state.lastScan!.errors.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 12),
                        const Text(
                          'Skipped symbols',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.navy,
                          ),
                        ),
                        const SizedBox(height: 4),
                        ...state.lastScan!.errors.entries.take(5).map(
                              (MapEntry<String, String> entry) => Text(
                                '${entry.key}: ${entry.value}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppColors.muted,
                                  height: 1.4,
                                ),
                              ),
                            ),
                      ],
                    ],
                  ),
                ),
              ),
              if (state.nearMisses.isNotEmpty) ...<Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: SectionCard(
                    title: 'Near-threshold stocks',
                    subtitle:
                        '${state.nearMisses.length} scored below ${settings.minScore} — tap for details.',
                    child: ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: state.nearMisses.length > 20
                          ? 20
                          : state.nearMisses.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 6),
                      itemBuilder: (BuildContext context, int index) {
                        final ScanResult result = state.nearMisses[index];
                        return _NearMissRow(result: result);
                      },
                    ),
                  ),
                ),
              ]
              else ...<Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Card(
                    color: AppColors.warningSoft,
                    child: const Padding(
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
            ],
          ],
        ),
      ),
    );
  }
}

class _NearMissRow extends StatelessWidget {
  const _NearMissRow({required this.result});

  final ScanResult result;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${result.stock.displaySymbol} · score ${result.score} · '
              '${result.direction == ScanDirection.buy ? "buy" : "sell"} setup',
            ),
            duration: const Duration(seconds: 3),
          ),
        );
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                result.stock.displaySymbol,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.navy,
                ),
              ),
            ),
            Text(
              '${result.score}',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: result.score >= 50
                    ? AppColors.warning
                    : AppColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryHeader extends StatelessWidget {
  const _SummaryHeader({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final int buys = state.buyCandidates.length;
    final int sells = state.sellCandidates.length;
    final String marketStatus = state.lastScan?.marketStatus?.label ??
        (state.isConnected ? 'Status unavailable' : 'Not connected');
    final String trend = state.lastScan?.marketTrendLabel ?? 'No benchmark data yet';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 22),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: <Color>[AppColors.navy, AppColors.navyDeep],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(24),
          bottomRight: Radius.circular(24),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              StatusPill(
                label: marketStatus,
                color: marketStatus == 'Market open'
                    ? AppColors.bullish
                    : Colors.white,
                background: marketStatus == 'Market open'
                    ? AppColors.bullishSoft
                    : Colors.white.withValues(alpha: 0.12),
                icon: Icons.storefront_outlined,
              ),
              const SizedBox(width: 8),
              StatusPill(
                label: 'Analysis only',
                color: Colors.white,
                background: Colors.white.withValues(alpha: 0.12),
                icon: Icons.shield_outlined,
              ),
            ],
          ),
          const SizedBox(height: 18),
          const Text(
            'Nifty 50 trend filter',
            style: TextStyle(
              fontSize: 11.5,
              letterSpacing: 0.4,
              color: Colors.white70,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            trend,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: Colors.white,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: <Widget>[
              Expanded(
                child: _CountTile(
                  label: 'Strong buy',
                  value: buys,
                  color: AppColors.bullishSoft,
                  textColor: AppColors.bullish,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _CountTile(
                  label: 'Strong sell',
                  value: sells,
                  color: AppColors.bearishSoft,
                  textColor: AppColors.bearish,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CountTile extends StatelessWidget {
  const _CountTile({
    required this.label,
    required this.value,
    required this.color,
    required this.textColor,
  });

  final String label;
  final int value;
  final Color color;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: textColor.withValues(alpha: 0.85),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '$value',
            style: TextStyle(
              fontSize: 26,
              height: 1.0,
              fontWeight: FontWeight.w800,
              color: textColor,
            ),
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value, required this.color});

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: color,
          ),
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
          style: const TextStyle(
            fontSize: 9.5,
            letterSpacing: 0.6,
            color: AppColors.muted,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: AppColors.navy,
          ),
        ),
      ],
    );
  }
}
