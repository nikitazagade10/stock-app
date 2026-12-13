import '../models/scan_result.dart';

/// Colour tone of a filter, used by the UI.
enum FilterTone { ok, failed, unknown }

/// Shared helper for the mandatory-filter lists of the BUY and SELL engines.
class FilterList {
  const FilterList._();

  static FilterCheck check({
    required String key,
    required String label,
    required bool passed,
    required String detail,
  }) =>
      FilterCheck(key: key, label: label, passed: passed, detail: detail);
}
