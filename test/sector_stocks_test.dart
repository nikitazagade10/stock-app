import 'package:flutter_test/flutter_test.dart';
import 'package:swing_scanner/models/scan_result.dart';
import 'package:swing_scanner/models/sector_members.dart';
import 'package:swing_scanner/models/stock.dart';

ScanResult _result(String symbol, ScanDirection direction, int score) {
  return ScanResult(
    stock: Stock(ticker: 'NSE:$symbol-EQ', name: '$symbol LTD'),
    status: score >= 70 ? ScanStatus.candidate : ScanStatus.nearMiss,
    direction: direction,
    score: score,
    factors: const <ScoreFactor>[],
    lastCandleDate: DateTime(2026, 12, 2),
    evaluatedAt: DateTime(2026, 12, 2, 16),
  );
}

void main() {
  const String it = 'NSE:NIFTYIT-INDEX';
  final List<ScanResult> scanned = <ScanResult>[
    _result('TCS', ScanDirection.buy, 88),
    _result('INFY', ScanDirection.buy, 70),
    _result('WIPRO', ScanDirection.sell, 91),
    _result('HCLTECH', ScanDirection.buy, 60),
    _result('RELIANCE', ScanDirection.buy, 99),
  ];

  test('a bullish sector lists only its bullish stocks, best score first',
      () {
    final List<ScanResult> stocks = sectorStocks(
      results: scanned,
      sectorTicker: it,
      bullish: true,
    );
    expect(
      stocks.map((ScanResult r) => r.stock.displaySymbol),
      <String>['TCS', 'INFY', 'HCLTECH'],
    );
  });

  test('a bearish sector lists only its bearish stocks', () {
    final List<ScanResult> stocks = sectorStocks(
      results: scanned,
      sectorTicker: it,
      bullish: false,
    );
    expect(
      stocks.map((ScanResult r) => r.stock.displaySymbol),
      <String>['WIPRO'],
    );
  });

  test('the list stops at the limit', () {
    final List<ScanResult> stocks = sectorStocks(
      results: scanned,
      sectorTicker: it,
      bullish: true,
      limit: 2,
    );
    expect(stocks.length, 2);
    expect(stocks.first.stock.displaySymbol, 'TCS');
  });

  test('an unknown sector returns nothing', () {
    expect(
      sectorStocks(
        results: scanned,
        sectorTicker: 'NSE:NOT-A-SECTOR',
        bullish: true,
      ),
      isEmpty,
    );
  });
}
