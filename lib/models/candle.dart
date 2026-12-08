/// A single daily OHLCV candle.
class Candle {
  const Candle({
    required this.timestamp,
    required this.open,
    required this.high,
    required this.low,
    required this.close,
    required this.volume,
  });

  final DateTime timestamp;
  final double open;
  final double high;
  final double low;
  final double close;
  final double volume;

  /// Price fields must be positive and the range must be coherent.
  bool get isValid =>
      open > 0 &&
      high > 0 &&
      low > 0 &&
      close > 0 &&
      high >= low &&
      high >= close &&
      high >= open &&
      low <= close &&
      low <= open &&
      !volume.isNaN &&
      volume >= 0;

  /// Parses a FYERS history row: `[epochSeconds, o, h, l, c, v]`.
  static Candle? fromFyersRow(List<dynamic> row) {
    if (row.length < 6) return null;
    final dynamic rawTime = row[0];
    final int? epoch = switch (rawTime) {
      final int value => value,
      final num value => value.toInt(),
      final String value => int.tryParse(value),
      _ => null,
    };
    double? num_(int index) {
      final dynamic value = row[index];
      if (value is num) return value.toDouble();
      if (value is String) return double.tryParse(value);
      return null;
    }

    final double? open = num_(1);
    final double? high = num_(2);
    final double? low = num_(3);
    final double? close = num_(4);
    final double volume = num_(5) ?? 0;
    if (epoch == null ||
        open == null ||
        high == null ||
        low == null ||
        close == null) {
      return null;
    }
    return Candle(
      timestamp: DateTime.fromMillisecondsSinceEpoch(epoch * 1000, isUtc: true)
          .toLocal(),
      open: open,
      high: high,
      low: low,
      close: close,
      volume: volume,
    );
  }

  Map<String, dynamic> toJson() => {
        't': timestamp.millisecondsSinceEpoch,
        'o': open,
        'h': high,
        'l': low,
        'c': close,
        'v': volume,
      };

  static Candle? fromJson(Map<String, dynamic> json) {
    final double? open = (json['o'] as num?)?.toDouble();
    final double? high = (json['h'] as num?)?.toDouble();
    final double? low = (json['l'] as num?)?.toDouble();
    final double? close = (json['c'] as num?)?.toDouble();
    final int? time = (json['t'] as num?)?.toInt();
    if (open == null ||
        high == null ||
        low == null ||
        close == null ||
        time == null) {
      return null;
    }
    return Candle(
      timestamp: DateTime.fromMillisecondsSinceEpoch(time),
      open: open,
      high: high,
      low: low,
      close: close,
      volume: (json['v'] as num?)?.toDouble() ?? 0,
    );
  }

  /// Exchange session day (IST, no time component).
  ///
  /// NSE sessions are defined in India Standard Time, so the day is derived in
  /// IST rather than in the device's timezone.
  DateTime get sessionDate {
    final DateTime ist =
        timestamp.toUtc().add(const Duration(hours: 5, minutes: 30));
    return DateTime(ist.year, ist.month, ist.day);
  }

  @override
  String toString() =>
      'Candle(${sessionDate.toIso8601String()}, c=$close, v=$volume)';
}
