import 'package:flutter_test/flutter_test.dart';
import 'package:swing_scanner/models/candle.dart';
import 'package:swing_scanner/models/scan_result.dart';
import 'package:swing_scanner/models/scanner_settings.dart';
import 'package:swing_scanner/models/stock.dart';
import 'package:swing_scanner/risk/trade_costs.dart';
import 'package:swing_scanner/scanner/hourly_confirmation.dart';
import 'package:swing_scanner/scanner/market_context.dart';

import 'helpers/test_series.dart';

void main() {
  group('Settings persistence', () {
    test('every V4 field survives an encode/decode round trip', () {
      const ScannerSettings settings = ScannerSettings(
        minScoreStrong: 82,
        minScoreWatchlist: 72,
        minScoreWeak: 62,
        hourlyConfirmationEnabled: false,
        minHourlyScore: 16,
        liquidityEnabled: false,
        minAverageTradedValue: 75000000,
        riskPerTradePct: 0.75,
        maxOpenPositions: 4,
        maxPortfolioRiskPct: 2,
        maxHoldingDays: 8,
        accountEquity: 250000,
        marketFilterEnabled: true,
        sectorFilterEnabled: true,
        trailingAtrMultiple: 2.5,
        slippageBps: 8,
      );
      final ScannerSettings? decoded =
          ScannerSettings.decode(settings.encode());
      expect(decoded, isNotNull);
      expect(decoded!.minScoreStrong, 82);
      expect(decoded.minScoreWatchlist, 72);
      expect(decoded.minScoreWeak, 62);
      expect(decoded.minScore, 82);
      expect(decoded.hourlyConfirmationEnabled, isFalse);
      expect(decoded.minHourlyScore, 16);
      expect(decoded.liquidityEnabled, isFalse);
      expect(decoded.minAverageTradedValue, 75000000);
      expect(decoded.riskPerTradePct, 0.75);
      expect(decoded.maxOpenPositions, 4);
      expect(decoded.maxPortfolioRiskPct, 2);
      expect(decoded.maxHoldingDays, 8);
      expect(decoded.accountEquity, 250000);
      expect(decoded.marketFilterEnabled, isTrue);
      expect(decoded.sectorFilterEnabled, isTrue);
      expect(decoded.trailingAtrMultiple, 2.5);
      expect(decoded.slippageBps, 8);
    });

    test('validation rejects an inverted score ladder and unsafe risk', () {
      final List<String> errors = const ScannerSettings()
          .copyWith(
            minScoreStrong: 60,
            minScoreWatchlist: 80,
            minScoreWeak: 85,
            riskPerTradePct: 0,
            maxOpenPositions: 0,
            accountEquity: 0,
          )
          .validate();
      expect(errors.join(' '), contains('Strong-candidate minimum score'));
      expect(errors.join(' '), contains('Watchlist score'));
      expect(errors.join(' '), contains('Risk per trade'));
      expect(errors.join(' '), contains('Maximum open positions'));
      expect(errors.join(' '), contains('Account equity'));
    });
  });

  group('ScanResult persistence', () {
    test('keeps filters, hourly score, levels and size', () {
      final ScanResult result = ScanResult(
        stock: const Stock(ticker: 'NSE:TEST-EQ', name: 'Test Ltd'),
        status: ScanStatus.candidate,
        direction: ScanDirection.buy,
        score: 86,
        factors: const <ScoreFactor>[
          ScoreFactor(
            key: 'trend',
            label: 'Trend strength',
            earned: 20,
            max: 20,
            note: 'Above all EMAs.',
            passed: true,
          ),
        ],
        lastCandleDate: DateTime(2026, 12, 11),
        evaluatedAt: DateTime(2026, 12, 11, 16),
        buyScore: 86,
        sellScore: 21,
        filters: const <FilterCheck>[
          FilterCheck(
            key: 'volume',
            label: 'Volume',
            passed: true,
            detail: '2.1x average',
          ),
        ],
        hourlyScore: 16,
        hourlyTimestamp: DateTime(2026, 12, 12, 10),
        hourlyNote: '1H confirmation 16/20.',
        setup: const TradeSetup(
          entry: 100,
          stop: 97.5,
          target: 110,
          target2: 112.5,
          atr: 1,
          range: 10,
          entrySource: 'confirmed 1H close',
        ),
        positionSize: 200,
        riskAmount: 500,
        marketRegime: 'bullish',
        marketBreadthPct: 62,
        sector: 'NIFTY IT',
        sectorStrength: 2.4,
        dataTimestamp: DateTime(2026, 12, 11),
      );
      final ScanResult? decoded = ScanResult.fromJson(result.toJson());
      expect(decoded, isNotNull);
      expect(decoded!.status, ScanStatus.candidate);
      expect(decoded.statusLabel, 'STRONG CANDIDATE');
      expect(decoded.buyScore, 86);
      expect(decoded.sellScore, 21);
      expect(decoded.filters.single.passed, isTrue);
      expect(decoded.hourlyScore, 16);
      expect(decoded.hourlyTimestamp, DateTime(2026, 12, 12, 10));
      expect(decoded.setup!.target2, 112.5);
      expect(decoded.setup!.entrySource, 'confirmed 1H close');
      expect(decoded.positionSize, 200);
      expect(decoded.riskAmount, 500);
      expect(decoded.marketRegime, 'bullish');
      expect(decoded.marketBreadthPct, 62);
      expect(decoded.sector, 'NIFTY IT');
      expect(decoded.sectorStrength, 2.4);
      expect(decoded.dataTimestamp, DateTime(2026, 12, 11));
      expect(decoded.passesFilters, isTrue);
    });

    test('labels every status for the dashboard', () {
      ScanResult withStatus(ScanStatus status, ScanDirection direction) =>
          ScanResult(
            stock: const Stock(ticker: 'NSE:TEST-EQ', name: 'Test'),
            status: status,
            direction: direction,
            score: 80,
            factors: const <ScoreFactor>[],
            lastCandleDate: DateTime(2026, 12, 11),
            evaluatedAt: DateTime(2026, 12, 11),
          );
      expect(withStatus(ScanStatus.watchlist, ScanDirection.buy).statusLabel,
          'WATCHLIST');
      expect(withStatus(ScanStatus.watchlist, ScanDirection.sell).statusLabel,
          'WATCHLIST');
      expect(withStatus(ScanStatus.candidate, ScanDirection.sell).statusLabel,
          'STRONG SELL');
      expect(withStatus(ScanStatus.nearMiss, ScanDirection.buy).statusLabel,
          'NOT A SIGNAL YET');
      expect(
          withStatus(ScanStatus.insufficientData, ScanDirection.buy).statusLabel,
          'INSUFFICIENT DATA');
    });
  });

  group('Market context', () {
    test('reads the Nifty regime from completed candles', () {
      expect(
        MarketContext.regime(candlesFromCloses(trendingCloses(120))),
        'bullish',
      );
      expect(
        MarketContext.regime(candlesFromCloses(decliningCloses(120))),
        'bearish',
      );
      expect(MarketContext.regime(const <Candle>[]), 'unknown');
    });

    test('breadth is the share of scored stocks above EMA50', () {
      ScanResult stock(double close, double ema50) => ScanResult(
            stock: Stock(ticker: 'NSE:X$close-EQ', name: 'X'),
            status: ScanStatus.nearMiss,
            direction: ScanDirection.buy,
            score: 50,
            factors: const <ScoreFactor>[],
            lastCandleDate: DateTime(2026, 12, 11),
            evaluatedAt: DateTime(2026, 12, 11),
            metrics: <String, double>{'close': close, 'emaMedium': ema50},
          );
      final double? breadth = MarketContext.breadth(<ScanResult>[
        stock(110, 100),
        stock(90, 100),
        stock(120, 100),
      ]);
      expect(breadth, closeTo(200 / 3, 1e-9));
      expect(MarketContext.breadth(const <ScanResult>[]), isNull);
    });

    test('sector strength compares the sector with Nifty', () {
      final double? strong = MarketContext.sectorStrength(
        sectorCandles: candlesFromCloses(trendingCloses(120, driftPct: 0.3)),
        benchmarkCandles: candlesFromCloses(trendingCloses(120, driftPct: 0.05)),
      );
      final double? weak = MarketContext.sectorStrength(
        sectorCandles: candlesFromCloses(decliningCloses(120, driftPct: 0.3)),
        benchmarkCandles: candlesFromCloses(trendingCloses(120, driftPct: 0.05)),
      );
      expect(strong, greaterThan(0));
      expect(weak, lessThan(0));
      expect(
        MarketContext.sectorStrength(
          sectorCandles: const <Candle>[],
          benchmarkCandles: const <Candle>[],
        ),
        isNull,
      );
    });
  });

  group('Costs and hourly volume', () {
    test('slippage always makes the fill worse', () {
      final ({double entry, double exit}) buy = TradeCosts.withSlippage(
        entry: 100,
        exit: 110,
        direction: ScanDirection.buy,
        settings: const ScannerSettings(),
      );
      expect(buy.entry, greaterThan(100));
      expect(buy.exit, lessThan(110));
      final ({double entry, double exit}) sell = TradeCosts.withSlippage(
        entry: 100,
        exit: 90,
        direction: ScanDirection.sell,
        settings: const ScannerSettings(),
      );
      expect(sell.entry, lessThan(100));
      expect(sell.exit, greaterThan(90));
    });

    test('hourly volume is compared with the same time-of-day slot', () {
      final DateTime start = DateTime.utc(2026, 12, 1, 4, 0);
      final List<Candle> candles = <Candle>[];
      double price = 100;
      for (int day = 0; day < 10; day++) {
        for (int slot = 0; slot < 6; slot++) {
          final bool last = day == 9 && slot == 5;
          price *= 1.0005;
          candles.add(Candle(
            timestamp: start.add(Duration(days: day, hours: slot)),
            open: price * 0.999,
            high: price * 1.001,
            low: price * 0.998,
            close: price,
            volume: last ? 150000 : 100000,
          ));
        }
      }
      final HourlyEvaluation evaluation = HourlyConfirmation.evaluate(
        candles: candles,
        direction: ScanDirection.buy,
        settings: const ScannerSettings(),
        now: start.add(const Duration(days: 11)),
      );
      final ScoreFactor volume = evaluation.factors
          .firstWhere((ScoreFactor f) => f.key == 'hourly_volume');
      expect(evaluation.volumeRatio, closeTo(1.5, 1e-9));
      expect(volume.earned, 2);
      expect(volume.passed, isTrue);
    });
  });
}
