import 'package:flutter_test/flutter_test.dart';
import 'package:swing_scanner/models/candle.dart';
import 'package:swing_scanner/models/scan_result.dart';
import 'package:swing_scanner/models/scanner_settings.dart';
import 'package:swing_scanner/models/stock.dart';
import 'package:swing_scanner/scanner/stock_scanner.dart';

import 'helpers/test_series.dart';

const Stock _stock = Stock(ticker: 'NSE:TEST-EQ', name: 'Test Ltd');
final DateTime _scanTime = DateTime(2026, 11, 26);

List<Candle> _benchmark({int count = 300}) =>
    candlesFromCloses(trendingCloses(count, start: 20000, driftPct: 0.08));

void main() {
  const ScannerSettings settings = ScannerSettings();

  group('Stock scanner data quality', () {
    test('marks short history as insufficient data and names the filter', () {
      final ScanResult result = const StockScanner().scan(
        stock: _stock,
        candles: candlesFromCloses(trendingCloses(40, driftPct: 0.2)),
        benchmarkCandles: _benchmark(count: 40),
        settings: settings,
        now: _scanTime,
      );
      expect(result.status, ScanStatus.insufficientData);
      expect(result.score, 0);
      expect(result.filters.single.key, 'data');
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

    test('refuses to score without benchmark history', () {
      final ScanResult result = const StockScanner().scan(
        stock: _stock,
        candles: candlesFromCloses(trendingCloses(300, driftPct: 0.2)),
        benchmarkCandles: const <Candle>[],
        settings: settings,
        now: _scanTime,
      );
      expect(result.status, ScanStatus.insufficientData);
      expect(result.warnings.single, contains('Benchmark'));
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

    test("uses today's candle only after the 15:30 IST close", () {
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
  });
}
