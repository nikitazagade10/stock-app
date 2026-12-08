import 'dart:convert';

/// User-configurable thresholds for the scanner.
class ScannerSettings {
  const ScannerSettings({
    this.rsiPeriod = 14,
    this.rsiMin = 50,
    this.rsiMax = 75,
    this.emaShort = 20,
    this.emaMedium = 50,
    this.emaLong = 200,
    this.rsShortLookback = 20,
    this.rsLongLookback = 60,
    this.breakoutLookback = 20,
    this.volumeMultiplier = 1.5,
    this.adxThreshold = 25,
    this.minScore = 60,
    this.minRewardRisk = 2.0,
    this.marketFilterEnabled = true,
    this.maxStaleDays = 4,
    this.universe = defaultUniverse,
    this.themeMode = themeSystem,
  });

  final int rsiPeriod;
  final double rsiMin;
  final double rsiMax;
  final int emaShort;
  final int emaMedium;
  final int emaLong;
  final int rsShortLookback;
  final int rsLongLookback;
  final int breakoutLookback;
  final double volumeMultiplier;
  final double adxThreshold;
  final int minScore;
  final double minRewardRisk;
  final bool marketFilterEnabled;

  /// A completed session older than this many calendar days is "stale".
  final int maxStaleDays;

  final List<String> universe;

  /// Appearance: follows the phone by default.
  final String themeMode;

  static const String themeSystem = 'system';
  static const String themeLight = 'light';
  static const String themeDark = 'dark';
  static const List<String> themeModes = <String>[
    themeSystem,
    themeLight,
    themeDark,
  ];

  /// MACD is fixed at the standard 12/26/9 periods.
  static const int macdFast = 12;
  static const int macdSlow = 26;
  static const int macdSignal = 9;
  static const int atrPeriod = 14;

  static const List<String> defaultUniverse = [
    'NSE:RELIANCE-EQ',
    'NSE:TCS-EQ',
    'NSE:HDFCBANK-EQ',
    'NSE:INFY-EQ',
    'NSE:ICICIBANK-EQ',
    'NSE:SBIN-EQ',
    'NSE:BHARTIARTL-EQ',
    'NSE:ITC-EQ',
    'NSE:LT-EQ',
    'NSE:KOTAKBANK-EQ',
    'NSE:AXISBANK-EQ',
    'NSE:BAJFINANCE-EQ',
    'NSE:HINDUNILVR-EQ',
    'NSE:MARUTI-EQ',
    'NSE:SUNPHARMA-EQ',
    'NSE:TATAMOTORS-EQ',
    'NSE:TATASTEEL-EQ',
    'NSE:ASIANPAINT-EQ',
    'NSE:TITAN-EQ',
    'NSE:POWERGRID-EQ',
    'NSE:NTPC-EQ',
    'NSE:ONGC-EQ',
    'NSE:COALINDIA-EQ',
    'NSE:WIPRO-EQ',
    'NSE:HCLTECH-EQ',
    'NSE:TECHM-EQ',
    'NSE:ULTRACEMCO-EQ',
    'NSE:JSWSTEEL-EQ',
    'NSE:ADANIENT-EQ',
    'NSE:DMART-EQ',
  ];

  ScannerSettings copyWith({
    int? rsiPeriod,
    double? rsiMin,
    double? rsiMax,
    int? emaShort,
    int? emaMedium,
    int? emaLong,
    int? rsShortLookback,
    int? rsLongLookback,
    int? breakoutLookback,
    double? volumeMultiplier,
    double? adxThreshold,
    int? minScore,
    double? minRewardRisk,
    bool? marketFilterEnabled,
    int? maxStaleDays,
    List<String>? universe,
    String? themeMode,
  }) {
    return ScannerSettings(
      rsiPeriod: rsiPeriod ?? this.rsiPeriod,
      rsiMin: rsiMin ?? this.rsiMin,
      rsiMax: rsiMax ?? this.rsiMax,
      emaShort: emaShort ?? this.emaShort,
      emaMedium: emaMedium ?? this.emaMedium,
      emaLong: emaLong ?? this.emaLong,
      rsShortLookback: rsShortLookback ?? this.rsShortLookback,
      rsLongLookback: rsLongLookback ?? this.rsLongLookback,
      breakoutLookback: breakoutLookback ?? this.breakoutLookback,
      volumeMultiplier: volumeMultiplier ?? this.volumeMultiplier,
      adxThreshold: adxThreshold ?? this.adxThreshold,
      minScore: minScore ?? this.minScore,
      minRewardRisk: minRewardRisk ?? this.minRewardRisk,
      marketFilterEnabled: marketFilterEnabled ?? this.marketFilterEnabled,
      maxStaleDays: maxStaleDays ?? this.maxStaleDays,
      universe: universe ?? this.universe,
      themeMode: themeMode ?? this.themeMode,
    );
  }

  /// Candles required before any score is produced.
  ///
  /// The longest period plus a small warm-up buffer, so EMA200, the 60-day
  /// relative-strength window and the breakout window are all fully warmed up.
  int get requiredCandles {
    final int longest = <int>[
      emaLong,
      emaMedium,
      emaShort,
      rsLongLookback,
      rsShortLookback,
      breakoutLookback,
      macdSlow + macdSignal,
      atrPeriod,
      adxPeriod * 2,
      rsiPeriod,
    ].reduce((int a, int b) => a > b ? a : b);
    return longest + 20;
  }

  static const int adxPeriod = 14;

  /// Validation messages, empty when the settings are usable.
  List<String> validate() {
    final List<String> errors = <String>[];
    if (rsiPeriod < 2 || rsiPeriod > 50) {
      errors.add('RSI period must be between 2 and 50.');
    }
    if (rsiMin < 0 || rsiMax > 100 || rsiMin >= rsiMax) {
      errors.add('RSI range must satisfy 0 <= min < max <= 100.');
    }
    if (emaShort < 2 || emaShort > 100) {
      errors.add('Short EMA must be between 2 and 100.');
    }
    if (emaMedium <= emaShort || emaMedium > 200) {
      errors.add('Medium EMA must be greater than the short EMA and <= 200.');
    }
    if (emaLong <= emaMedium || emaLong > 400) {
      errors.add('Long EMA must be greater than the medium EMA and <= 400.');
    }
    if (rsShortLookback < 5 || rsShortLookback > 120) {
      errors.add('Short relative-strength lookback must be 5-120 sessions.');
    }
    if (rsLongLookback <= rsShortLookback || rsLongLookback > 250) {
      errors.add(
          'Long relative-strength lookback must exceed the short one and be <= 250.');
    }
    if (breakoutLookback < 5 || breakoutLookback > 120) {
      errors.add('Breakout lookback must be 5-120 sessions.');
    }
    if (volumeMultiplier < 0.5 || volumeMultiplier > 10) {
      errors.add('Volume multiplier must be between 0.5 and 10.');
    }
    if (adxThreshold < 0 || adxThreshold > 100) {
      errors.add('ADX threshold must be between 0 and 100.');
    }
    if (minScore < 0 || minScore > 100) {
      errors.add('Minimum score must be between 0 and 100.');
    }
    if (minRewardRisk <= 0 || minRewardRisk > 20) {
      errors
          .add('Minimum reward-to-risk must be greater than 0 and at most 20.');
    }
    if (maxStaleDays < 1 || maxStaleDays > 30) {
      errors.add('Stale-data limit must be 1-30 calendar days.');
    }
    if (universe.isEmpty) {
      errors.add('The scan universe needs at least one symbol.');
    }
    for (final String symbol in universe) {
      if (!RegExp(r'^[A-Z0-9&]+:[A-Z0-9&\-]+$').hasMatch(symbol)) {
        errors.add('"$symbol" is not a valid FYERS symbol (NSE:NAME-EQ).');
      }
    }
    return errors;
  }

  Map<String, dynamic> toJson() => {
        'rsiPeriod': rsiPeriod,
        'rsiMin': rsiMin,
        'rsiMax': rsiMax,
        'emaShort': emaShort,
        'emaMedium': emaMedium,
        'emaLong': emaLong,
        'rsShortLookback': rsShortLookback,
        'rsLongLookback': rsLongLookback,
        'breakoutLookback': breakoutLookback,
        'volumeMultiplier': volumeMultiplier,
        'adxThreshold': adxThreshold,
        'minScore': minScore,
        'minRewardRisk': minRewardRisk,
        'marketFilterEnabled': marketFilterEnabled,
        'maxStaleDays': maxStaleDays,
        'universe': universe,
        'themeMode': themeMode,
      };

  String encode() => jsonEncode(toJson());

  static ScannerSettings? decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final dynamic decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final ScannerSettings fallback = const ScannerSettings();
      int intOr(String key, int fallbackValue) =>
          (decoded[key] as num?)?.toInt() ?? fallbackValue;
      double doubleOr(String key, double fallbackValue) =>
          (decoded[key] as num?)?.toDouble() ?? fallbackValue;
      final List<String> universe = (decoded['universe'] as List<dynamic>?)
              ?.whereType<String>()
              .toList() ??
          fallback.universe;
      return ScannerSettings(
        rsiPeriod: intOr('rsiPeriod', fallback.rsiPeriod),
        rsiMin: doubleOr('rsiMin', fallback.rsiMin),
        rsiMax: doubleOr('rsiMax', fallback.rsiMax),
        emaShort: intOr('emaShort', fallback.emaShort),
        emaMedium: intOr('emaMedium', fallback.emaMedium),
        emaLong: intOr('emaLong', fallback.emaLong),
        rsShortLookback: intOr('rsShortLookback', fallback.rsShortLookback),
        rsLongLookback: intOr('rsLongLookback', fallback.rsLongLookback),
        breakoutLookback: intOr('breakoutLookback', fallback.breakoutLookback),
        volumeMultiplier:
            doubleOr('volumeMultiplier', fallback.volumeMultiplier),
        adxThreshold: doubleOr('adxThreshold', fallback.adxThreshold),
        minScore: intOr('minScore', fallback.minScore),
        minRewardRisk: doubleOr('minRewardRisk', fallback.minRewardRisk),
        marketFilterEnabled: decoded['marketFilterEnabled'] as bool? ??
            fallback.marketFilterEnabled,
        maxStaleDays: intOr('maxStaleDays', fallback.maxStaleDays),
        universe: universe,
        themeMode: themeModes.contains(decoded['themeMode'])
            ? decoded['themeMode'] as String
            : fallback.themeMode,
      );
    } catch (_) {
      return null;
    }
  }
}
