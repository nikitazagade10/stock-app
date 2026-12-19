import 'dart:convert';

/// User-configurable thresholds for the V6 swing strategy.
///
/// Every number the strategy uses at run time lives here, so the same build can
/// run the live scanner, the backtest and the tests with different profiles
/// without touching source code.
class ScannerSettings {
  const ScannerSettings({
    this.rsiPeriod = 14,
    this.rsiMin = 52,
    this.rsiMax = 68,
    this.rsiGateMin = 45,
    this.rsiGateMax = 75,
    this.rsiSellMin = 32,
    this.rsiSellMax = 48,
    this.rsiSellGateMin = 25,
    this.rsiSellGateMax = 55,
    this.emaShort = 20,
    this.emaMedium = 50,
    this.emaLong = 200,
    this.slopeLookback = 5,
    this.rsShortLookback = 20,
    this.rsLongLookback = 60,
    this.breakoutLookback = 20,
    this.breakoutTolerancePct = 3.0,
    this.atrPeriod = 14,
    this.volumeLookback = 20,
    this.volumeMultiplier = 1.2,
    this.volumeStrongMultiplier = 1.5,
    this.volatilityFilterEnabled = true,
    this.minAtrPct = 1.5,
    this.maxAtrPct = 7.0,
    this.adxThreshold = 15,
    this.adxScoreThreshold = 18,
    this.minScoreStrong = 78,
    this.minScoreCandidate = 68,
    this.minScoreWatchlist = 62,
    this.minScoreWeak = 50,
    this.pullbackNearEmaShortPct = 1.0,
    this.pullbackNearEmaMediumPct = 1.5,
    this.reversalNearSupportPct = 2.0,
    this.minRewardRisk = 1.5,
    this.preferredRewardRisk = 2.5,
    this.maxStopDistancePct = 12,
    this.requireStructureStop = true,
    this.target2Enabled = true,
    this.marketFilterEnabled = false,
    this.marketRegimeFilterEnabled = true,
    this.sectorContextEnabled = true,
    this.sectorFilterEnabled = false,
    this.breadthContextEnabled = true,
    this.liquidityEnabled = true,
    this.minAverageTradedValue = 50000000,
    this.minAverageVolume = 100000,
    this.universeSize = 250,
    this.maxStaleDays = 4,
    this.hourlyConfirmationEnabled = true,
    this.minHourlyScore = 8,
    this.hourlyRsiBuyMin = 50,
    this.hourlyRsiBuyMax = 72,
    this.hourlyRsiSellMin = 28,
    this.hourlyRsiSellMax = 50,
    this.hourlyAdxThreshold = 15,
    this.hourlyVolumeMultiplier = 0.8,
    this.riskPerTradePct = 0.5,
    this.maxOpenPositions = 3,
    this.maxPortfolioRiskPct = 1.5,
    this.maxHoldingDays = 10,
    this.accountEquity = 100000,
    this.trailingStopEnabled = true,
    this.trailingAtrMultiple = 2.0,
    this.brokeragePerOrder = 20,
    this.slippageBps = 5,
    this.sttPct = 0.1,
    this.exchangeChargePct = 0.00325,
    this.sebiChargePct = 0.0001,
    this.gstPct = 18,
    this.stampDutyPct = 0.015,
    this.universe = defaultUniverse,
    this.themeMode = themeSystem,
  });

  // ---- Indicator periods --------------------------------------------------
  final int rsiPeriod;

  /// RSI band that earns momentum points in the legacy strategy (BUY).
  ///
  /// V5 scores RSI on its own 50-70 band, so a saved narrow band
  /// cannot take points away from a setup the filter accepts.
  final double rsiMin;
  final double rsiMax;

  /// RSI band required by the mandatory BUY filter.
  final double rsiGateMin;
  final double rsiGateMax;

  /// RSI band that earns momentum points in the legacy strategy (SELL).
  final double rsiSellMin;
  final double rsiSellMax;

  /// RSI band required by the mandatory SELL filter.
  final double rsiSellGateMin;
  final double rsiSellGateMax;

  final int emaShort;
  final int emaMedium;
  final int emaLong;

  /// Sessions used to decide whether an EMA is rising or falling.
  final int slopeLookback;

  final int rsShortLookback;
  final int rsLongLookback;
  final int breakoutLookback;

  /// How far below the prior high (or above the prior low) the close may sit
  /// and still count as a near-level breakout setup. Default 3%.
  final double breakoutTolerancePct;

  final int atrPeriod;
  final int volumeLookback;

  /// Volume multiple required by the mandatory filter.
  final double volumeMultiplier;

  /// Volume multiple that earns the full volume block.
  final double volumeStrongMultiplier;

  /// Reject setups whose ATR sits outside the volatility band below.
  final bool volatilityFilterEnabled;

  /// Minimum ATR as a percent of the close (default 1.5%).
  final double minAtrPct;

  /// Maximum ATR as a percent of the close (default 7%).
  final double maxAtrPct;

  /// ADX level required by the mandatory filter.
  final double adxThreshold;

  /// Legacy field. Momentum points now follow [adxThreshold], so a setup the
  /// ADX filter accepts always keeps its ADX points.
  final double adxScoreThreshold;

  // ---- Classification -----------------------------------------------------
  /// Daily score needed for a STRONG signal (V6: 78).
  final int minScoreStrong;

  /// Daily score needed to appear as a candidate signal (V6: 68).
  final int minScoreCandidate;

  /// Daily score needed to appear as a watchlist signal (V6: 62).
  final int minScoreWatchlist;

  /// Daily score below which a setup is rejected outright. The band between
  /// this and [minScoreWatchlist] is a developing setup (50-61).
  final int minScoreWeak;

  /// How close to EMA20 a pullback must come for its near-EMA points (1%).
  final double pullbackNearEmaShortPct;

  /// How close to EMA50 a pullback must come for its near-EMA points (1.5%).
  final double pullbackNearEmaMediumPct;

  /// How close to an EMA price must be for a reversal candle to count (2%).
  final double reversalNearSupportPct;

  /// Minimum reward-to-risk for a qualified signal (V6: 1.5R, checked before
  /// and after the 1H confirmation).
  final double minRewardRisk;
  final double preferredRewardRisk;

  /// Maximum stop distance as a percentage of the entry price (V6: 12%).
  final double maxStopDistancePct;

  /// When true a setup without a valid structure stop is rejected.
  final bool requireStructureStop;

  /// When true Target 2 is reported beside Target 1.
  final bool target2Enabled;

  // ---- Context and universe ----------------------------------------------
  /// Legacy switch: reject BUY when Nifty is not bullish, SELL when not bearish.
  final bool marketFilterEnabled;

  /// V6 regime filter: reject BUY in a strongly bearish regime and SELL in a
  /// strongly bullish regime. A neutral regime is allowed.
  final bool marketRegimeFilterEnabled;

  /// Fetch sector strength as ranking context.
  final bool sectorContextEnabled;

  /// Reject setups whose sector points the wrong way. Off by default until the
  /// backtest shows an edge.
  final bool sectorFilterEnabled;

  /// Report market breadth from the scanned universe.
  final bool breadthContextEnabled;

  final bool liquidityEnabled;

  /// Minimum 20-day average traded value in rupees (default 5 crore).
  final double minAverageTradedValue;

  /// Minimum 20-day average volume in shares.
  final double minAverageVolume;

  /// How many of the most liquid NSE cash symbols are deep-scanned.
  final int universeSize;

  final int maxStaleDays;

  // ---- 1H entry confirmation ---------------------------------------------
  final bool hourlyConfirmationEnabled;
  final int minHourlyScore;
  final double hourlyRsiBuyMin;
  final double hourlyRsiBuyMax;
  final double hourlyRsiSellMin;
  final double hourlyRsiSellMax;
  final double hourlyAdxThreshold;
  final double hourlyVolumeMultiplier;

  // ---- Risk ---------------------------------------------------------------
  /// Account risk per trade, percent of equity (default 0.5%).
  final double riskPerTradePct;
  final int maxOpenPositions;

  /// Combined open risk as a percent of equity (default 1.5%).
  final double maxPortfolioRiskPct;

  final int maxHoldingDays;

  /// Account equity used to size positions.
  final double accountEquity;

  final bool trailingStopEnabled;
  final double trailingAtrMultiple;

  // ---- Transaction costs --------------------------------------------------
  final double brokeragePerOrder;
  final double slippageBps;

  /// Securities transaction tax, percent, on the sell side only.
  final double sttPct;
  final double exchangeChargePct;
  final double sebiChargePct;
  final double gstPct;
  final double stampDutyPct;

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
  static const int adxPeriod = 14;

  /// Sessions of daily history required before a score is produced.
  static const int structureLookback = 120;

  /// Completed hourly candles required before the 1H confirmation is scored.
  static const int hourlyWarmup = 120;

  /// Short alias used by older call sites and tests: the strong-signal floor.
  int get minScore => minScoreStrong;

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

  /// All fields that do not have a dedicated copyWith argument.
  ScannerSettings copyWith({
    int? rsiPeriod,
    double? rsiMin,
    double? rsiMax,
    double? rsiGateMin,
    double? rsiGateMax,
    double? rsiSellMin,
    double? rsiSellMax,
    double? rsiSellGateMin,
    double? rsiSellGateMax,
    int? emaShort,
    int? emaMedium,
    int? emaLong,
    int? slopeLookback,
    int? rsShortLookback,
    int? rsLongLookback,
    int? breakoutLookback,
    double? breakoutTolerancePct,
    int? atrPeriod,
    int? volumeLookback,
    double? volumeMultiplier,
    double? volumeStrongMultiplier,
    bool? volatilityFilterEnabled,
    double? minAtrPct,
    double? maxAtrPct,
    double? adxThreshold,
    double? adxScoreThreshold,
    int? minScore,
    int? minScoreStrong,
    int? minScoreCandidate,
    int? minScoreWatchlist,
    int? minScoreWeak,
    double? pullbackNearEmaShortPct,
    double? pullbackNearEmaMediumPct,
    double? reversalNearSupportPct,
    double? minRewardRisk,
    double? preferredRewardRisk,
    double? maxStopDistancePct,
    bool? requireStructureStop,
    bool? target2Enabled,
    bool? marketFilterEnabled,
    bool? marketRegimeFilterEnabled,
    bool? sectorContextEnabled,
    bool? sectorFilterEnabled,
    bool? breadthContextEnabled,
    bool? liquidityEnabled,
    double? minAverageTradedValue,
    double? minAverageVolume,
    int? universeSize,
    int? maxStaleDays,
    bool? hourlyConfirmationEnabled,
    int? minHourlyScore,
    double? hourlyRsiBuyMin,
    double? hourlyRsiBuyMax,
    double? hourlyRsiSellMin,
    double? hourlyRsiSellMax,
    double? hourlyAdxThreshold,
    double? hourlyVolumeMultiplier,
    double? riskPerTradePct,
    int? maxOpenPositions,
    double? maxPortfolioRiskPct,
    int? maxHoldingDays,
    double? accountEquity,
    bool? trailingStopEnabled,
    double? trailingAtrMultiple,
    double? brokeragePerOrder,
    double? slippageBps,
    double? sttPct,
    double? exchangeChargePct,
    double? sebiChargePct,
    double? gstPct,
    double? stampDutyPct,
    List<String>? universe,
    String? themeMode,
  }) {
    return ScannerSettings(
      rsiPeriod: rsiPeriod ?? this.rsiPeriod,
      rsiMin: rsiMin ?? this.rsiMin,
      rsiMax: rsiMax ?? this.rsiMax,
      rsiGateMin: rsiGateMin ?? this.rsiGateMin,
      rsiGateMax: rsiGateMax ?? this.rsiGateMax,
      rsiSellMin: rsiSellMin ?? this.rsiSellMin,
      rsiSellMax: rsiSellMax ?? this.rsiSellMax,
      rsiSellGateMin: rsiSellGateMin ?? this.rsiSellGateMin,
      rsiSellGateMax: rsiSellGateMax ?? this.rsiSellGateMax,
      emaShort: emaShort ?? this.emaShort,
      emaMedium: emaMedium ?? this.emaMedium,
      emaLong: emaLong ?? this.emaLong,
      slopeLookback: slopeLookback ?? this.slopeLookback,
      rsShortLookback: rsShortLookback ?? this.rsShortLookback,
      rsLongLookback: rsLongLookback ?? this.rsLongLookback,
      breakoutLookback: breakoutLookback ?? this.breakoutLookback,
      breakoutTolerancePct:
          breakoutTolerancePct ?? this.breakoutTolerancePct,
      atrPeriod: atrPeriod ?? this.atrPeriod,
      volumeLookback: volumeLookback ?? this.volumeLookback,
      volumeMultiplier: volumeMultiplier ?? this.volumeMultiplier,
      volumeStrongMultiplier:
          volumeStrongMultiplier ?? this.volumeStrongMultiplier,
      volatilityFilterEnabled:
          volatilityFilterEnabled ?? this.volatilityFilterEnabled,
      minAtrPct: minAtrPct ?? this.minAtrPct,
      maxAtrPct: maxAtrPct ?? this.maxAtrPct,
      adxThreshold: adxThreshold ?? this.adxThreshold,
      adxScoreThreshold: adxScoreThreshold ?? this.adxScoreThreshold,
      minScoreStrong: minScoreStrong ?? minScore ?? this.minScoreStrong,
      minScoreCandidate: minScoreCandidate ?? this.minScoreCandidate,
      minScoreWatchlist: minScoreWatchlist ?? this.minScoreWatchlist,
      minScoreWeak: minScoreWeak ?? this.minScoreWeak,
      pullbackNearEmaShortPct:
          pullbackNearEmaShortPct ?? this.pullbackNearEmaShortPct,
      pullbackNearEmaMediumPct:
          pullbackNearEmaMediumPct ?? this.pullbackNearEmaMediumPct,
      reversalNearSupportPct:
          reversalNearSupportPct ?? this.reversalNearSupportPct,
      minRewardRisk: minRewardRisk ?? this.minRewardRisk,
      preferredRewardRisk: preferredRewardRisk ?? this.preferredRewardRisk,
      maxStopDistancePct: maxStopDistancePct ?? this.maxStopDistancePct,
      requireStructureStop: requireStructureStop ?? this.requireStructureStop,
      target2Enabled: target2Enabled ?? this.target2Enabled,
      marketFilterEnabled: marketFilterEnabled ?? this.marketFilterEnabled,
      marketRegimeFilterEnabled:
          marketRegimeFilterEnabled ?? this.marketRegimeFilterEnabled,
      sectorContextEnabled: sectorContextEnabled ?? this.sectorContextEnabled,
      sectorFilterEnabled: sectorFilterEnabled ?? this.sectorFilterEnabled,
      breadthContextEnabled:
          breadthContextEnabled ?? this.breadthContextEnabled,
      liquidityEnabled: liquidityEnabled ?? this.liquidityEnabled,
      minAverageTradedValue:
          minAverageTradedValue ?? this.minAverageTradedValue,
      minAverageVolume: minAverageVolume ?? this.minAverageVolume,
      universeSize: universeSize ?? this.universeSize,
      maxStaleDays: maxStaleDays ?? this.maxStaleDays,
      hourlyConfirmationEnabled:
          hourlyConfirmationEnabled ?? this.hourlyConfirmationEnabled,
      minHourlyScore: minHourlyScore ?? this.minHourlyScore,
      hourlyRsiBuyMin: hourlyRsiBuyMin ?? this.hourlyRsiBuyMin,
      hourlyRsiBuyMax: hourlyRsiBuyMax ?? this.hourlyRsiBuyMax,
      hourlyRsiSellMin: hourlyRsiSellMin ?? this.hourlyRsiSellMin,
      hourlyRsiSellMax: hourlyRsiSellMax ?? this.hourlyRsiSellMax,
      hourlyAdxThreshold: hourlyAdxThreshold ?? this.hourlyAdxThreshold,
      hourlyVolumeMultiplier:
          hourlyVolumeMultiplier ?? this.hourlyVolumeMultiplier,
      riskPerTradePct: riskPerTradePct ?? this.riskPerTradePct,
      maxOpenPositions: maxOpenPositions ?? this.maxOpenPositions,
      maxPortfolioRiskPct: maxPortfolioRiskPct ?? this.maxPortfolioRiskPct,
      maxHoldingDays: maxHoldingDays ?? this.maxHoldingDays,
      accountEquity: accountEquity ?? this.accountEquity,
      trailingStopEnabled: trailingStopEnabled ?? this.trailingStopEnabled,
      trailingAtrMultiple: trailingAtrMultiple ?? this.trailingAtrMultiple,
      brokeragePerOrder: brokeragePerOrder ?? this.brokeragePerOrder,
      slippageBps: slippageBps ?? this.slippageBps,
      sttPct: sttPct ?? this.sttPct,
      exchangeChargePct: exchangeChargePct ?? this.exchangeChargePct,
      sebiChargePct: sebiChargePct ?? this.sebiChargePct,
      gstPct: gstPct ?? this.gstPct,
      stampDutyPct: stampDutyPct ?? this.stampDutyPct,
      universe: universe ?? this.universe,
      themeMode: themeMode ?? this.themeMode,
    );
  }

  /// Candles required before any score is produced.
  ///
  /// The longest period plus a warm-up buffer, so EMA200, the 60-day
  /// relative-strength window and the breakout window are fully warmed up.
  int get requiredCandles {
    final int longest = <int>[
      emaLong,
      emaMedium,
      emaShort,
      rsLongLookback,
      rsShortLookback,
      breakoutLookback,
      structureLookback,
      macdSlow + macdSignal,
      atrPeriod,
      adxPeriod * 2,
      rsiPeriod,
    ].reduce((int a, int b) => a > b ? a : b);
    return longest + 20;
  }

  /// Validation messages, empty when the settings are usable.
  List<String> validate() {
    final List<String> errors = <String>[];
    if (rsiPeriod < 2 || rsiPeriod > 50) {
      errors.add('RSI period must be between 2 and 50.');
    }
    if (rsiMin < 0 || rsiMax > 100 || rsiMin >= rsiMax) {
      errors.add('RSI scoring range must satisfy 0 <= min < max <= 100.');
    }
    if (rsiGateMin < 0 || rsiGateMax > 100 || rsiGateMin >= rsiGateMax) {
      errors.add('RSI filter range must satisfy 0 <= min < max <= 100.');
    }
    if (rsiSellMin < 0 || rsiSellMax > 100 || rsiSellMin >= rsiSellMax) {
      errors.add('Bearish RSI scoring range must satisfy 0 <= min < max <= 100.');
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
    if (slopeLookback < 1 || slopeLookback > 30) {
      errors.add('EMA slope lookback must be 1-30 sessions.');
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
    if (breakoutTolerancePct < 0 || breakoutTolerancePct > 10) {
      errors.add('Breakout tolerance must be 0-10% of the level.');
    }
    if (volumeMultiplier < 0.5 || volumeMultiplier > 10) {
      errors.add('Volume multiplier must be between 0.5 and 10.');
    }
    if (volumeStrongMultiplier < volumeMultiplier) {
      errors.add('Strong volume multiple must be at least the filter multiple.');
    }
    if (minAtrPct <= 0 || maxAtrPct > 50 || minAtrPct >= maxAtrPct) {
      errors.add(
          'ATR band must satisfy 0 < minimum < maximum <= 50 percent of price.');
    }
    if (adxThreshold < 0 || adxThreshold > 100) {
      errors.add('ADX threshold must be between 0 and 100.');
    }
    if (minScoreStrong < 0 ||
        minScoreStrong > 100 ||
        minScoreStrong < minScoreCandidate) {
      errors.add(
          'Strong-candidate minimum score must be 0-100 and at least the candidate score.');
    }
    if (minScoreCandidate < minScoreWatchlist) {
      errors.add('Candidate score must be at least the watchlist score.');
    }
    if (minScoreWatchlist < minScoreWeak) {
      errors.add('Watchlist score must be at least the weak-candidate score.');
    }
    if (minScoreWeak < 0 || minScoreWeak > 100) {
      errors.add('Weak-candidate score must be between 0 and 100.');
    }
    if (minRewardRisk <= 0 || minRewardRisk > 20) {
      errors
          .add('Minimum reward-to-risk must be greater than 0 and at most 20.');
    }
    if (maxStopDistancePct <= 0 || maxStopDistancePct > 50) {
      errors.add('Maximum stop distance must be 0-50% of the entry price.');
    }
    if (maxStaleDays < 1 || maxStaleDays > 30) {
      errors.add('Stale-data limit must be 1-30 calendar days.');
    }
    if (universeSize < 10 || universeSize > 500) {
      errors.add('Universe size must be 10-500 symbols.');
    }
    if (minHourlyScore < 0 || minHourlyScore > 20) {
      errors.add('Minimum 1H confirmation score must be 0-20.');
    }
    if (riskPerTradePct <= 0 || riskPerTradePct > 10) {
      errors.add('Risk per trade must be greater than 0 and at most 10%.');
    }
    if (maxOpenPositions < 1 || maxOpenPositions > 50) {
      errors.add('Maximum open positions must be 1-50.');
    }
    if (maxPortfolioRiskPct <= 0 || maxPortfolioRiskPct > 100) {
      errors.add('Maximum portfolio risk must be greater than 0 and at most 100%.');
    }
    if (maxHoldingDays < 1 || maxHoldingDays > 60) {
      errors.add('Maximum holding period must be 1-60 sessions.');
    }
    if (accountEquity <= 0) {
      errors.add('Account equity must be greater than 0.');
    }
    if (slippageBps < 0 || slippageBps > 200) {
      errors.add('Slippage must be 0-200 basis points.');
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

  /// Bumped when a default changes, so a saved profile from an older build
  /// picks up the new value once instead of keeping the old default forever.
  static const int scannerSchemaVersion = 5;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'schemaVersion': scannerSchemaVersion,
        'rsiPeriod': rsiPeriod,
        'rsiMin': rsiMin,
        'rsiMax': rsiMax,
        'rsiGateMin': rsiGateMin,
        'rsiGateMax': rsiGateMax,
        'rsiSellMin': rsiSellMin,
        'rsiSellMax': rsiSellMax,
        'rsiSellGateMin': rsiSellGateMin,
        'rsiSellGateMax': rsiSellGateMax,
        'emaShort': emaShort,
        'emaMedium': emaMedium,
        'emaLong': emaLong,
        'slopeLookback': slopeLookback,
        'rsShortLookback': rsShortLookback,
        'rsLongLookback': rsLongLookback,
        'breakoutLookback': breakoutLookback,
        'breakoutTolerancePct': breakoutTolerancePct,
        'atrPeriod': atrPeriod,
        'volumeLookback': volumeLookback,
        'volumeMultiplier': volumeMultiplier,
        'volumeStrongMultiplier': volumeStrongMultiplier,
        'volatilityFilterEnabled': volatilityFilterEnabled,
        'minAtrPct': minAtrPct,
        'maxAtrPct': maxAtrPct,
        'adxThreshold': adxThreshold,
        'adxScoreThreshold': adxScoreThreshold,
        'minScoreStrong': minScoreStrong,
        'minScoreCandidate': minScoreCandidate,
        'minScoreWatchlist': minScoreWatchlist,
        'minScoreWeak': minScoreWeak,
        'pullbackNearEmaShortPct': pullbackNearEmaShortPct,
        'pullbackNearEmaMediumPct': pullbackNearEmaMediumPct,
        'reversalNearSupportPct': reversalNearSupportPct,
        'minRewardRisk': minRewardRisk,
        'preferredRewardRisk': preferredRewardRisk,
        'maxStopDistancePct': maxStopDistancePct,
        'requireStructureStop': requireStructureStop,
        'target2Enabled': target2Enabled,
        'marketFilterEnabled': marketFilterEnabled,
        'marketRegimeFilterEnabled': marketRegimeFilterEnabled,
        'sectorContextEnabled': sectorContextEnabled,
        'sectorFilterEnabled': sectorFilterEnabled,
        'breadthContextEnabled': breadthContextEnabled,
        'liquidityEnabled': liquidityEnabled,
        'minAverageTradedValue': minAverageTradedValue,
        'minAverageVolume': minAverageVolume,
        'universeSize': universeSize,
        'maxStaleDays': maxStaleDays,
        'hourlyConfirmationEnabled': hourlyConfirmationEnabled,
        'minHourlyScore': minHourlyScore,
        'hourlyRsiBuyMin': hourlyRsiBuyMin,
        'hourlyRsiBuyMax': hourlyRsiBuyMax,
        'hourlyRsiSellMin': hourlyRsiSellMin,
        'hourlyRsiSellMax': hourlyRsiSellMax,
        'hourlyAdxThreshold': hourlyAdxThreshold,
        'hourlyVolumeMultiplier': hourlyVolumeMultiplier,
        'riskPerTradePct': riskPerTradePct,
        'maxOpenPositions': maxOpenPositions,
        'maxPortfolioRiskPct': maxPortfolioRiskPct,
        'maxHoldingDays': maxHoldingDays,
        'accountEquity': accountEquity,
        'trailingStopEnabled': trailingStopEnabled,
        'trailingAtrMultiple': trailingAtrMultiple,
        'brokeragePerOrder': brokeragePerOrder,
        'slippageBps': slippageBps,
        'sttPct': sttPct,
        'exchangeChargePct': exchangeChargePct,
        'sebiChargePct': sebiChargePct,
        'gstPct': gstPct,
        'stampDutyPct': stampDutyPct,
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
      bool boolOr(String key, bool fallbackValue) =>
          decoded[key] as bool? ?? fallbackValue;
      final int schema = intOr('schemaVersion', 1);

      // Each move names the schema that changed a default. A saved value that
      // still holds the older default follows the change once; a value the
      // user chose is kept. Moves are applied in order, so a profile two
      // schemas old walks through both steps.
      double movedDouble(
        String key,
        double newDefault,
        List<_DefaultMove> moves,
      ) {
        double saved = doubleOr(key, newDefault);
        for (final _DefaultMove move in moves) {
          if (schema < move.version && saved == move.from) saved = move.to;
        }
        return saved;
      }

      int movedInt(String key, int newDefault, List<_DefaultMove> moves) {
        int saved = intOr(key, newDefault);
        for (final _DefaultMove move in moves) {
          if (schema < move.version && saved == move.from) {
            saved = move.to.toInt();
          }
        }
        return saved;
      }

      final List<String> universe = (decoded['universe'] as List<dynamic>?)
              ?.whereType<String>()
              .toList() ??
          fallback.universe;
      return ScannerSettings(
        rsiPeriod: intOr('rsiPeriod', fallback.rsiPeriod),
        rsiMin: doubleOr('rsiMin', fallback.rsiMin),
        rsiMax: doubleOr('rsiMax', fallback.rsiMax),
        rsiGateMin: movedDouble(
            'rsiGateMin', fallback.rsiGateMin, const <_DefaultMove>[
          _DefaultMove(4, 50, 45),
        ]),
        rsiGateMax: movedDouble(
            'rsiGateMax', fallback.rsiGateMax, const <_DefaultMove>[
          _DefaultMove(4, 80, 75),
        ]),
        rsiSellMin: doubleOr('rsiSellMin', fallback.rsiSellMin),
        rsiSellMax: doubleOr('rsiSellMax', fallback.rsiSellMax),
        rsiSellGateMin: doubleOr('rsiSellGateMin', fallback.rsiSellGateMin),
        rsiSellGateMax: movedDouble(
            'rsiSellGateMax', fallback.rsiSellGateMax, const <_DefaultMove>[
          _DefaultMove(4, 50, 55),
        ]),
        emaShort: intOr('emaShort', fallback.emaShort),
        emaMedium: intOr('emaMedium', fallback.emaMedium),
        emaLong: intOr('emaLong', fallback.emaLong),
        slopeLookback: intOr('slopeLookback', fallback.slopeLookback),
        rsShortLookback: intOr('rsShortLookback', fallback.rsShortLookback),
        rsLongLookback: intOr('rsLongLookback', fallback.rsLongLookback),
        breakoutLookback: intOr('breakoutLookback', fallback.breakoutLookback),
        atrPeriod: intOr('atrPeriod', fallback.atrPeriod),
        volumeLookback: intOr('volumeLookback', fallback.volumeLookback),
        volumeMultiplier: movedDouble(
            'volumeMultiplier', fallback.volumeMultiplier, const <_DefaultMove>[
          _DefaultMove(4, 1.5, 1.2),
        ]),
        breakoutTolerancePct: movedDouble('breakoutTolerancePct',
            fallback.breakoutTolerancePct, const <_DefaultMove>[
          _DefaultMove(4, 1.5, 3.0),
        ]),
        volumeStrongMultiplier: movedDouble('volumeStrongMultiplier',
            fallback.volumeStrongMultiplier, const <_DefaultMove>[
          _DefaultMove(4, 2.0, 1.5),
        ]),
        volatilityFilterEnabled: boolOr(
            'volatilityFilterEnabled', fallback.volatilityFilterEnabled),
        minAtrPct: movedDouble(
            'minAtrPct', fallback.minAtrPct, const <_DefaultMove>[
          _DefaultMove(5, 1.0, 1.5),
        ]),
        maxAtrPct: movedDouble(
            'maxAtrPct', fallback.maxAtrPct, const <_DefaultMove>[
          _DefaultMove(5, 8.0, 7.0),
        ]),
        adxThreshold: movedDouble(
            'adxThreshold', fallback.adxThreshold, const <_DefaultMove>[
          _DefaultMove(4, 20, 15),
        ]),
        adxScoreThreshold: movedDouble(
            'adxScoreThreshold', fallback.adxScoreThreshold, const <_DefaultMove>[
          _DefaultMove(4, 25, 18),
        ]),
        minScoreStrong: movedInt(
            'minScoreStrong', fallback.minScoreStrong, const <_DefaultMove>[
          _DefaultMove(5, 80, 78),
        ]),
        minScoreCandidate: movedInt(
            'minScoreCandidate', fallback.minScoreCandidate, const <_DefaultMove>[
          _DefaultMove(5, 70, 68),
        ]),
        minScoreWatchlist: movedInt(
            'minScoreWatchlist', fallback.minScoreWatchlist, const <_DefaultMove>[
          _DefaultMove(4, 70, 65),
          _DefaultMove(5, 65, 62),
        ]),
        minScoreWeak: movedInt(
            'minScoreWeak', fallback.minScoreWeak, const <_DefaultMove>[
          _DefaultMove(4, 60, 50),
        ]),
        pullbackNearEmaShortPct: doubleOr('pullbackNearEmaShortPct',
            fallback.pullbackNearEmaShortPct),
        pullbackNearEmaMediumPct: doubleOr('pullbackNearEmaMediumPct',
            fallback.pullbackNearEmaMediumPct),
        reversalNearSupportPct: doubleOr(
            'reversalNearSupportPct', fallback.reversalNearSupportPct),
        minRewardRisk: movedDouble(
            'minRewardRisk', fallback.minRewardRisk, const <_DefaultMove>[
          _DefaultMove(5, 2.0, 1.5),
        ]),
        preferredRewardRisk:
            doubleOr('preferredRewardRisk', fallback.preferredRewardRisk),
        maxStopDistancePct: movedDouble(
            'maxStopDistancePct', fallback.maxStopDistancePct,
            const <_DefaultMove>[
          _DefaultMove(5, 10, 12),
        ]),
        requireStructureStop:
            boolOr('requireStructureStop', fallback.requireStructureStop),
        target2Enabled: boolOr('target2Enabled', fallback.target2Enabled),
        marketFilterEnabled:
            boolOr('marketFilterEnabled', fallback.marketFilterEnabled),
        marketRegimeFilterEnabled: boolOr(
            'marketRegimeFilterEnabled', fallback.marketRegimeFilterEnabled),
        sectorContextEnabled:
            boolOr('sectorContextEnabled', fallback.sectorContextEnabled),
        sectorFilterEnabled:
            boolOr('sectorFilterEnabled', fallback.sectorFilterEnabled),
        breadthContextEnabled:
            boolOr('breadthContextEnabled', fallback.breadthContextEnabled),
        liquidityEnabled: boolOr('liquidityEnabled', fallback.liquidityEnabled),
        minAverageTradedValue: doubleOr(
            'minAverageTradedValue', fallback.minAverageTradedValue),
        minAverageVolume:
            doubleOr('minAverageVolume', fallback.minAverageVolume),
        universeSize: movedInt(
            'universeSize', fallback.universeSize, const <_DefaultMove>[
          _DefaultMove(5, 120, 250),
        ]),
        maxStaleDays: intOr('maxStaleDays', fallback.maxStaleDays),
        hourlyConfirmationEnabled: boolOr(
            'hourlyConfirmationEnabled', fallback.hourlyConfirmationEnabled),
        minHourlyScore: movedInt(
            'minHourlyScore', fallback.minHourlyScore, const <_DefaultMove>[
          _DefaultMove(4, 15, 10),
          _DefaultMove(5, 10, 8),
        ]),
        hourlyRsiBuyMin: movedDouble(
            'hourlyRsiBuyMin', fallback.hourlyRsiBuyMin, const <_DefaultMove>[
          _DefaultMove(4, 52, 50),
        ]),
        hourlyRsiBuyMax: movedDouble(
            'hourlyRsiBuyMax', fallback.hourlyRsiBuyMax, const <_DefaultMove>[
          _DefaultMove(4, 70, 72),
        ]),
        hourlyRsiSellMin: movedDouble(
            'hourlyRsiSellMin', fallback.hourlyRsiSellMin, const <_DefaultMove>[
          _DefaultMove(4, 30, 28),
        ]),
        hourlyRsiSellMax: movedDouble(
            'hourlyRsiSellMax', fallback.hourlyRsiSellMax, const <_DefaultMove>[
          _DefaultMove(4, 48, 50),
        ]),
        hourlyAdxThreshold: movedDouble('hourlyAdxThreshold',
            fallback.hourlyAdxThreshold, const <_DefaultMove>[
          _DefaultMove(4, 20, 15),
        ]),
        hourlyVolumeMultiplier: movedDouble('hourlyVolumeMultiplier',
            fallback.hourlyVolumeMultiplier, const <_DefaultMove>[
          _DefaultMove(4, 1.2, 0.8),
        ]),
        riskPerTradePct:
            doubleOr('riskPerTradePct', fallback.riskPerTradePct),
        maxOpenPositions: intOr('maxOpenPositions', fallback.maxOpenPositions),
        maxPortfolioRiskPct:
            doubleOr('maxPortfolioRiskPct', fallback.maxPortfolioRiskPct),
        maxHoldingDays: intOr('maxHoldingDays', fallback.maxHoldingDays),
        accountEquity: doubleOr('accountEquity', fallback.accountEquity),
        trailingStopEnabled:
            boolOr('trailingStopEnabled', fallback.trailingStopEnabled),
        trailingAtrMultiple:
            doubleOr('trailingAtrMultiple', fallback.trailingAtrMultiple),
        brokeragePerOrder:
            doubleOr('brokeragePerOrder', fallback.brokeragePerOrder),
        slippageBps: doubleOr('slippageBps', fallback.slippageBps),
        sttPct: doubleOr('sttPct', fallback.sttPct),
        exchangeChargePct:
            doubleOr('exchangeChargePct', fallback.exchangeChargePct),
        sebiChargePct: doubleOr('sebiChargePct', fallback.sebiChargePct),
        gstPct: doubleOr('gstPct', fallback.gstPct),
        stampDutyPct: doubleOr('stampDutyPct', fallback.stampDutyPct),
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

/// One default change: [version] is the schema that introduced [to].
class _DefaultMove {
  const _DefaultMove(this.version, this.from, this.to);

  final int version;
  final double from;
  final double to;
}
