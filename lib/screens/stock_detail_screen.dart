import 'package:material_ui/material_ui.dart';

import '../models/scan_result.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../widgets/score_breakdown.dart';
import '../widgets/status_view.dart';

/// Detail view pushed from a stock card: factor values, rationale and setup.
class StockDetailScreen extends StatelessWidget {
  const StockDetailScreen({super.key, required this.result});

  final ScanResult result;

  @override
  Widget build(BuildContext context) {
    final bool isBuy = result.direction == ScanDirection.buy;
    final Color tone = isBuy ? AppColors.bullish : AppColors.bearish;
    final TradeSetup? setup = result.setup;

    return Scaffold(
      appBar: AppBar(
        title: Text(result.stock.displaySymbol),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(28),
          child: Padding(
            padding: const EdgeInsets.only(left: 16, bottom: 10),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                result.stock.displayName,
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
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              formatPrice(result.quote?.lastPrice ??
                                  result.metrics['close']),
                              style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w700,
                                color: AppColors.navy,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              result.quote == null
                                  ? 'Last close from daily candles'
                                  : '${formatPercent(result.quote!.changePercent)} today · '
                                      'quoted ${formatClock(result.quote!.updatedAt)}',
                              style: TextStyle(
                                fontSize: 12,
                                color: (result.quote?.changePercent ?? 0) < 0
                                    ? AppColors.bearish
                                    : AppColors.bullish,
                              ),
                            ),
                          ],
                        ),
                      ),
                      StatusPill(
                        label: result.statusLabel,
                        color: tone,
                        background: isBuy
                            ? AppColors.bullishSoft
                            : AppColors.bearishSoft,
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Divider(),
                  const SizedBox(height: 12),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: _Fact(
                          label: 'Last session',
                          value: formatDate(result.lastCandleDate),
                        ),
                      ),
                      Expanded(
                        child: _Fact(
                          label: 'Scored at',
                          value: formatDateTime(result.evaluatedAt),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Daily completed candles only. The current, still-forming session is '
                    'excluded from the signal.',
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.muted.withValues(alpha: 0.9),
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Score breakdown',
            subtitle: 'Each factor scores only what the data supports.',
            child: ScoreBreakdown(factors: result.factors, score: result.score),
          ),
          if (result.warnings.isNotEmpty) ...<Widget>[
            const SizedBox(height: 12),
            SectionCard(
              title: 'Why this is not a strong signal',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: result.warnings
                    .map((String warning) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              const Icon(Icons.info_outline,
                                  size: 14, color: AppColors.warning),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  warning,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.muted,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ))
                    .toList(),
              ),
            ),
          ],
          const SizedBox(height: 12),
          SectionCard(
            title: 'Indicative setup',
            subtitle: 'Entry, stop and target are calculated levels, not an order.',
            child: setup == null
                ? const Text(
                    'No valid setup: the risk distance or the measured move is not usable.',
                    style: TextStyle(fontSize: 12, color: AppColors.muted),
                  )
                : Column(
                    children: <Widget>[
                      _SetupRow(label: 'Entry (signal close)', value: formatPrice(setup.entry)),
                      _SetupRow(
                        label: 'Stop',
                        value: formatPrice(setup.stop),
                        color: AppColors.bearish,
                      ),
                      _SetupRow(
                        label: 'Target',
                        value: formatPrice(setup.target),
                        color: AppColors.bullish,
                      ),
                      _SetupRow(
                        label: 'Reward-to-risk',
                        value: '${setup.rewardRisk.toStringAsFixed(2)}R',
                      ),
                      _SetupRow(label: 'ATR(14)', value: formatPrice(setup.atr)),
                      _SetupRow(
                        label: 'Measured move',
                        value: formatPrice(setup.range),
                      ),
                    ],
                  ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Indicator values',
            child: Column(
              children: <Widget>[
                _SetupRow(label: 'Close', value: formatPrice(result.metrics['close'])),
                _SetupRow(label: 'RSI', value: _num(result.metrics['rsi'])),
                _SetupRow(label: 'ADX(14)', value: _num(result.metrics['adx'])),
                _SetupRow(
                  label: '+DI / -DI',
                  value: '${_num(result.metrics['plusDi'])} / ${_num(result.metrics['minusDi'])}',
                ),
                _SetupRow(
                  label: 'Relative volume',
                  value: result.metrics['relativeVolume'] == null
                      ? '—'
                      : '${result.metrics['relativeVolume']!.toStringAsFixed(2)}x',
                ),
                _SetupRow(
                  label: 'Prior range',
                  value: '${formatPrice(result.metrics['priorLow'])} – '
                      '${formatPrice(result.metrics['priorHigh'])}',
                ),
                _SetupRow(
                  label: 'RS vs Nifty (20d / 60d)',
                  value: '${formatSigned(result.metrics['rsShort'])} / '
                      '${formatSigned(result.metrics['rsLong'])} pts',
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Card(
            color: AppColors.warningSoft,
            child: const Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'This is a technical ranking, not a probability or guarantee of profit. '
                'The app is analysis-only: it cannot place, modify or cancel orders.',
                style: TextStyle(
                  fontSize: 11.5,
                  color: AppColors.warning,
                  height: 1.4,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _num(double? value) =>
      value == null ? '—' : value.toStringAsFixed(1);
}

class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value});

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

class _SetupRow extends StatelessWidget {
  const _SetupRow({required this.label, required this.value, this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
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
              fontWeight: FontWeight.w600,
              color: color ?? AppColors.navy,
            ),
          ),
        ],
      ),
    );
  }
}
