import 'package:flutter_test/flutter_test.dart';
import 'package:swing_scanner/models/candle.dart';
import 'package:swing_scanner/models/scan_result.dart';
import 'package:swing_scanner/models/scanner_settings.dart';
import 'package:swing_scanner/risk/position_sizing.dart';
import 'package:swing_scanner/risk/trade_costs.dart';
import 'package:swing_scanner/scanner/hourly_confirmation.dart';
import 'package:swing_scanner/scanner/indicator_calculator.dart';
import 'package:swing_scanner/scanner/score_calculator.dart';
import 'package:swing_scanner/scanner/stock_scanner.dart';
import 'package:swing_scanner/scanner/v4_weights.dart';

import 'helpers/test_series.dart';

/// A snapshot with every V4 input set, so each test can change one thing.
IndicatorSnapshot snapshot({
  double close = 100,
  double? emaShort = 98,
  double? emaMedium = 96,
  double? emaLong = 90,
  bool emaShortRising = true,
  bool emaMediumRising = true,
  bool emaShortFalling = false,
  bool emaMediumFalling = false,
  double? rsi = 60,
  double? adx = 30,
  bool adxRising = true,
  double plusDi = 30,
  double minusDi = 15,
  double? atr = 1,
  double? relativeVolume = 2.2,
  double? averageVolume = 1000000,
  double? averageTradedValue = 100000000,
  bool abnormalVolumeSpike = false,
  double? priorHigh = 99.6,
  double? priorLow = 95,
  double? swingLow = 98,
  double? swingHigh = 101,
  double? structureHigh = 110,
  double? structureLow = 90,
  double? rsShort = 4,
  double? rsLong = 6,
  double? atrContraction = 0.8,
  double? rangeCompression = 0.7,
  double? baseVolumeRatio = 0.8,
  double? closeLocationValue = 0.9,
  double? distanceFromEmaShortPct = 2,
  String benchmarkRegime = 'bullish',
}) {
  final double? extensionAbove = priorHigh == null
      ? null
      : (close - priorHigh) / priorHigh * 100;
  final double? extensionBelow = priorLow == null
      ? null
      : (priorLow - close) / priorLow * 100;
  return IndicatorSnapshot(
    close: close,
    previousClose: close - 0.5,
    lastTimestamp: DateTime(2026, 12, 11),
    candleCount: 260,
    emaShort: emaShort,
    emaMedium: emaMedium,
    emaLong: emaLong,
    emaShortRising: emaShortRising,
    emaMediumRising: emaMediumRising,
    emaShortFalling: emaShortFalling,
    emaMediumFalling: emaMediumFalling,
    rsi: rsi,
    adx: adx == null
        ? null
        : AdxValues(adx: adx, plusDi: plusDi, minusDi: minusDi),
    adxRising: adxRising,
    macd: const MacdValues(macd: 1.2, signal: 0.8, histogram: 0.4),
    atr: atr,
    averageVolume: averageVolume,
    relativeVolume: relativeVolume,
    averageTradedValue: averageTradedValue,
    abnormalVolumeSpike: abnormalVolumeSpike,
    priorHigh: priorHigh,
    priorLow: priorLow,
    rangeHigh: priorHigh,
    rangeLow: priorLow,
    swingLow: swingLow,
    swingHigh: swingHigh,
    structureHigh: structureHigh,
    structureLow: structureLow,
    rsShort: rsShort,
    rsLong: rsLong,
    atrContraction: atrContraction,
    rangeCompression: rangeCompression,
    baseVolumeRatio: baseVolumeRatio,
    closeLocationValue: closeLocationValue,
    extensionAboveTrigger: extensionAbove,
    extensionBelowTrigger: extensionBelow,
    distanceFromEmaShortPct: distanceFromEmaShortPct,
    benchmarkBullish: benchmarkRegime == 'bullish',
    benchmarkBearish: benchmarkRegime == 'bearish',
    benchmarkRegime: benchmarkRegime,
  );
}

void main() {
  const ScannerSettings settings = ScannerSettings();

  group('V4 weights', () {
    test('the seven blocks total 100 points', () {
      expect(V4Weights.trendMax, 20);
      expect(V4Weights.relativeStrengthMax, 15);
      expect(V4Weights.breakoutMax, 15);
      expect(V4Weights.volumeMax, 12);
      expect(V4Weights.momentumMax, 12);
      expect(V4Weights.qualityMax, 16);
      expect(V4Weights.rewardRiskMax, 10);
      expect(V4Weights.totalMax, 100);
    });
  });

  group('V4 daily BUY score', () {
    test('a fully aligned setup scores 100 and passes every filter', () {
      final ScoreEvaluation evaluation = ScoreCalculator.evaluate(
        snapshot: snapshot(),
        settings: settings,
        direction: ScanDirection.buy,
      );
      expect(evaluation.score, 100);
      expect(evaluation.passesFilters, isTrue,
          reason: evaluation.failedFilterDetails.join(' | '));
      expect(evaluation.setup, isNotNull);
      expect(evaluation.setup!.rewardRisk, greaterThanOrEqualTo(2.0));
      expect(evaluation.factors.fold<int>(0, (int s, ScoreFactor f) => s + f.max),
          100);
    });

    test('a high score cannot pass a failed mandatory filter', () {
      final ScoreEvaluation evaluation = ScoreCalculator.evaluate(
        snapshot: snapshot(benchmarkRegime: 'bearish'),
        settings: settings,
        direction: ScanDirection.buy,
      );
      expect(evaluation.score, greaterThanOrEqualTo(80));
      expect(evaluation.passesFilters, isFalse);
      expect(
        evaluation.failedFilters.map((FilterCheck f) => f.key),
        contains('market_regime'),
      );
      expect(
        StockScanner.classify(
          chosen: evaluation,
          settings: settings,
          hourlyRequired: false,
          hourlyAvailable: false,
          hourlyConfirmed: true,
        ),
        ScanStatus.nearMiss,
      );
    });

    test('a strong score without 1H confirmation is only a watchlist signal',
        () {
      final ScoreEvaluation evaluation = ScoreCalculator.evaluate(
        snapshot: snapshot(),
        settings: settings,
        direction: ScanDirection.buy,
      );
      expect(
        StockScanner.classify(
          chosen: evaluation,
          settings: settings,
          hourlyRequired: true,
          hourlyAvailable: false,
          hourlyConfirmed: false,
        ),
        ScanStatus.watchlist,
      );
      expect(
        StockScanner.classify(
          chosen: evaluation,
          settings: settings,
          hourlyRequired: true,
          hourlyAvailable: true,
          hourlyConfirmed: true,
        ),
        ScanStatus.candidate,
      );
    });

    test('a score below the watchlist band is rejected', () {
      final ScoreEvaluation evaluation = ScoreCalculator.evaluate(
        snapshot: snapshot(
          rsi: 80,
          adx: 10,
          adxRising: false,
          plusDi: 10,
          minusDi: 30,
          relativeVolume: 1.0,
          rsShort: -1,
          rsLong: -2,
          atrContraction: 1.2,
          rangeCompression: 1.1,
          baseVolumeRatio: 1.4,
          closeLocationValue: 0.2,
          distanceFromEmaShortPct: 12,
        ),
        settings: settings,
        direction: ScanDirection.buy,
      );
      expect(evaluation.score, lessThan(settings.minScoreWatchlist));
      expect(
        StockScanner.classify(
          chosen: evaluation,
          settings: settings,
          hourlyRequired: false,
          hourlyAvailable: false,
          hourlyConfirmed: true,
        ),
        ScanStatus.nearMiss,
      );
    });

    test('relative strength uses the documented point bands', () {
      int points(double short, double long) => ScoreCalculator.evaluate(
            snapshot: snapshot(rsShort: short, rsLong: long),
            settings: settings,
            direction: ScanDirection.buy,
          ).factors.firstWhere((ScoreFactor f) => f.key == 'relative_strength').earned;

      expect(points(3.5, 5.5), 15);
      expect(points(2, 4), 11);
      expect(points(0.5, 1), 5);
      expect(points(-1, -1), 0);
    });

    test('reward-to-risk follows the 2.0 / 2.2 / 2.5 / 3.0 bands', () {
      int rrPoints(double structureHigh) => ScoreCalculator.evaluate(
            snapshot: snapshot(structureHigh: structureHigh),
            settings: settings,
            direction: ScanDirection.buy,
          ).factors.firstWhere((ScoreFactor f) => f.key == 'reward_risk').earned;

      // Entry 100, stop 97.5 => 2.5 risk. Target is the 120-day structure high.
      expect(rrPoints(105), 6); // 2.0R
      expect(rrPoints(105.6), 8); // 2.24R
      expect(rrPoints(106.3), 9); // 2.52R
      expect(rrPoints(107.6), 10); // 3.04R
    });

    test('the structure stop sits beyond the swing and the broken level', () {
      final ScoreEvaluation evaluation = ScoreCalculator.evaluate(
        snapshot: snapshot(),
        settings: settings,
        direction: ScanDirection.buy,
      );
      final TradeSetup setup = evaluation.setup!;
      expect(setup.stop, lessThan(98));
      expect(setup.entry, 100);
      expect(setup.entrySource, 'daily close');
      expect(setup.target, 110);
      expect(setup.target2, greaterThan(setup.target));
    });

    test('a stop wider than the configured maximum is rejected', () {
      final ScoreEvaluation evaluation = ScoreCalculator.evaluate(
        snapshot: snapshot(swingLow: 80, atr: 1),
        settings: settings,
        direction: ScanDirection.buy,
      );
      expect(evaluation.setup, isNull);
      expect(
        evaluation.failedFilters.map((FilterCheck f) => f.key),
        contains('reward_risk'),
      );
    });
  });

  group('V4 daily SELL score', () {
    IndicatorSnapshot bearish() => snapshot(
          close: 100,
          emaShort: 102,
          emaMedium: 105,
          emaLong: 110,
          emaShortRising: false,
          emaMediumRising: false,
          emaShortFalling: true,
          emaMediumFalling: true,
          rsi: 40,
          plusDi: 12,
          minusDi: 30,
          priorHigh: 110,
          priorLow: 100.4,
          swingLow: 95,
          swingHigh: 101,
          structureHigh: 120,
          structureLow: 90,
          rsShort: -4,
          rsLong: -6,
          closeLocationValue: 0.1,
          distanceFromEmaShortPct: -2,
          benchmarkRegime: 'bearish',
        );

    test('mirrored evidence scores the sell side and passes its filters', () {
      final ScoreEvaluation evaluation = ScoreCalculator.evaluate(
        snapshot: bearish(),
        settings: settings,
        direction: ScanDirection.sell,
      );
      expect(evaluation.score, greaterThanOrEqualTo(80));
      expect(evaluation.passesFilters, isTrue,
          reason: evaluation.failedFilterDetails.join(' | '));
      expect(evaluation.setup, isNotNull);
      expect(evaluation.setup!.stop, greaterThan(100));
      expect(evaluation.setup!.target, lessThan(100));
    });

    test('the sell score is not 100 minus the buy score', () {
      final IndicatorSnapshot mixed = snapshot();
      final int buy = ScoreCalculator.evaluate(
        snapshot: mixed,
        settings: settings,
        direction: ScanDirection.buy,
      ).score;
      final int sell = ScoreCalculator.evaluate(
        snapshot: mixed,
        settings: settings,
        direction: ScanDirection.sell,
      ).score;
      expect(sell, isNot(100 - buy));
    });
  });

  group('Position sizing', () {
    test('sizes from equity and stop distance, rounded down', () {
      final PositionPlan plan = PositionSizer.size(
        settings: settings,
        entry: 100,
        stop: 95,
      );
      // 0.5% of 100,000 = 500 risk; 500 / 5 = 100 shares.
      expect(plan.quantity, 100);
      expect(plan.riskAmount, 500);
      expect(plan.notional, 10000);
      expect(plan.isValid, isTrue);
    });

    test('returns an unusable plan when one share exceeds the risk budget', () {
      final PositionPlan plan = PositionSizer.size(
        settings: settings.copyWith(accountEquity: 1000),
        entry: 100,
        stop: 90,
      );
      expect(plan.quantity, 0);
      expect(plan.isValid, isFalse);
      expect(plan.reason, isNotNull);
    });
  });

  group('Transaction costs', () {
    test('charges both legs, STT on the sell side and slippage', () {
      final CostBreakdown costs = TradeCosts.estimate(
        entry: 100,
        exit: 110,
        quantity: 100,
        direction: ScanDirection.buy,
        settings: settings,
      );
      expect(costs.turnover, closeTo(21000, 1e-6));
      expect(costs.brokerage, 40);
      expect(costs.stt, closeTo(11, 1e-6));
      expect(costs.slippage, closeTo(10.5, 1e-6));
      expect(costs.total, greaterThan(60));
      expect(costs.percentOfTurnover, greaterThan(0));
    });

    test('net R is lower than gross R after costs', () {
      final double net = TradeCosts.netR(
        entry: 100,
        exit: 110,
        stop: 95,
        quantity: 100,
        direction: ScanDirection.buy,
        settings: settings,
      );
      expect(net, lessThan(2.0));
      expect(net, greaterThan(1.5));
    });
  });

  group('setup quality entry distance', () {
    ScoreFactor qualityAt(double? distanceFromEmaShortPct) {
      final ScoreEvaluation evaluation = ScoreCalculator.evaluate(
        snapshot: snapshot(
          priorHigh: 95,
          distanceFromEmaShortPct: distanceFromEmaShortPct,
          atrContraction: 1.2,
          rangeCompression: 1.2,
          baseVolumeRatio: 1.2,
          closeLocationValue: 0.5,
        ),
        settings: const ScannerSettings(),
        direction: ScanDirection.buy,
      );
      return evaluation.factors
          .firstWhere((ScoreFactor f) => f.key == 'setup_quality');
    }

    test('a breakout 6% above EMA20 keeps the entry-near-EMA points', () {
      expect(qualityAt(6).earned, 3);
      expect(qualityAt(8).earned, 3);
    });

    test('a breakout 9% above EMA20 loses them', () {
      expect(qualityAt(9).earned, 0);
    });
  });

  group('momentum points follow the filter bands', () {
    int momentumEarned({
      double? rsi = 60,
      double adx = 30,
      bool adxRising = true,
    }) {
      final ScoreEvaluation evaluation = ScoreCalculator.evaluate(
        snapshot: snapshot(rsi: rsi, adx: adx, adxRising: adxRising),
        settings: const ScannerSettings(),
        direction: ScanDirection.buy,
      );
      return evaluation.factors
          .firstWhere((ScoreFactor f) => f.key == 'momentum')
          .earned;
    }

    test('an RSI inside the allowed band keeps its points', () {
      expect(momentumEarned(rsi: 60), 12);
      expect(momentumEarned(rsi: 72), 12);
    });

    test('a strong breakout close at RSI 76-80 keeps its RSI points', () {
      expect(momentumEarned(rsi: 76), 12);
      expect(momentumEarned(rsi: 80), 12);
    });

    test('an RSI above the allowed band scores no RSI points', () {
      expect(momentumEarned(rsi: 82), 9);
    });

    test('ADX points follow the ADX filter, not the rising flag', () {
      expect(momentumEarned(adx: 32, adxRising: false), 12);
      expect(momentumEarned(adx: 21, adxRising: false), 12);
    });
  });

  group('volatility band', () {
    FilterCheck volatilityCheck({double? atr = 2, double close = 100}) {
      final ScoreEvaluation evaluation = ScoreCalculator.evaluate(
        snapshot: snapshot(atr: atr, close: close),
        settings: const ScannerSettings(),
        direction: ScanDirection.buy,
      );
      return evaluation.filters
          .firstWhere((FilterCheck f) => f.key == 'volatility');
    }

    test('a normal swing range passes', () {
      expect(volatilityCheck(atr: 2).passed, isTrue);
      expect(volatilityCheck(atr: 7).passed, isTrue);
    });

    test('a stock that is too quiet or too wild fails', () {
      expect(volatilityCheck(atr: 0.5).passed, isFalse);
      expect(volatilityCheck(atr: 9).passed, isFalse);
    });

    test('the band can be switched off', () {
      final ScoreEvaluation evaluation = ScoreCalculator.evaluate(
        snapshot: snapshot(atr: 0.5),
        settings: const ScannerSettings(volatilityFilterEnabled: false),
        direction: ScanDirection.buy,
      );
      expect(
        evaluation.filters.firstWhere((FilterCheck f) => f.key == 'volatility').passed,
        isTrue,
      );
    });
  });

  group('1H confirmation', () {
    List<Candle> hourlySeries({
      int count = 130,
      double driftPct = 0.05,
      double volume = 100000,
    }) {
      final DateTime start = DateTime(2026, 12, 1, 9, 15);
      final List<Candle> candles = <Candle>[];
      double price = 100;
      for (int i = 0; i < count; i++) {
        price *= 1 + driftPct / 100;
        final double open = price * 0.999;
        candles.add(Candle(
          timestamp: start.add(Duration(hours: i)),
          open: open,
          high: price * 1.001,
          low: open * 0.999,
          close: price,
          volume: volume,
        ));
      }
      return candles;
    }

    test('drops still-forming hourly candles', () {
      final List<Candle> candles = hourlySeries(count: 5);
      final DateTime now = candles.last.timestamp.add(const Duration(minutes: 30));
      final List<Candle> clean = HourlyConfirmation.cleanHourly(candles, now: now);
      expect(clean.length, 4);
    });

    test('reports insufficient hourly history instead of guessing', () {
      final HourlyEvaluation evaluation = HourlyConfirmation.evaluate(
        candles: hourlySeries(count: 20),
        direction: ScanDirection.buy,
        settings: settings,
      );
      expect(evaluation.score, 0);
      expect(evaluation.meets(settings: settings, direction: ScanDirection.buy),
          isFalse);
      expect(evaluation.reasons.single, contains('60 completed hourly candles'));
    });

    test('a rising hourly series aligns the EMAs for a BUY', () {
      final HourlyEvaluation evaluation = HourlyConfirmation.evaluate(
        candles: hourlySeries(),
        direction: ScanDirection.buy,
        settings: settings,
        now: DateTime(2026, 12, 20),
      );
      expect(evaluation.emaAligned, isTrue);
      expect(evaluation.lastClose, isNotNull);
      expect(evaluation.factors.length, 6);
      expect(evaluation.score, inInclusiveRange(0, 20));
    });

    test('meets() requires a usable series and the 15/20 score', () {
      final DateTime stamp = DateTime(2026, 12, 6, 14);
      HourlyEvaluation evaluation({required int score, DateTime? at}) =>
          HourlyEvaluation(
            score: score,
            factors: const <ScoreFactor>[],
            emaAligned: score >= 15,
            priceActionPassed: score >= 15,
            reasons: const <String>[],
            lastClose: 100,
            lastTimestamp: at,
          );

      expect(
          evaluation(score: 14, at: stamp)
              .meets(settings: settings, direction: ScanDirection.buy),
          isFalse);
      expect(
          evaluation(score: 15, at: stamp)
              .meets(settings: settings, direction: ScanDirection.buy),
          isTrue);
      // No completed candle means no confirmation, whatever the score says.
      expect(
          evaluation(score: 18)
              .meets(settings: settings, direction: ScanDirection.buy),
          isFalse);
      expect(
          evaluation(score: 15, at: stamp).meets(
              settings: settings.copyWith(minHourlyScore: 16),
              direction: ScanDirection.buy),
          isFalse);
    });

    test('a 15/20 hourly bar confirms without the EMA and price-action blocks', () {
      final HourlyEvaluation evaluation = HourlyEvaluation(
        score: 15,
        factors: const <ScoreFactor>[],
        emaAligned: false,
        priceActionPassed: false,
        reasons: <String>[],
        lastClose: 100,
        lastTimestamp: DateTime(2026, 12, 6, 14),
      );
      expect(evaluation.meets(settings: settings, direction: ScanDirection.buy),
          isTrue);
    });
  });

  group('setup quality base', () {
    test('the breakout bar does not count against the base ATR', () {
      // 80 quiet sessions, then one wide breakout candle.
      final List<double> closes = <double>[
        for (int i = 0; i < 80; i++) 100 + i * 0.05,
        110,
      ];
      final List<Candle> candles = candlesFromCloses(closes, rangePct: 0.4);
      final Candle signal = candles.last;
      candles[candles.length - 1] = Candle(
        timestamp: signal.timestamp,
        open: signal.open,
        high: signal.close * 1.02,
        low: signal.open * 0.99,
        close: signal.close,
        volume: signal.volume,
      );

      final IndicatorSnapshot evaluation = IndicatorCalculator.snapshot(
        candles: candles,
        benchmarkCandles: candles,
        settings: const ScannerSettings(),
      );
      final double? baseAtr = IndicatorCalculator.atr(
          candles.sublist(0, candles.length - 1), 14);
      final double? atrWithSignal = IndicatorCalculator.atr(candles, 14);
      expect(baseAtr, isNotNull);
      expect(atrWithSignal, greaterThan(baseAtr!));
      expect(evaluation.atrContraction, isNotNull);

      // The ratio uses the quiet base, so the breakout bar does not inflate it.
      expect(
        evaluation.atrContraction!,
        lessThan(atrWithSignal! / baseAtr),
      );
      expect(evaluation.atrContraction!, lessThan(1.1));
    });
  });
}
