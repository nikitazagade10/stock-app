import 'package:material_ui/material_ui.dart';

import '../models/scan_result.dart';
import '../theme/app_theme.dart';

/// Shows the 100-point breakdown with a bar per factor.
class ScoreBreakdown extends StatelessWidget {
  const ScoreBreakdown({
    super.key,
    required this.factors,
    this.score,
  });

  final List<ScoreFactor> factors;
  final int? score;

  @override
  Widget build(BuildContext context) {
    final List<ScoreFactor> sorted = List<ScoreFactor>.of(factors)
      ..sort((ScoreFactor a, ScoreFactor b) => b.max.compareTo(a.max));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (score != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: <Widget>[
                Text(
                  '$score',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.navy,
                      ),
                ),
                const SizedBox(width: 4),
                Text(
                  '/ 100 technical score',
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: AppColors.muted),
                ),
              ],
            ),
          ),
        ...sorted.map((ScoreFactor factor) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Icon(
                        factor.passed
                            ? Icons.check_circle
                            : factor.earned > 0
                                ? Icons.adjust
                                : Icons.remove_circle_outline,
                        size: 15,
                        color: factor.passed
                            ? AppColors.bullish
                            : factor.earned > 0
                                ? AppColors.warning
                                : AppColors.muted,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          factor.label,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.navy,
                          ),
                        ),
                      ),
                      Text(
                        '${factor.earned}/${factor.max}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: factor.max == 0 ? 0 : factor.earned / factor.max,
                      minHeight: 5,
                      backgroundColor: AppColors.divider,
                      valueColor: AlwaysStoppedAnimation<Color>(factor.passed
                          ? AppColors.bullish
                          : factor.earned > 0
                              ? AppColors.warning
                              : AppColors.divider),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    factor.note,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.muted,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            )),
      ],
    );
  }
}
