import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/scan_result.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../widgets/live_price.dart';
import '../widgets/price_chart.dart';
import '../widgets/score_breakdown.dart';
import '../widgets/status_view.dart';
import '../widgets/stock_card.dart';

/// Detail view pushed from a stock card: signal, levels, rationale, factors.
class StockDetailScreen extends StatelessWidget {
  const StockDetailScreen({super.key, required this.result});

  final ScanResult result;

  @override
  Widget build(BuildContext context) {
    final AppState state = context.watch<AppState>();
    final bool isBuy = result.direction == ScanDirection.buy;
    final Color tone = isBuy ? AppColors.bullish : AppColors.bearish;
    final Color toneSoft =
        isBuy ? AppColors.bullishSoft : AppColors.bearishSoft;
    final TradeSetup? setup = result.setup;
    // Cached while the stock was scored: drawing the chart costs no API call.
    final chartCandles = state.chartCandlesFor(result.stock.ticker);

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
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              result.stock.displaySymbol,
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.2,
                                color: AppColors.ink,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              result.stock.displayName,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AppColors.muted,
                              ),
                            ),
                            const SizedBox(height: 10),
                            LivePrice(
                              ticker: result.stock.ticker,
                              fallback: result.quote?.lastPrice ??
                                  result.metrics['close'],
                              style: TextStyle(
                                fontSize: 24,
                                height: 1.1,
                                fontWeight: FontWeight.w800,
                                color: AppColors.ink,
                              ),
                            ),
                            const SizedBox(height: 2),
                            LiveQuoteLine(
                              ticker: result.stock.ticker,
                              fallbackPercent: result.quote?.changePercent,
                              fallbackAt: result.quote?.updatedAt,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      ScoreRing(score: result.score, color: tone, size: 64),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    runSpacing: 5,
                    children: <Widget>[
                      SignalPill(
                        label: result.statusLabel,
                        color: result.isStrong ? tone : AppColors.muted,
                        background:
                            result.isStrong ? toneSoft : AppColors.background,
                      ),
                      SignalPill(
                        label: 'BUY ${result.buyScore ?? result.score}',
                        color: AppColors.muted,
                        background: AppColors.background,
                      ),
                      SignalPill(
                        label: 'SELL ${result.sellScore ?? result.score}',
                        color: AppColors.muted,
                        background: AppColors.background,
                      ),
                      SignalPill(
                        label: result.hourlyScore == null
                            ? '1H PENDING'
                            : '1H ${result.hourlyScore}/20',
                        color: result.hourlyScore == null
                            ? AppColors.muted
                            : (result.hourlyScore! >= 15
                                ? tone
                                : AppColors.warning),
                        background: AppColors.background,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Market regime: ${result.marketRegime ?? 'unknown'}'
                    '${result.sector == null ? '' : ' · Sector: ${result.sector}'}'
                    '${result.sectorStrength == null ? '' : ' (${formatSigned(result.sectorStrength)} pts vs Nifty)'}'
                    '${result.marketBreadthPct == null ? '' : ' · Breadth ${result.marketBreadthPct!.toStringAsFixed(0)}%'}',
                    style: TextStyle(fontSize: 11, color: AppColors.muted),
                  ),
                  const SizedBox(height: 14),
                  LevelPanel(setup: setup, tone: tone),
                  const SizedBox(height: 10),
                  IndicatorStrip(result: result, tone: tone),
                  const SizedBox(height: 10),
                  Text(
                    _rationale,
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.4,
                      color: AppColors.muted,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: <Widget>[
                      Icon(Icons.schedule, size: 11, color: AppColors.muted),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          'Candles · ${formatDate(result.lastCandleDate)} · '
                          'scored ${formatDateTime(result.evaluatedAt)}',
                          style: TextStyle(
                            fontSize: 10,
                            color: AppColors.muted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Mandatory filters',
            subtitle: result.failedFilters.isEmpty
                ? 'All mandatory filters passed for this direction.'
                : '${result.failedFilters.length} filter(s) failed; the stock is not a qualified signal.',
            child: result.filters.isEmpty
                ? Text(
                    'Filters were not evaluated for this symbol.',
                    style: TextStyle(fontSize: 12, color: AppColors.muted),
                  )
                : Column(
                    children: result.filters
                        .map((FilterCheck filter) => Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Icon(
                                    filter.passed
                                        ? Icons.check_circle
                                        : Icons.cancel,
                                    size: 15,
                                    color: filter.passed
                                        ? AppColors.bullish
                                        : AppColors.bearish,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: <Widget>[
                                        Text(
                                          filter.label,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.ink,
                                          ),
                                        ),
                                        Text(
                                          filter.detail,
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: AppColors.muted,
                                            height: 1.35,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ))
                        .toList(),
                  ),
          ),
          if (result.hourlyScore != null || result.hourlyNote != null) ...<Widget>[
            const SizedBox(height: 12),
            SectionCard(
              title: '1H entry confirmation',
              subtitle: result.hourlyTimestamp == null
                  ? 'Completed hourly candles only.'
                  : 'Last completed 1H candle: ${formatDateTime(result.hourlyTimestamp)}',
              trailing: StatusPill(
                label: '${result.hourlyScore ?? 0}/20',
                color: (result.hourlyScore ?? 0) >= 15
                    ? AppColors.bullish
                    : AppColors.warning,
              ),
              child: result.hourlyFactors.isEmpty
                  ? Text(
                      result.hourlyNote ??
                          'No hourly confirmation was computed.',
                      style: TextStyle(fontSize: 12, color: AppColors.muted),
                    )
                  : ScoreBreakdown(factors: result.hourlyFactors),
            ),
          ],
          const SizedBox(height: 12),
          SectionCard(
            title: 'Chart',
            subtitle: 'Candles with EMA 20/50/200, volume and RSI 14, from the '
                'daily candles cached for this symbol.',
            child: chartCandles.isEmpty
                ? Text(
                    'No cached candles for this symbol yet. Run a scan to load them.',
                    style: TextStyle(fontSize: 12, color: AppColors.muted),
                  )
                : PriceChart(candles: chartCandles, tone: tone),
          ),
          if (result.warnings.isNotEmpty) ...<Widget>[
            const SizedBox(height: 12),
            SectionCard(
              title: 'Why this is not a qualified signal',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: result.warnings
                    .map((String warning) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Icon(Icons.info_outline,
                                  size: 14, color: AppColors.warning),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  warning,
                                  style: TextStyle(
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
            title: 'Score breakdown',
            subtitle: 'Each factor scores only what the data supports.',
            child: ScoreBreakdown(factors: result.factors, score: result.score),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: 'Indicative setup',
            subtitle:
                'Entry, stop and target are calculated levels, not an order.',
            child: setup == null
                ? Text(
                    'No valid setup: the risk distance or the measured move is not usable.',
                    style: TextStyle(fontSize: 12, color: AppColors.muted),
                  )
                : Column(
                    children: <Widget>[
                      _SetupRow(
                          label: 'Entry (signal close)',
                          value: formatPrice(setup.entry)),
                      _SetupRow(
                        label: 'Stop',
                        value: formatPrice(setup.stop),
                        color: AppColors.bearish,
                      ),
                      _SetupRow(
                        label: 'Target 1',
                        value: formatPrice(setup.target),
                        color: AppColors.bullish,
                      ),
                      if (setup.target2 != null)
                        _SetupRow(
                          label: 'Target 2',
                          value: formatPrice(setup.target2),
                          color: AppColors.bullish,
                        ),
                      _SetupRow(
                        label: 'Reward-to-risk',
                        value: '${setup.rewardRisk.toStringAsFixed(2)}R',
                      ),
                      _SetupRow(
                        label: 'Entry source',
                        value: setup.entrySource,
                      ),
                      _SetupRow(
                        label: 'Position size',
                        value: result.positionSize == null
                            ? 'below the risk budget'
                            : '${result.positionSize!.toStringAsFixed(0)} shares',
                      ),
                      _SetupRow(
                        label: 'Risk at stop',
                        value: result.riskAmount == null
                            ? '—'
                            : '₹${formatPrice(result.riskAmount)}',
                      ),
                      _SetupRow(
                        label: 'Maximum holding',
                        value: '${state.settings.maxHoldingDays} sessions',
                      ),
                      _SetupRow(
                          label: 'ATR(14)', value: formatPrice(setup.atr)),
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
                _SetupRow(
                    label: 'Close',
                    value: formatPrice(result.metrics['close'])),
                _SetupRow(
                  label: 'EMA20 / EMA50 / EMA200',
                  value: '${_num(result.metrics['emaShort'])} / '
                      '${_num(result.metrics['emaMedium'])} / '
                      '${_num(result.metrics['emaLong'])}',
                ),
                _SetupRow(
                  label: 'Breakout / breakdown level',
                  value: isBuy
                      ? formatPrice(result.metrics['priorHigh'])
                      : formatPrice(result.metrics['priorLow']),
                ),
                _SetupRow(label: 'RSI', value: _num(result.metrics['rsi'])),
                _SetupRow(label: 'ADX(14)', value: _num(result.metrics['adx'])),
                _SetupRow(
                  label: '+DI / -DI',
                  value:
                      '${_num(result.metrics['plusDi'])} / ${_num(result.metrics['minusDi'])}',
                ),
                _SetupRow(
                  label: 'MACD histogram',
                  value: result.metrics['macdHistogram'] == null
                      ? '—'
                      : result.metrics['macdHistogram']!.toStringAsFixed(2),
                  color: (result.metrics['macdHistogram'] ?? 0) >= 0
                      ? AppColors.bullish
                      : AppColors.bearish,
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
                _SetupRow(
                  label: 'Average traded value (20d)',
                  value: result.metrics['averageTradedValue'] == null
                      ? '—'
                      : '₹${formatPrice(result.metrics['averageTradedValue'])}',
                ),
                _SetupRow(
                  label: 'Data timestamp',
                  value: formatDateTime(result.dataTimestamp),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Card(
            color: AppColors.warningSoft,
            child: Padding(
              padding: const EdgeInsets.all(12),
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

  String get _rationale {
    final List<ScoreFactor> scored = result.factors
        .where((ScoreFactor f) => f.note.trim().isNotEmpty)
        .toList()
      ..sort((ScoreFactor a, ScoreFactor b) => b.earned.compareTo(a.earned));
    if (scored.isEmpty) {
      return result.statusLabel;
    }
    return scored.take(2).map((ScoreFactor f) => f.note).join(' ');
  }

  static String _num(double? value) =>
      value == null ? '—' : value.toStringAsFixed(1);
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
              style: TextStyle(fontSize: 12.5, color: AppColors.muted),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: color ?? AppColors.ink,
            ),
          ),
        ],
      ),
    );
  }
}
