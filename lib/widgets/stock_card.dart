import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/scan_result.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import 'live_price.dart';

/// Candidate card: score ring, price, signal pills, trade levels and the main
/// indicator values for the setup.
class StockCard extends StatelessWidget {
  const StockCard({super.key, required this.result, this.onTap});

  final ScanResult result;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final bool isBuy = result.direction == ScanDirection.buy;
    final Color tone = isBuy ? AppColors.bullish : AppColors.bearish;
    final Color toneSoft =
        isBuy ? AppColors.bullishSoft : AppColors.bearishSoft;
    final TradeSetup? setup = result.setup;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  ScoreRing(score: result.score, color: tone),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          result.stock.displaySymbol,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.2,
                            color: AppColors.ink,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          result.stock.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              TextStyle(fontSize: 11, color: AppColors.muted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: <Widget>[
                      LivePrice(
                        ticker: result.stock.ticker,
                        fallback:
                            result.quote?.lastPrice ?? result.metrics['close'],
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      LiveChange(
                        ticker: result.stock.ticker,
                        fallback: result.quote?.changePercent,
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 5,
                children: <Widget>[
                  SignalPill(
                    label: result.statusLabel,
                    color: tone,
                    background: toneSoft,
                  ),
                  if (result.setupType != null)
                    SignalPill(
                      label: '${result.setupType!.toUpperCase()} SETUP',
                      color: AppColors.muted,
                      background: AppColors.background,
                    ),
                  if (result.marketRegime != null)
                    SignalPill(
                      label: 'NIFTY ${result.marketRegime!.toUpperCase()}',
                      color: AppColors.muted,
                      background: AppColors.background,
                    ),
                ],
              ),
              const SizedBox(height: 7),
              Text(
                'BUY ${result.buyScore ?? result.score}/100 · '
                'SELL ${result.sellScore ?? result.score}/100 · '
                '1H ${result.hourlyScore != null ? '${result.hourlyScore}/20' : !result.passesFilters ? 'skipped' : result.status == ScanStatus.watchlist ? 'pending' : 'not needed'}'
                '${result.passesFilters ? '' : ' · ${result.failedFilters.length} filter ${result.failedFilters.length == 1 ? 'fail' : 'fails'}'}',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: result.passesFilters ? AppColors.muted : AppColors.bearish,
                ),
              ),
              const SizedBox(height: 10),
              LevelPanel(
                setup: setup,
                tone: tone,
                positionSize: result.positionSize,
                riskAmount: result.riskAmount,
              ),
              const SizedBox(height: 10),
              IndicatorStrip(result: result, tone: tone),
              if (_note.isNotEmpty) ...<Widget>[
                const SizedBox(height: 9),
                Text(
                  _note,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.35,
                    color: AppColors.muted,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  Icon(Icons.schedule, size: 11, color: AppColors.muted),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      'Candles · ${formatDate(result.lastCandleDate)}',
                      style: TextStyle(fontSize: 10, color: AppColors.muted),
                    ),
                  ),
                  Icon(Icons.chevron_right, size: 16, color: AppColors.muted),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The strongest scored factor's explanation is the card's rationale line.
  String get _note {
    final List<ScoreFactor> scored = result.factors
        .where((ScoreFactor f) => f.note.trim().isNotEmpty)
        .toList()
      ..sort((ScoreFactor a, ScoreFactor b) => b.earned.compareTo(a.earned));
    if (scored.isEmpty) return '';
    return scored.first.note;
  }
}

/// Circular 0-100 score gauge with the number in the middle.
class ScoreRing extends StatelessWidget {
  const ScoreRing({
    super.key,
    required this.score,
    required this.color,
    this.size = 52,
  });

  /// `null` draws an empty ring with a dash (a symbol that has no score yet).
  final int? score;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final int? value = score;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RingPainter(
          progress: value == null ? 0 : value.clamp(0, 100) / 100,
          color: color,
          track: AppColors.divider,
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                value == null ? '—' : '$value',
                style: TextStyle(
                  fontSize: size * 0.30,
                  height: 1.0,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
              if (value != null)
                Text(
                  '/100',
                  style: TextStyle(
                    fontSize: size * 0.17,
                    height: 1.3,
                    color: AppColors.muted,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.progress,
    required this.color,
    required this.track,
  });

  final double progress;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final double stroke = size.shortestSide * 0.085;
    final Rect rect = Rect.fromLTWH(
      stroke / 2,
      stroke / 2,
      size.width - stroke,
      size.height - stroke,
    );
    final Paint base = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    final Paint arc = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, math.pi * 2, false, base);
    if (progress > 0) {
      canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * progress, false, arc);
    }
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.color != color ||
      oldDelegate.track != track;
}

/// Small uppercase pill used for the signal and score labels.
class SignalPill extends StatelessWidget {
  const SignalPill({
    super.key,
    required this.label,
    required this.color,
    required this.background,
  });

  final String label;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 8.8,
          letterSpacing: 0.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

/// Entry / stop / target / reward-risk strip in an inset panel.
class LevelPanel extends StatelessWidget {
  const LevelPanel({
    super.key,
    required this.setup,
    required this.tone,
    this.positionSize,
    this.riskAmount,
  });

  final TradeSetup? setup;
  final Color tone;
  final double? positionSize;
  final double? riskAmount;

  @override
  Widget build(BuildContext context) {
    final TradeSetup? s = setup;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              _Cell(
                label: 'ENTRY',
                value: s == null ? '—' : '₹${formatPrice(s.entry)}',
                sub: s?.entrySource,
              ),
              _Cell(
                label: 'STOP',
                value: s == null ? '—' : '₹${formatPrice(s.stop)}',
                sub: s == null ? null : _pct(s.stop, s.entry),
                subColor: AppColors.bearish,
              ),
              _Cell(
                label: 'TARGET 1',
                value: s == null ? '—' : '₹${formatPrice(s.target)}',
                sub: s == null ? null : _pct(s.target, s.entry),
                subColor: AppColors.bullish,
              ),
              _Cell(
                label: 'R:R',
                value: s == null ? '—' : '${s.rewardRisk.toStringAsFixed(1)}R',
                sub: 'reward / risk',
                subColor: AppColors.muted,
              ),
            ],
          ),
          if (s?.target2 != null || positionSize != null) ...<Widget>[
            const SizedBox(height: 7),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _Cell(
                  label: 'TARGET 2',
                  value: s?.target2 == null
                      ? '—'
                      : '₹${formatPrice(s?.target2)}',
                  sub: s?.target2 == null ? null : _pct(s!.target2!, s.entry),
                  subColor: AppColors.bullish,
                ),
                _Cell(
                  label: 'SIZE',
                  value: positionSize == null
                      ? '—'
                      : '${positionSize!.toStringAsFixed(0)} sh',
                  sub: 'risk-based',
                ),
                _Cell(
                  label: 'RISK',
                  value: riskAmount == null
                      ? '—'
                      : '₹${formatPrice(riskAmount)}',
                  sub: 'at the stop',
                ),
                const _Cell(label: '', value: ''),
              ],
            ),
          ],
        ],
      ),
    );
  }

  static String _pct(double level, double entry) {
    if (entry == 0) return '—';
    return formatPercent((level - entry) / entry * 100);
  }
}

class _Cell extends StatelessWidget {
  const _Cell({
    required this.label,
    required this.value,
    this.sub,
    this.subColor,
  });

  final String label;
  final String value;
  final String? sub;
  final Color? subColor;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: TextStyle(
              fontSize: 8.5,
              letterSpacing: 0.6,
              fontWeight: FontWeight.w600,
              color: AppColors.muted,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
          if (sub != null)
            Text(
              sub!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w600,
                color: subColor ?? AppColors.muted,
              ),
            ),
        ],
      ),
    );
  }
}

/// RSI / trend / relative strength / ADX in one quiet line.
class IndicatorStrip extends StatelessWidget {
  const IndicatorStrip({super.key, required this.result, required this.tone});

  final ScanResult result;
  final Color tone;

  @override
  Widget build(BuildContext context) {
    final Map<String, double> m = result.metrics;
    final bool isBuy = result.direction == ScanDirection.buy;
    return Wrap(
      spacing: 14,
      runSpacing: 6,
      children: <Widget>[
        _Item(label: 'RSI', value: _num(m['rsi'])),
        _Item(
          label: 'EMA trend',
          value: isBuy ? 'Bullish' : 'Bearish',
          color: tone,
        ),
        _Item(label: 'Rel vs Nifty', value: _signedPct(m['rsShort'])),
        _Item(label: 'ADX', value: _num(m['adx'])),
      ],
    );
  }

  static String _num(double? value) =>
      value == null ? '—' : value.toStringAsFixed(1);

  static String _signedPct(double? value) =>
      value == null ? '—' : '${formatSigned(value)}%';
}

class _Item extends StatelessWidget {
  const _Item({required this.label, required this.value, this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return RichText(
      text: TextSpan(
        children: <TextSpan>[
          TextSpan(
            text: '$label ',
            style: TextStyle(fontSize: 10, color: AppColors.muted),
          ),
          TextSpan(
            text: value,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: color ?? AppColors.ink,
            ),
          ),
        ],
      ),
    );
  }
}
