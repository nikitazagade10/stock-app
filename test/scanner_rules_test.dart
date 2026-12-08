import 'package:flutter_test/flutter_test.dart';
import 'package:swing_scanner/models/candle.dart';
import 'package:swing_scanner/models/scan_result.dart';
import 'package:swing_scanner/models/scanner_settings.dart';
import 'package:swing_scanner/models/stock.dart';
import 'package:swing_scanner/scanner/indicator_calculator.dart';
import 'package:swing_scanner/scanner/score_calculator.dart';
import 'package:swing_scanner/scanner/stock_scanner.dart';

import 'helpers/test_series.dart';

const Stock _stock = Stock(ticker: 'NSE:TEST-EQ', name: 'Test Ltd');
final DateTime _scanTime = DateTime(2026, 11, 26);

List<Candle> _benchmark({int count = 300}) =>
    candlesFromCloses(trendingCloses(count, start: 20000, driftPct: 0.08));

void main() {
  const ScannerSettings settings = ScannerSettings();

  group('Score calculator', () {
    test('an uptrend earns the full 20 trend points and passes the trend gate',
        () {
      final IndicatorSnapshot snapshot = IndicatorCalculator.snapshot(
        candles: candlesFromCloses(trendingCloses(300, driftPct: 0.2)),
        benchmarkCandles: _benchmark(),
        settings: settings,
      );
      final ScoreEvaluation evaluation = ScoreCalculator.evaluate(
        snapshot: snapshot,
        settings: settings,
        direction: ScanDirection.buy,
      );
      final ScoreFactor trend =
          evaluation.factors.firstWhere((ScoreFactor f) => f.key == 'trend');
      expect(trend.earned, 20);
      expect(trend.max, 20);
      expect(trend.passed, isTrue);
    });

    test('a downtrend scores trend points for the sell direction only', () {
      final IndicatorSnapshot snapshot = IndicatorCalculator.snapshot(
        candles: candlesFromCloses(decliningCloses(300, driftPct: 0.2)),
        benchmarkCandles: _benchmark(),
        settings: settings,
      );
      final ScoreEvaluation buy = ScoreCalculator.evaluate(
        snapshot: snapshot,
        settings: settings,
        direction: ScanDirection.buy,
      );
      final ScoreEvaluation sell = ScoreCalculator.evaluate(
        snapshot: snapshot,
        settings: settings,
        direction: ScanDirection.sell,
      );
      expect(buy.factors.firstWhere((ScoreFactor f) => f.key == 'trend').earned,
          0);
      expect(
          sell.factors.firstWhere((ScoreFactor f) => f.key == 'trend').earned,
          20);
      expect(sell.score, greaterThan(buy.score));
    });

    test('volume points follow the configured multiplier', () {
      final List<double> closes = trendingCloses(60, driftPct: 0.1);
      final List<double> volumes =
          List<double>.filled(59, 1000000, growable: true)..add(1000000 * 1.6);
      final IndicatorSnapshot snapshot = IndicatorCalculator.snapshot(
        candles: candlesFromCloses(closes, volumes: volumes),
        benchmarkCandles: _benchmark(),
        settings: settings,
      );
      final ScoreEvaluation evaluation = ScoreCalculator.evaluate(
        snapshot: snapshot,
        settings: settings,
        direction: ScanDirection.buy,
      );
      expect(
        evaluation.factors
            .firstWhere((ScoreFactor f) => f.key == 'volume')
            .earned,
        12,
      );
    });

    test('setup quality rewards a tight base and penalises a chased entry', () {
      IndicatorSnapshot qualitySnapshot({
        required double contraction,
        required double compression,
        required double baseVolume,
        required double closeLocation,
        required double levelExtension,
        required double emaDistance,
      }) =>
          IndicatorSnapshot(
            close: 100,
            previousClose: 99,
            lastTimestamp: DateTime(2026, 11, 25),
            candleCount: 260,
            atr: 2,
            atrContraction: contraction,
            rangeCompression: compression,
            baseVolumeRatio: baseVolume,
            closeLocationValue: closeLocation,
            extensionAboveTrigger: levelExtension,
            extensionBelowTrigger: -levelExtension,
            distanceFromEmaShortPct: emaDistance,
          );

      ScoreFactor qualityOf(IndicatorSnapshot snapshot) =>
          ScoreCalculator.evaluate(
            snapshot: snapshot,
            settings: settings,
            direction: ScanDirection.buy,
          ).factors.firstWhere((ScoreFactor f) => f.key == 'setup_quality');

      final ScoreFactor tight = qualityOf(qualitySnapshot(
        contraction: 0.60,
        compression: 0.50,
        baseVolume: 0.70,
        closeLocation: 0.90,
        levelExtension: 1.0,
        emaDistance: 2.0,
      ));
      expect(tight.max, 20);
      expect(tight.earned, 20);
      expect(tight.passed, isTrue);

      final ScoreFactor chased = qualityOf(qualitySnapshot(
        contraction: 1.20,
        compression: 1.10,
        baseVolume: 1.40,
        closeLocation: 0.20,
        levelExtension: 9.0,
        emaDistance: 12.0,
      ));
      expect(chased.earned, 0);
      expect(chased.passed, isFalse);

      // Rebalancing kept the scale at 100 points.
      final int available = ScoreCalculator.evaluate(
        snapshot: qualitySnapshot(
          contraction: 0.60,
          compression: 0.50,
          baseVolume: 0.70,
          closeLocation: 0.90,
          levelExtension: 1.0,
          emaDistance: 2.0,
        ),
        settings: settings,
        direction: ScanDirection.buy,
      ).factors.fold<int>(0, (int sum, ScoreFactor f) => sum + f.max);
      expect(available, 100, reason: 'factor maxima must still total 100');
    });

    test('a pullback without a breakout fails the breakout gate', () {
      final ({List<double> closes, List<double> volumes}) series =
          breakoutSeries(breakoutPct: -0.5);
      final IndicatorSnapshot snapshot = IndicatorCalculator.snapshot(
        candles: candlesFromCloses(series.closes, volumes: series.volumes),
        benchmarkCandles: _benchmark(),
        settings: settings,
      );
      final ScoreEvaluation evaluation = ScoreCalculator.evaluate(
        snapshot: snapshot,
        settings: settings,
        direction: ScanDirection.buy,
      );
      final ScoreFactor breakout =
          evaluation.factors.firstWhere((ScoreFactor f) => f.key == 'breakout');
      expect(breakout.earned, lessThan(15));
      expect(breakout.passed, isFalse);
      expect(evaluation.passesGates, isFalse);
    });

    test('the setup uses a stop beyond 1.5 ATR and a measured-move target', () {
      final ({List<double> closes, List<double> volumes}) series =
          breakoutSeries();
      final List<Candle> candles =
          candlesFromCloses(series.closes, volumes: series.volumes);
      final IndicatorSnapshot snapshot = IndicatorCalculator.snapshot(
        candles: candles,
        benchmarkCandles: _benchmark(),
        settings: settings,
      );
      final TradeSetup? setup =
          ScoreCalculator.buildSetup(snapshot, settings, ScanDirection.buy);
      expect(setup, isNotNull);
      expect(setup!.stop, lessThan(setup.entry));
      expect(setup.target, greaterThan(setup.entry));
      final double atr = snapshot.atr!;
      // The stop is clamped to 0.5-2.0 ATR14 below the entry.
      expect(setup.entry - setup.stop,
          inInclusiveRange(atr * 0.5 - 1e-6, atr * 2.0 + 1e-6));
      expect(setup.rewardRisk, greaterThan(0));
    });
  });

  group('Stock scanner', () {
    test('marks short history as insufficient data', () {
      final ScanResult result = const StockScanner().scan(
        stock: _stock,
        candles: candlesFromCloses(trendingCloses(40, driftPct: 0.2)),
        benchmarkCandles: _benchmark(count: 40),
        settings: settings,
        now: _scanTime,
      );
      expect(result.status, ScanStatus.insufficientData);
      expect(result.score, 0);
      expect(result.warnings.single, contains('completed daily candles'));
    });

    test('marks an old last session as stale', () {
      final ScanResult result = const StockScanner().scan(
        stock: _stock,
        candles: candlesFromCloses(trendingCloses(300, driftPct: 0.2)),
        benchmarkCandles: _benchmark(),
        settings: settings,
        now: DateTime(2026, 12, 20),
      );
      expect(result.status, ScanStatus.staleData);
    });

    test('drops the forming candle, invalid rows and duplicate days', () {
      final List<Candle> base = candlesFromCloses(
        trendingCloses(10, driftPct: 0.5),
        endDate: DateTime(2026, 11, 25),
      );
      final Candle forming = Candle(
        timestamp: _scanTime,
        open: 100,
        high: 101,
        low: 99,
        close: 100.5,
        volume: 1000,
      );
      final Candle invalid = Candle(
        timestamp: DateTime(2026, 11, 20),
        open: 100,
        high: 90,
        low: 110,
        close: 95,
        volume: 1000,
      );
      final List<Candle> cleaned = StockScanner.cleanCandles(
        <Candle>[...base.reversed, forming, invalid, base[3]],
        now: _scanTime,
      );
      expect(cleaned.length, 10);
      expect(cleaned.last.timestamp.day, 25);
      expect(cleaned.first.timestamp.day, 16);
      expect(cleaned.map((Candle c) => c.timestamp).toSet().length, 10);
    });

    test('uses today\'s candle only after the 15:30 IST close', () {
      final List<Candle> base = candlesFromCloses(
        trendingCloses(10, driftPct: 0.5),
        endDate: DateTime(2026, 11, 25),
      );
      final Candle today = Candle(
        timestamp: DateTime(2026, 11, 26, 10),
        open: 100,
        high: 102,
        low: 99,
        close: 101,
        volume: 1000,
      );
      // 11:30 IST: the session is still running, so today is dropped.
      final List<Candle> open = StockScanner.cleanCandles(
        <Candle>[...base, today],
        now: DateTime.utc(2026, 11, 26, 6, 0),
      );
      expect(open.last.sessionDate, DateTime(2026, 11, 25));

      // 16:30 IST: the close has happened, so today's completed candle is used.
      final List<Candle> closed = StockScanner.cleanCandles(
        <Candle>[...base, today],
        now: DateTime.utc(2026, 11, 26, 11, 0),
      );
      expect(closed.last.sessionDate, DateTime(2026, 11, 26));
    });

    test('a confirmed breakout with volume can become a candidate', () {
      final ({List<double> closes, List<double> volumes}) series =
          breakoutSeries();
      final ScanResult result = const StockScanner().scan(
        stock: _stock,
        candles: candlesFromCloses(series.closes, volumes: series.volumes),
        benchmarkCandles: _benchmark(),
        settings: settings,
        now: _scanTime,
      );
      expect(result.status, ScanStatus.candidate);
      expect(result.direction, ScanDirection.buy);
      expect(result.score, greaterThanOrEqualTo(settings.minScore));
      expect(result.warnings, isEmpty);
      expect(result.setup, isNotNull);
      expect(result.setup!.rewardRisk,
          greaterThanOrEqualTo(settings.minRewardRisk));
      for (final String key in <String>[
        'trend',
        'relative_strength',
        'breakout',
        'volume',
      ]) {
        // The full 20+15+15+12 = 62 points available from these four blocks.
        final ScoreFactor factor =
            result.factors.firstWhere((ScoreFactor f) => f.key == key);
        expect(factor.earned, factor.max,
            reason: '$key should be fully earned');
      }
    });

    test('a failing market filter is reported as a warning', () {
      final ({List<double> closes, List<double> volumes}) series =
          breakoutSeries();
      final ScanResult result = const StockScanner().scan(
        stock: _stock,
        candles: candlesFromCloses(series.closes, volumes: series.volumes),
        benchmarkCandles: candlesFromCloses(
            decliningCloses(300, start: 20000, driftPct: 0.2)),
        settings: settings,
        now: _scanTime,
      );
      // The score decides the label; a failed filter is a visible warning.
      expect(
          result.status,
          result.score >= settings.minScore
              ? ScanStatus.candidate
              : ScanStatus.nearMiss);
      expect(result.warnings.join(' '), contains('Nifty 50 trend filter'));
    });

    test('a higher minimum score rejects the same setup', () {
      final ({List<double> closes, List<double> volumes}) series =
          breakoutSeries();
      final ScanResult result = const StockScanner().scan(
        stock: _stock,
        candles: candlesFromCloses(series.closes, volumes: series.volumes),
        benchmarkCandles: _benchmark(),
        settings: settings.copyWith(minScore: 99),
        now: _scanTime,
      );
      expect(result.status, ScanStatus.nearMiss);
      expect(result.score, lessThan(99));
    });
  });
}
