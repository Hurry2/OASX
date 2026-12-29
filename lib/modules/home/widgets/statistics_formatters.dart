import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:oasx/modules/home/models/script_statistics_models.dart';
import 'package:oasx/translation/i18n_content.dart';

/// Formats seconds into a readable duration label.
String formatStatisticsDuration(double seconds) {
  if (seconds <= 0) {
    return '0s';
  }
  final rounded = seconds.round();
  final duration = Duration(seconds: rounded);
  final hours = duration.inHours;
  final minutes = duration.inMinutes.remainder(60);
  final remainingSeconds = duration.inSeconds.remainder(60);
  if (hours > 0) {
    return '${hours}h ${minutes}m ${remainingSeconds}s';
  }
  if (minutes > 0) {
    return '${minutes}m ${remainingSeconds}s';
  }
  return '${remainingSeconds}s';
}

/// Formats timestamps used by the statistics payload.
String formatStatisticsDateTime(DateTime? value) {
  if (value == null) {
    return '--';
  }
  return DateFormat('MM-dd HH:mm:ss').format(value);
}

/// Formats timestamps into an hour-minute label.
String formatStatisticsClockTime(DateTime? value) {
  if (value == null) {
    return '--';
  }
  return DateFormat('HH:mm').format(value);
}

/// Formats timestamps into an hour-minute-second label.
String formatStatisticsClockTimePrecise(DateTime? value) {
  if (value == null) {
    return '--';
  }
  return DateFormat('HH:mm:ss').format(value);
}

/// Formats a day key for chip labels.
String formatStatisticsDayLabel(String dayKey) {
  final value = DateTime.tryParse(dayKey);
  if (value == null) {
    return dayKey;
  }
  return DateFormat('MM-dd').format(value);
}

/// Formats a day key as a `yyyy-MM` month label.
///
/// Used by the storage trend axis when it is bucketed by month, where `MM-dd`
/// would wrongly suggest a single day.
String formatStatisticsMonthLabel(String dayKey) {
  final value = DateTime.tryParse(dayKey);
  if (value == null) {
    return dayKey;
  }
  return DateFormat('yyyy-MM').format(value);
}

/// Formats generic metric values used by the historical chart.
String formatStatisticsMetricValue(double value, {bool duration = false}) {
  if (duration) {
    return formatStatisticsDuration(value);
  }
  if (value == value.roundToDouble()) {
    return value.toInt().toString();
  }
  return value.toStringAsFixed(2);
}

/// Formats metric values according to the selected statistics metric.
String formatStatisticsMetricByType(
  double value,
  ScriptStatisticsChartMetric metric,
) {
  return formatStatisticsMetricValue(
    value,
    duration: statisticsMetricUsesDuration(metric),
  );
}

/// Formats a placement rank label (e.g. `第1名` / `#1`).
String formatStatisticsRank(int rank) {
  return I18n.homeStatsRankLabel.trParams({'rank': '$rank'});
}

/// Formats a placement rank histogram into a compact summary string.
String formatStatisticsRankCounts(Map<int, int> rankCounts) {
  if (rankCounts.isEmpty) {
    return '';
  }
  final sortedEntries = rankCounts.entries.toList()
    ..sort((left, right) => left.key.compareTo(right.key));
  return sortedEntries
      .where((entry) => entry.key > 0 && entry.value > 0)
      .map((entry) => '${formatStatisticsRank(entry.key)}×${entry.value}')
      .join(' · ');
}

/// Formats a selected run range for the detail header.
String formatStatisticsTimeRange(DateTime? start, DateTime? end) {
  return '${formatStatisticsDateTime(start)} -> ${formatStatisticsDateTime(end)}';
}

/// Formats a selected run range using clock-only labels.
String formatStatisticsClockTimeRange(DateTime? start, DateTime? end) {
  return '${formatStatisticsClockTimePrecise(start)} -> ${formatStatisticsClockTimePrecise(end)}';
}

final Map<String, String> _statisticsTaskLabelCache = <String, String>{};

/// Looks [taskName] up in one translation [table], ignoring case; returns `''`
/// when missing.
String localizeStatisticsTaskNameFrom(
  String taskName,
  Map<String, String> table,
) {
  final trimmed = taskName.trim();
  if (trimmed.isEmpty) {
    return '';
  }
  final direct = table[trimmed];
  if (direct != null) {
    return direct;
  }
  final wanted = trimmed.toLowerCase();
  for (final entry in table.entries) {
    if (entry.key.toLowerCase() == wanted) {
      return entry.value;
    }
  }
  return '';
}

/// Localizes a statistics task key, falling back to case-insensitive lookup
/// for uppercase keys emitted on midnight-split / cross-day records.
String localizeStatisticsTaskName(String taskName) {
  final trimmed = taskName.trim();
  if (trimmed.isEmpty) {
    return '';
  }
  final direct = trimmed.tr;
  if (direct != trimmed) {
    return direct;
  }
  final locale = Get.locale ?? Get.fallbackLocale ?? const Locale('zh', 'CN');
  final cacheKey = '${locale.toString()}|${trimmed.toLowerCase()}';
  final cached = _statisticsTaskLabelCache[cacheKey];
  if (cached != null) {
    return cached;
  }
  final table =
      Get.translations[locale.toString()] ??
      Get.translations['zh_CN'] ??
      const <String, String>{};
  final translated = localizeStatisticsTaskNameFrom(trimmed, table);
  final resolved = translated.isEmpty ? trimmed : translated;
  _statisticsTaskLabelCache[cacheKey] = resolved;
  return resolved;
}
