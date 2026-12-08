import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/candle.dart';
import '../scanner/indicator_calculator.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';

/// Daily price chart with EMA 20/50/200, volume and RSI 14.
///
/// Everything is computed from the candles already cached for the symbol, so
/// opening a stock never triggers an API call.
class PriceChart extends StatelessWidget {
  const PriceChart({super.key, required this.candles, required this.tone});

  final List<Candle> candles;

  /// Colour of the price line: bullish for buys, bearish for sells.
  final Color tone;

  static const Color ema20Color = Color(0xFF3D7BFF);
  static const Color ema50Color = Color(0xFFE0962B);
  static const Color ema200Color = Color(0xFF9B6BFF);
  static const int sessionsShown = 120;
  static const int rsiPeriod = 14;

  @override
  Widget build(BuildContext context) {
    final List<double> closes =
        candles.map((Candle c) => c.close).toList(growable: false);
    final List<double?> ema20 = IndicatorCalculator.ema(closes, 20);
    final List<double?> ema50 = IndicatorCalculator.ema(closes, 50);
    final List<double?> ema200 = IndicatorCalculator.ema(closes, 200);
    final List<double?> rsi = IndicatorCalculator.rsi(closes, rsiPeriod);

    final int from =
        closes.length > sessionsShown ? closes.length - sessionsShown : 0;
    final List<double> price = closes.sublist(from);
    final List<double> volume = candles
        .sublist(from)
        .map((Candle c) => c.volume)
        .toList(growable: false);
    final List<bool> rising = candles
        .sublist(from)
        .map((Candle c) => c.close >= c.open)
        .toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Wrap(
          spacing: 12,
          runSpacing: 4,
          children: <Widget>[
            _LegendItem(
              color: tone,
              label: 'Candles',
              value: formatPrice(closes.last),
            ),
            if (ema20.last != null)
              _LegendItem(
                color: ema20Color,
                label: 'EMA 20',
                value: formatPrice(ema20.last),
              ),
            if (ema50.last != null)
              _LegendItem(
                color: ema50Color,
                label: 'EMA 50',
                value: formatPrice(ema50.last),
              ),
            if (ema200.last != null)
              _LegendItem(
                color: ema200Color,
                label: 'EMA 200',
                value: formatPrice(ema200.last),
              ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 170,
          width: double.infinity,
          child: CustomPaint(
            painter: _PricePainter(
              price: price,
              ema20: ema20.sublist(from),
              ema50: ema50.sublist(from),
              ema200: ema200.sublist(from),
              tone: tone,
            ),
          ),
        ),
        const SizedBox(height: 4),
        SizedBox(
          height: 46,
          width: double.infinity,
          child: CustomPaint(
            painter: _VolumePainter(volume: volume, rising: rising),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: <Widget>[
            Text(
              'RSI $rsiPeriod',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: AppColors.muted,
              ),
            ),
            const Spacer(),
            if (rsi.last != null)
              Text(
                rsi.last!.toStringAsFixed(1),
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
          ],
        ),
        const SizedBox(height: 2),
        SizedBox(
          height: 54,
          width: double.infinity,
          child: CustomPaint(
            painter: _RsiPainter(series: rsi.sublist(from)),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Daily candles · ${candles.length} cached · last ${price.length} shown',
          style: TextStyle(fontSize: 10, color: AppColors.muted),
        ),
      ],
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({
    required this.color,
    required this.label,
    required this.value,
  });

  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          '$label ',
          style: TextStyle(fontSize: 10, color: AppColors.muted),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: AppColors.ink,
          ),
        ),
      ],
    );
  }
}

/// Shared helpers for the three panels.
class _PanelBase {
  const _PanelBase();

  void grid(Canvas canvas, Size size, {int lines = 3}) {
    final Paint paint = Paint()
      ..color = AppColors.divider
      ..strokeWidth = 1;
    for (int i = 0; i <= lines; i++) {
      final double y = size.height * i / lines;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  Path? linePath(
    List<double?> series,
    double Function(int) x,
    double Function(double) y,
  ) {
    final Path path = Path();
    bool started = false;
    for (int i = 0; i < series.length; i++) {
      final double? value = series[i];
      if (value == null) continue;
      final Offset point = Offset(x(i), y(value));
      if (!started) {
        path.moveTo(point.dx, point.dy);
        started = true;
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    return started ? path : null;
  }

  double xAt(int index, int length, double width) =>
      length <= 1 ? 0 : index / (length - 1) * width;

  void label(
    Canvas canvas,
    String text,
    Offset at, {
    bool rightAligned = false,
    double fontSize = 9,
    required Color color,
  }) {
    final TextPainter painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(fontSize: fontSize, color: color),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(
      canvas,
      Offset(rightAligned ? at.dx - painter.width : at.dx, at.dy),
    );
  }
}

class _PricePainter extends CustomPainter {
  _PricePainter({
    required this.price,
    required this.ema20,
    required this.ema50,
    required this.ema200,
    required this.tone,
  });

  final List<double> price;
  final List<double?> ema20;
  final List<double?> ema50;
  final List<double?> ema200;
  final Color tone;

  static const _PanelBase _base = _PanelBase();

  @override
  void paint(Canvas canvas, Size size) {
    if (price.isEmpty || size.width <= 0) return;
    final List<double> all = <double>[
      ...price,
      ...ema20.whereType<double>(),
      ...ema50.whereType<double>(),
      ...ema200.whereType<double>(),
    ];
    double min = all.reduce(math.min);
    double max = all.reduce(math.max);
    if ((max - min).abs() < 1e-9) {
      max += 1;
      min -= 1;
    }
    final double pad = (max - min) * 0.06;
    min -= pad;
    max += pad;

    double y(double value) =>
        size.height - (value - min) / (max - min) * size.height;
    double x(int index) => _base.xAt(index, price.length, size.width);

    _base.grid(canvas, size);
    _base.label(canvas, formatPrice(max), Offset(size.width - 2, 1),
        rightAligned: true, color: AppColors.muted);
    _base.label(
        canvas, formatPrice(min), Offset(size.width - 2, size.height - 12),
        rightAligned: true, color: AppColors.muted);

    void draw(List<double?> series, Color color, double width) {
      final Path? path = _base.linePath(series, x, y);
      if (path == null) return;
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..strokeJoin = StrokeJoin.round,
      );
    }

    draw(ema200, PriceChart.ema200Color, 1.3);
    draw(ema50, PriceChart.ema50Color, 1.3);
    draw(ema20, PriceChart.ema20Color, 1.3);
    draw(price.map((double c) => c).toList(), tone, 1.8);
  }

  @override
  bool shouldRepaint(_PricePainter oldDelegate) =>
      oldDelegate.price != price ||
      oldDelegate.ema20 != ema20 ||
      oldDelegate.tone != tone;
}

class _VolumePainter extends CustomPainter {
  _VolumePainter({required this.volume, required this.rising});

  final List<double> volume;
  final List<bool> rising;

  static const _PanelBase _base = _PanelBase();

  @override
  void paint(Canvas canvas, Size size) {
    if (volume.isEmpty || size.width <= 0) return;
    final double max = volume.reduce(math.max);
    if (max <= 0) return;
    final double step = size.width / volume.length;
    final double barWidth = math.max(1, step * 0.6);
    for (int i = 0; i < volume.length; i++) {
      final double height = volume[i] / max * (size.height - 2);
      final double left = i * step + (step - barWidth) / 2;
      canvas.drawRect(
        Rect.fromLTWH(left, size.height - height, barWidth, height),
        Paint()
          ..color = (rising[i] ? AppColors.bullish : AppColors.bearish)
              .withValues(alpha: 0.55),
      );
    }
    _base.label(canvas, 'Vol', Offset(0, 0), color: AppColors.muted);
  }

  @override
  bool shouldRepaint(_VolumePainter oldDelegate) =>
      oldDelegate.volume != volume;
}

class _RsiPainter extends CustomPainter {
  _RsiPainter({required this.series});

  final List<double?> series;

  static const _PanelBase _base = _PanelBase();

  @override
  void paint(Canvas canvas, Size size) {
    if (series.isEmpty || size.width <= 0) return;
    double y(double value) => size.height - value / 100 * size.height;
    double x(int index) => _base.xAt(index, series.length, size.width);

    final Paint band = Paint()
      ..color = AppColors.divider
      ..strokeWidth = 1;
    for (final double level in <double>[30, 70]) {
      canvas.drawLine(Offset(0, y(level)), Offset(size.width, y(level)), band);
      _base.label(canvas, level.toInt().toString(), Offset(1, y(level) - 11),
          color: AppColors.muted);
    }

    final Path? path = _base.linePath(series, x, y);
    if (path != null) {
      canvas.drawPath(
        path,
        Paint()
          ..color = AppColors.accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }
  }

  @override
  bool shouldRepaint(_RsiPainter oldDelegate) => oldDelegate.series != series;
}
