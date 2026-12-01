import 'package:material_ui/material_ui.dart';

import '../models/scan_result.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';

/// Compact candidate card: price, score, direction and the main reasons.
class StockCard extends StatelessWidget {
  const StockCard({super.key, required this.result, this.onTap});

  final ScanResult result;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final bool isBuy = result.direction == ScanDirection.buy;
    final Color tone = isBuy ? AppColors.bullish : AppColors.bearish;
    final Color toneSoft = isBuy ? AppColors.bullishSoft : AppColors.bearishSoft;
    final List<ScoreFactor> reasons = result.factors
        .where((ScoreFactor f) => f.passed)
        .take(3)
        .toList();

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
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
                        Row(
                          children: <Widget>[
                            Text(
                              result.stock.displaySymbol,
                              style: const TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.navy,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: toneSoft,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                result.direction.shortLabel,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: tone,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          result.stock.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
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
                        formatPrice(result.quote?.lastPrice ??
                            result.metrics['close']),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppColors.navy,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        formatPercent(result.quote?.changePercent),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: (result.quote?.changePercent ?? 0) < 0
                              ? AppColors.bearish
                              : AppColors.bullish,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 12),
                  Container(
                    width: 46,
                    height: 46,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: toneSoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Text(
                          '${result.score}',
                          style: TextStyle(
                            fontSize: 16,
                            height: 1.0,
                            fontWeight: FontWeight.w800,
                            color: tone,
                          ),
                        ),
                        Text(
                          '/100',
                          style: TextStyle(
                            fontSize: 9,
                            color: tone.withValues(alpha: 0.8),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (reasons.isNotEmpty) ...<Widget>[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: reasons
                      .map((ScoreFactor f) => _ReasonChip(label: f.label))
                      .toList(),
                ),
              ],
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  const Icon(Icons.schedule, size: 12, color: AppColors.muted),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      'Data ${formatDate(result.lastCandleDate)} · '
                      'scored ${formatClock(result.evaluatedAt)}',
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: AppColors.muted,
                      ),
                    ),
                  ),
                  if (result.setup != null)
                    Text(
                      'R:R ${result.setup!.rewardRisk.toStringAsFixed(1)}',
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.muted,
                      ),
                    ),
                  const Icon(Icons.chevron_right, size: 16, color: AppColors.muted),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReasonChip extends StatelessWidget {
  const _ReasonChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.divider),
      ),
      child: Text(
        label,
        style: const TextStyle(fontSize: 10.5, color: AppColors.muted),
      ),
    );
  }
}
