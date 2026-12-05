import 'package:intl/intl.dart';

final NumberFormat _priceFormat = NumberFormat('#,##0.00');
final NumberFormat _compactFormat = NumberFormat.compact();
final DateFormat _timeFormat = DateFormat('dd MMM yyyy, HH:mm');

String formatPrice(double? value) =>
    value == null ? '—' : _priceFormat.format(value);

String formatPercent(double? value, {int decimals = 2}) {
  if (value == null) return '—';
  final String sign = value > 0 ? '+' : '';
  return '$sign${value.toStringAsFixed(decimals)}%';
}

String formatSigned(double? value, {int decimals = 1}) {
  if (value == null) return '—';
  final String sign = value > 0 ? '+' : '';
  return '$sign${value.toStringAsFixed(decimals)}';
}

String formatVolume(double? value) =>
    value == null ? '—' : _compactFormat.format(value);

String formatDateTime(DateTime? value) =>
    value == null ? '—' : _timeFormat.format(value);

String formatDate(DateTime? value) =>
    value == null ? '—' : DateFormat('dd MMM yyyy').format(value);

String formatClock(DateTime? value) =>
    value == null ? '—' : DateFormat('HH:mm').format(value);

String formatClockSeconds(DateTime? value) =>
    value == null ? '—' : DateFormat('HH:mm:ss').format(value);

/// "today", "yesterday", "3 days ago".
String formatAge(DateTime? value) {
  if (value == null) return 'no data';
  final DateTime now = DateTime.now();
  final DateTime day = DateTime(value.year, value.month, value.day);
  final DateTime today = DateTime(now.year, now.month, now.day);
  final int days = today.difference(day).inDays;
  if (days <= 0) return 'today';
  if (days == 1) return 'yesterday';
  return '$days days ago';
}
