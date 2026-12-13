import '../models/scanner_settings.dart';

/// Position size and the risk it puts at stake.
class PositionPlan {
  const PositionPlan({
    required this.quantity,
    required this.riskPerShare,
    required this.riskAmount,
    required this.notional,
    this.reason,
  });

  final double quantity;
  final double riskPerShare;
  final double riskAmount;
  final double notional;

  /// Why the plan is unusable, when it is.
  final String? reason;

  bool get isValid => quantity >= 1 && reason == null;
}

/// Risk-based position sizing.
///
/// Quantity = (equity x risk%) / |entry - stop|, rounded down to whole shares.
/// The score never changes the size: only equity, risk percentage and the stop
/// distance do.
class PositionSizer {
  const PositionSizer._();

  static PositionPlan size({
    required ScannerSettings settings,
    required double? entry,
    required double? stop,
  }) {
    if (entry == null || stop == null || entry <= 0) {
      return const PositionPlan(
        quantity: 0,
        riskPerShare: 0,
        riskAmount: 0,
        notional: 0,
        reason: 'No entry and stop are available.',
      );
    }
    final double riskPerShare = (entry - stop).abs();
    if (riskPerShare <= 0) {
      return const PositionPlan(
        quantity: 0,
        riskPerShare: 0,
        riskAmount: 0,
        notional: 0,
        reason: 'Entry and stop are the same price.',
      );
    }
    final double budget = settings.accountEquity * settings.riskPerTradePct / 100;
    final double raw = budget / riskPerShare;
    final double quantity = raw.floorToDouble();
    if (quantity < 1) {
      return PositionPlan(
        quantity: 0,
        riskPerShare: riskPerShare,
        riskAmount: 0,
        notional: 0,
        reason: 'The per-share risk is larger than the per-trade risk budget '
            '(₹${budget.toStringAsFixed(0)}).',
      );
    }
    return PositionPlan(
      quantity: quantity,
      riskPerShare: riskPerShare,
      riskAmount: quantity * riskPerShare,
      notional: quantity * entry,
    );
  }
}
