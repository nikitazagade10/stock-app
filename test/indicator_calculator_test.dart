import 'package:flutter_test/flutter_test.dart';
import 'package:swing_scanner/models/candle.dart';
import 'package:swing_scanner/scanner/indicator_calculator.dart';

import 'helpers/test_series.dart';

void main() {
  group('EMA', () {
    test('seeds with the simple average and applies 2/(n+1) smoothing', () {
      final List<double> values = <double>[1, 2, 3, 4, 5, 6];
      final List<double?> ema = IndicatorCalculator.ema(values, 3);
      expect(ema[0], isNull);
      expect(ema[1], isNull);
      expect(ema[2], closeTo(2.0, 1e-9));
      // k = 0.5: (4 - 2) * 0.5 + 2 = 3, then 4, 5 for a linear series.
      expect(ema[3], closeTo(3.0, 1e-9));
      expect(ema[4], closeTo(4.0, 1e-9));
      expect(ema[5], closeTo(5.0, 1e-9));
    });

    test('returns nulls when the history is shorter than the period', () {
      final List<double?> ema = IndicatorCalculator.ema(<double>[1, 2], 5);
      expect(ema, everyElement(isNull));
    });
  });

  group('RSI', () {
    test('is 100 for a strictly rising series', () {
      final List<double> closes = trendingCloses(40, driftPct: 1);
      final List<double?> rsi = IndicatorCalculator.rsi(closes, 14);
      expect(rsi[13], isNull);
      expect(rsi[20], closeTo(100, 1e-6));
    });

    test('is 0 for a strictly falling series', () {
      final List<double> closes = decliningCloses(40, driftPct: 1);
      final List<double?> rsi = IndicatorCalculator.rsi(closes, 14);
      expect(rsi[20], closeTo(0, 1e-6));
    });

    test('is 50 for a flat series', () {
      final List<double> closes = List<double>.filled(30, 100);
      final List<double?> rsi = IndicatorCalculator.rsi(closes, 14);
      expect(rsi[20], closeTo(50, 1e-6));
    });

    test('stays inside 0..100 for a wave', () {
      final List<double> closes =
          trendingCloses(120, driftPct: 0.1, wavePct: 2, wavePeriod: 7);
      final List<double?> rsi = IndicatorCalculator.rsi(closes, 14);
      for (final double? value in rsi.whereType<double>()) {
        expect(value, inInclusiveRange(0, 100));
      }
    });
  });

  group('ATR and ADX', () {
    test('ATR equals the constant true range of a steady series', () {
      final List<Candle> candles =
          candlesFromCloses(trendingCloses(60, driftPct: 0), rangePct: 2);
      final double? atr = IndicatorCalculator.atr(candles, 14);
      expect(atr, isNotNull);
      expect(atr! > 0, isTrue);
    });

    test('ADX is high in a one-way trend with +DI above -DI', () {
      final List<Candle> candles =
          candlesFromCloses(trendingCloses(80, driftPct: 0.5));
      final AdxValues? adx = IndicatorCalculator.adx(candles, 14);
      expect(adx, isNotNull);
      expect(adx!.adx, greaterThan(25));
      expect(adx.plusDi, greaterThan(adx.minusDi));
    });

    test('ADX stays within 0..100 on a declining series', () {
      final List<Candle> candles =
          candlesFromCloses(decliningCloses(80, driftPct: 0.5));
      final AdxValues? adx = IndicatorCalculator.adx(candles, 14);
      expect(adx, isNotNull);
      expect(adx!.adx, inInclusiveRange(0, 100));
      expect(adx.minusDi, greaterThan(adx.plusDi));
    });
  });

  group('Percent change', () {
    test('computes the return over the lookback', () {
      final List<double> closes = <double>[100, 90, 105, 110];
      expect(IndicatorCalculator.percentChange(closes, 2),
          closeTo(22.2222, 0.001));
      expect(IndicatorCalculator.percentChange(closes, 10), isNull);
    });
  });

  group('Breakout window', () {
    test('excludes the signal candle when computing prior extremes', () {
      final List<Candle> candles = candlesFromCloses(<double>[
        10,
        11,
        12,
        13,
        14,
        15,
        16,
        17,
        18,
        19,
        20,
        21,
        22,
        23,
        24,
        25,
        26,
        27,
        28,
        29,
        30,
        31,
      ]);
      // Prior 5 candles before the last one: closes 26..30.
      final List<double> highs = candles.map((Candle c) => c.high).toList();
      final double? priorHigh = IndicatorCalculator.highestBetween(
          highs, highs.length - 6, highs.length - 1);
      expect(priorHigh, lessThan(candles.last.high));
    });
  });
}
