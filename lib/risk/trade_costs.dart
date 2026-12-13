import '../models/scanner_settings.dart';
import '../models/scan_result.dart';

/// Estimated charges and slippage for one round trip.
class CostBreakdown {
  const CostBreakdown({
    required this.brokerage,
    required this.stt,
    required this.exchange,
    required this.sebi,
    required this.gst,
    required this.stampDuty,
    required this.slippage,
    required this.turnover,
  });

  final double brokerage;
  final double stt;
  final double exchange;
  final double sebi;
  final double gst;
  final double stampDuty;
  final double slippage;

  /// Buy value + sell value.
  final double turnover;

  double get total =>
      brokerage + stt + exchange + sebi + gst + stampDuty + slippage;

  double get percentOfTurnover => turnover <= 0 ? 0 : total / turnover * 100;
}

/// NSE cash delivery cost model, configurable in Settings.
///
/// Slippage is applied as a loss on both legs, so gross prices stay untouched
/// and the cost is explicit. STT and stamp duty are side-specific.
class TradeCosts {
  const TradeCosts._();

  static CostBreakdown estimate({
    required double entry,
    required double exit,
    required double quantity,
    required ScanDirection direction,
    required ScannerSettings settings,
  }) {
    final double buyValue = direction == ScanDirection.buy
        ? entry * quantity
        : exit * quantity;
    final double sellValue = direction == ScanDirection.buy
        ? exit * quantity
        : entry * quantity;
    final double turnover = buyValue + sellValue;
    if (turnover <= 0) {
      return const CostBreakdown(
        brokerage: 0,
        stt: 0,
        exchange: 0,
        sebi: 0,
        gst: 0,
        stampDuty: 0,
        slippage: 0,
        turnover: 0,
      );
    }
    final double brokerage = settings.brokeragePerOrder * 2;
    final double stt = sellValue * settings.sttPct / 100;
    final double exchange = turnover * settings.exchangeChargePct / 100;
    final double sebi = turnover * settings.sebiChargePct / 100;
    final double gst =
        (brokerage + exchange + sebi) * settings.gstPct / 100;
    final double stampDuty = buyValue * settings.stampDutyPct / 100;
    final double slippage = turnover * settings.slippageBps / 10000;
    return CostBreakdown(
      brokerage: brokerage,
      stt: stt,
      exchange: exchange,
      sebi: sebi,
      gst: gst,
      stampDuty: stampDuty,
      slippage: slippage,
      turnover: turnover,
    );
  }

  /// Executable entry/exit after slippage. The fill is always worse than the
  /// planned price, for both directions.
  static ({double entry, double exit}) withSlippage({
    required double entry,
    required double exit,
    required ScanDirection direction,
    required ScannerSettings settings,
  }) {
    final double factor = settings.slippageBps / 10000;
    if (direction == ScanDirection.buy) {
      return (entry: entry * (1 + factor), exit: exit * (1 - factor));
    }
    return (entry: entry * (1 - factor), exit: exit * (1 + factor));
  }

  /// Net result in R after costs, for one trade.
  static double netR({
    required double entry,
    required double exit,
    required double stop,
    required double quantity,
    required ScanDirection direction,
    required ScannerSettings settings,
  }) {
    final double riskPerShare = (entry - stop).abs();
    if (riskPerShare <= 0 || quantity <= 0) return 0;
    final double move = direction == ScanDirection.buy ? exit - entry : entry - exit;
    final double grossR = move / riskPerShare;
    final CostBreakdown costs = estimate(
      entry: entry,
      exit: exit,
      quantity: quantity,
      direction: direction,
      settings: settings,
    );
    return grossR - costs.total / (riskPerShare * quantity);
  }
}
