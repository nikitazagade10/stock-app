import 'market_index.dart';
import 'scan_result.dart';

/// NSE sectoral index -> constituent symbols (plain NSE symbols, no series).
///
/// The FYERS symbol master carries company names but no sector, so the app
/// keeps its own membership lists for the sector card. A symbol that is not in
/// the latest scan simply does not appear in a sector's list.
const Map<String, List<String>> sectorMembers = <String, List<String>>{
  'NSE:NIFTYIT-INDEX': <String>[
    'TCS',
    'INFY',
    'HCLTECH',
    'WIPRO',
    'TECHM',
    'LTIM',
    'PERSISTENT',
    'COFORGE',
    'MPHASIS',
    'LTTS',
    'OFSS',
    'TATAELXSI',
    'CYIENT',
    'ZENSARTECH',
  ],
  'NSE:NIFTYAUTO-INDEX': <String>[
    'MARUTI',
    'M&M',
    'TATAMOTORS',
    'BAJAJ-AUTO',
    'EICHERMOT',
    'HEROMOTOCO',
    'TVSMOTOR',
    'BHARATFORG',
    'MOTHERSON',
    'BOSCHLTD',
    'ASHOKLEY',
    'EXIDEIND',
    'MRF',
    'BALKRISIND',
    'SONACOMS',
  ],
  'NSE:NIFTYFMCG-INDEX': <String>[
    'HINDUNILVR',
    'ITC',
    'NESTLEIND',
    'BRITANNIA',
    'DABUR',
    'MARICO',
    'GODREJCP',
    'COLPAL',
    'TATACONSUM',
    'UBL',
    'VBL',
    'RADICO',
    'EMAMILTD',
    'PATANJALI',
  ],
  'NSE:NIFTYPHARMA-INDEX': <String>[
    'SUNPHARMA',
    'CIPLA',
    'DRREDDY',
    'DIVISLAB',
    'LUPIN',
    'AUROPHARMA',
    'TORNTPHARM',
    'ZYDUSLIFE',
    'ALKEM',
    'GLENMARK',
    'BIOCON',
    'LAURUSLABS',
    'IPCALAB',
    'MANKIND',
  ],
  'NSE:NIFTYMETAL-INDEX': <String>[
    'TATASTEEL',
    'JSWSTEEL',
    'HINDALCO',
    'VEDL',
    'JINDALSTEL',
    'SAIL',
    'NMDC',
    'NATIONALUM',
    'HINDZINC',
    'APLAPOLLO',
    'JSL',
    'HINDCOPPER',
    'WELCORP',
    'RATNAMANI',
  ],
  'NSE:NIFTYREALTY-INDEX': <String>[
    'DLF',
    'GODREJPROP',
    'OBEROIRLTY',
    'LODHA',
    'PRESTIGE',
    'PHOENIXLTD',
    'BRIGADE',
    'SOBHA',
    'MAHLIFE',
    'SUNTECK',
    'ANANTRAJ',
    'SIGNATURE',
  ],
  'NSE:NIFTYENERGY-INDEX': <String>[
    'RELIANCE',
    'ONGC',
    'NTPC',
    'POWERGRID',
    'BPCL',
    'IOC',
    'GAIL',
    'COALINDIA',
    'TATAPOWER',
    'OIL',
    'HINDPETRO',
    'ADANIPOWER',
    'JSWENERGY',
    'TORNTPOWER',
  ],
  'NSE:NIFTYPSUBANK-INDEX': <String>[
    'SBIN',
    'BANKBARODA',
    'PNB',
    'CANBK',
    'UNIONBANK',
    'INDIANB',
    'BANKINDIA',
    'MAHABANK',
    'IOB',
    'CENTRALBK',
    'UCOBANK',
    'PSB',
  ],
  'NSE:FINNIFTY-INDEX': <String>[
    'HDFCBANK',
    'ICICIBANK',
    'KOTAKBANK',
    'AXISBANK',
    'BAJFINANCE',
    'BAJAJFINSV',
    'HDFCLIFE',
    'SBILIFE',
    'ICICIGI',
    'ICICIPRULI',
    'CHOLAFIN',
    'SHRIRAMFIN',
    'MUTHOOTFIN',
    'PFC',
    'RECLTD',
    'LICHSGFIN',
  ],
  'NSE:NIFTYMEDIA-INDEX': <String>[
    'ZEEL',
    'PVRINOX',
    'SUNTV',
    'NAZARA',
    'NETWORK18',
    'TV18BRDCST',
    'SAREGAMA',
    'TIPSMUSIC',
    'BALAJITELE',
    'HATHWAY',
    'DISHTV',
    'NDTV',
  ],
};

/// Sector index ticker that contains [ticker] (`NSE:TCS-EQ`), or null.
String? sectorOfTicker(String ticker) {
  final String upper = ticker.toUpperCase();
  for (final MapEntry<String, List<String>> entry in sectorMembers.entries) {
    for (final String symbol in entry.value) {
      if (upper == 'NSE:$symbol-EQ'.toUpperCase()) return entry.key;
    }
  }
  return null;
}

/// Display name for a sector index ticker.
String? sectorName(String sectorTicker) {
  for (final MarketIndex index in MarketIndex.sectors) {
    if (index.ticker == sectorTicker) return index.name;
  }
  return null;
}

/// Stocks of [sectorTicker] trading on the [bullish] side, best score first.
///
/// Only symbols present in [results] (the latest scan) can be returned, and at
/// most [limit] rows come back.
List<ScanResult> sectorStocks({
  required List<ScanResult> results,
  required String sectorTicker,
  required bool bullish,
  int limit = 10,
}) {
  final Set<String> members = (sectorMembers[sectorTicker] ?? const <String>[])
      .map((String symbol) => 'NSE:$symbol-EQ'.toUpperCase())
      .toSet();
  final List<ScanResult> matched = results
      .where(
        (ScanResult result) =>
            members.contains(result.stock.ticker.toUpperCase()) &&
            (result.direction == ScanDirection.buy) == bullish,
      )
      .toList()
    ..sort((ScanResult a, ScanResult b) => b.score.compareTo(a.score));
  return matched.take(limit).toList(growable: false);
}
