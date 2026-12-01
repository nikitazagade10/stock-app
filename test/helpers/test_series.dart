import 'dart:math' as math;

import 'package:swing_scanner/models/candle.dart';

/// Builds OHLC candles from a list of closes.
///
/// A candle's open is the previous close, the high/low extend the body by
/// [rangePct] / 2 percent, and volume comes from [volumes] (or [volume]).
List<Candle> candlesFromCloses(
  List<double> closes, {
  double volume = 1000000,
  List<double>? volumes,
  DateTime? endDate,
  double rangePct = 1.0,
}) {
  final DateTime end = endDate ?? DateTime(2026, 11, 25);
  final int count = closes.length;
  return List<Candle>.generate(count, (int i) {
    final double close = closes[i];
    final double open = i == 0 ? close * 0.998 : closes[i - 1];
    final double high =
        math.max(open, close) * (1 + rangePct / 200);
    final double low = math.min(open, close) * (1 - rangePct / 200);
    return Candle(
      timestamp: end.subtract(Duration(days: count - 1 - i)),
      open: open,
      high: high,
      low: low,
      close: close,
      volume: volumes != null && i < volumes.length ? volumes[i] : volume,
    );
  });
}

/// A gently rising series with a small wave, used for trend/score tests.
List<double> trendingCloses(
  int count, {
  double start = 100,
  double driftPct = 0.2,
  double wavePct = 0,
  int wavePeriod = 10,
}) {
  double price = start;
  final List<double> closes = <double>[];
  for (int i = 0; i < count; i++) {
    price *= 1 + driftPct / 100;
    if (wavePct > 0) {
      price += start * wavePct / 100 * math.sin(i * 2 * math.pi / wavePeriod);
    }
    closes.add(price);
  }
  return closes;
}

/// Falling series mirrored from [trendingCloses].
List<double> decliningCloses(
  int count, {
  double start = 500,
  double driftPct = 0.2,
  double wavePct = 0,
  int wavePeriod = 10,
}) {
  double price = start;
  final List<double> closes = <double>[];
  for (int i = 0; i < count; i++) {
    price *= 1 - driftPct / 100;
    if (wavePct > 0) {
      price -= start * wavePct / 100 * math.sin(i * 2 * math.pi / wavePeriod);
    }
    closes.add(price);
  }
  return closes;
}

/// A rising series that pulls back briefly and then breaks out with a volume
/// spike, so trend + breakout + volume can all be satisfied at once.
({List<double> closes, List<double> volumes}) breakoutSeries({
  int count = 260,
  double start = 200,
  double driftPct = 0.16,
  int pullbackDays = 3,
  double pullbackPct = 0.7,
  double breakoutPct = 3.5,
  double volume = 1200000,
  double breakoutVolumeMultiple = 1.8,
}) {
  final List<double> closes = <double>[];
  double price = start;
  final int trendDays = count - pullbackDays - 1;
  for (int i = 0; i < trendDays; i++) {
    price *= 1 + driftPct / 100;
    closes.add(price);
  }
  for (int i = 0; i < pullbackDays; i++) {
    price *= 1 - pullbackPct / 100;
    closes.add(price);
  }
  price *= 1 + breakoutPct / 100;
  closes.add(price);

  final List<double> volumes = List<double>.filled(count, volume);
  volumes[count - 1] = volume * breakoutVolumeMultiple;
  return (closes: closes, volumes: volumes);
}
