import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/scan_result.dart';
import '../models/stock.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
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
    final Color toneSoft = isBuy ? AppColors.bullishSoft : AppColors.bearishSoft;
    final TradeSetup? setup = result.setup;
    // The streamed price wins, then the scan-time quote, then the candle close.
    final StockQuote? live = state.liveQuoteFor(result.stock.ticker);
    final double? close =
        live?.lastPrice ?? result.quote?.lastPrice ?? result.metrics['close'];
    final double? change = live?.changePercent ?? result.quote?.changePercent;
    final DateTime? quotedAt = live?.updatedAt ?? result.quote?.updatedAt;
    final bool hasQuote = live != null || result.quote != null;
    final String quoteSource = live != null ? 'live' : 'quoted';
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
                            Text(
                              '₹${formatPrice(close)}',
                              style: TextStyle(
                                fontSize: 24,
                                height: 1.1,
                                fontWeight: FontWeight.w800,
                                color: AppColors.ink,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              hasQuote
                                  ? '${formatPercent(change)} today · '
                                      '$quoteSource ${formatClock(quotedAt)}'
                                  : 'Last close from daily candles',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: (change ?? 0) < 0
                                    ? AppColors.bearish
                                    : AppColors.bullish,
                              ),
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
                        label: isBuy
                            ? 'STRONG BUY CANDIDATE'
                            : 'STRONG SELL CANDIDATE',
                        color: tone,
                        background: toneSoft,
                      ),
                      SignalPill(
                        label: result.isStrong ? 'SIGNAL' : 'NO SIGNAL',
                        color: result.isStrong ? tone : AppColors.muted,
                        background: result.isStrong
                            ? toneSoft
                            : AppColors.background,
                      ),
                      SignalPill(
                        label: 'SCORE ${result.score}',
                        color: AppColors.muted,
                        background: AppColors.background,
                      ),
                    ],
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
              title: 'Why this is not a strong signal',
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
            subtitle: 'Entry, stop and target are calculated levels, not an order.',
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
                _SetupRow(
                    label: 'Close', value: formatPrice(result.metrics['close'])),
                _SetupRow(label: 'RSI', value: _num(result.metrics['rsi'])),
                _SetupRow(label: 'ADX(14)', value: _num(result.metrics['adx'])),
                _SetupRow(
                  label: '+DI / -DI',
                  value:
                      '${_num(result.metrics['plusDi'])} / ${_num(result.metrics['minusDi'])}',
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
