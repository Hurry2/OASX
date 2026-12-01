import 'dart:async';

import 'package:get/get.dart';
import 'package:oasx/api/api_client.dart';
import 'package:oasx/modules/weekly_planner/models/weekly_planner_models.dart';

/// Filters [dateKeys] (`YYYY-MM-DD`) to dates within the current week
/// (Monday through Sunday) containing [referenceDate].
List<String> filterCurrentWeekDateKeys(
  Iterable<String> dateKeys, {
  DateTime? referenceDate,
}) {
  final now = referenceDate ?? DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final weekStart = today.subtract(Duration(days: today.weekday - 1));
  final weekEnd = weekStart.add(const Duration(days: 6));
  final result = <String>[];
  for (final raw in dateKeys) {
    final trimmed = raw.trim();
    final parsed = DateTime.tryParse(trimmed);
    if (parsed == null) continue;
    final day = DateTime(parsed.year, parsed.month, parsed.day);
    if (!day.isBefore(weekStart) && !day.isAfter(weekEnd)) {
      result.add(trimmed);
    }
  }
  return result;
}

/// Maps a weekly planner task key or title (lowercase) to additional
/// statistics task keys (lowercase) that count as completing it.
const List<String> _sixRealmsStatKeys = [
  'moonsea',
  'peacockkingdom',
  'purebuddha',
  '月之海椒图',
  '孔雀国觉',
  '净佛刹茨木',
];

const Map<String, List<String>> _taskCompletionAliases = {
  'sixrealms': _sixRealmsStatKeys,
  'sixrealmsgate': _sixRealmsStatKeys,
  'six_realms_gate': _sixRealmsStatKeys,
  '六道之门': _sixRealmsStatKeys,
};

/// Manages weekly task counts and schedule editing for an OAS config.
class WeeklyPlannerController extends GetxController {
  final summary = Rxn<WeeklyPlannerSummary>();
  final loading = false.obs;
  final error = ''.obs;
  final activeScript = ''.obs;
  final previewDay = 0.obs;
  final filterDay = 0.obs;
  final onlyWeekly = true.obs;
  final searchQuery = ''.obs;
  final completedTasksByWeekday = <int, Set<String>>{}.obs;

  /// Returns whether [task] has a recorded execution on [weekday] (`1`..`7`)
  /// within the current week.
  bool isTaskCompletedOnWeekday(WeeklyPlannerTask task, int weekday) {
    final dayTasks = completedTasksByWeekday[weekday];
    if (dayTasks == null || dayTasks.isEmpty) return false;
    return _matchesAnyCompletedKey(task, dayTasks);
  }

  /// Returns whether [task] has at least one recorded execution this week.
  bool isTaskCompletedThisWeek(WeeklyPlannerTask task) {
    for (final dayTasks in completedTasksByWeekday.values) {
      if (_matchesAnyCompletedKey(task, dayTasks)) {
        return true;
      }
    }
    return false;
  }

  bool _matchesAnyCompletedKey(
    WeeklyPlannerTask task,
    Set<String> completedKeys,
  ) {
    final candidates = <String>{
      task.task.trim().toLowerCase(),
      task.title.trim().toLowerCase(),
      task.displayTitle.trim().toLowerCase(),
    }..removeWhere((e) => e.isEmpty);

    for (final key in candidates) {
      if (completedKeys.contains(key)) {
        return true;
      }
      final aliases = _taskCompletionAliases[key];
      if (aliases != null &&
          aliases.any(
            (alias) => completedKeys.any(
              (statKey) => statKey == alias || statKey.contains(alias),
            ),
          )) {
        return true;
      }
    }
    return false;
  }

  Future<void> loadForConfig(String scriptName, {bool force = false}) async {
    final trimmed = scriptName.trim();
    if (trimmed.isEmpty) {
      activeScript.value = '';
      summary.value = null;
      completedTasksByWeekday.clear();
      return;
    }
    if (!force && activeScript.value == trimmed && summary.value != null) {
      return;
    }
    if (activeScript.value != trimmed) {
      completedTasksByWeekday.clear();
    }
    activeScript.value = trimmed;
    loading.value = true;
    error.value = '';
    unawaited(_loadCurrentWeekCompletedTasks(trimmed));
    try {
      final loaded = await ApiClient().getWeeklyPlannerSummary(trimmed);
      summary.value = loaded;
      if (previewDay.value == 0) {
        previewDay.value = loaded.todayWeekday;
      }
    } catch (e) {
      error.value = e.toString();
    } finally {
      loading.value = false;
    }
  }

  Future<void> _loadCurrentWeekCompletedTasks(String scriptName) async {
    try {
      final dateList = await ApiClient().getScriptStatisticsDates(scriptName);
      if (activeScript.value != scriptName) return;
      final currentWeekDates = filterCurrentWeekDateKeys(dateList.dates);
      if (currentWeekDates.isEmpty) {
        completedTasksByWeekday.clear();
        return;
      }
      final days = await Future.wait(
        currentWeekDates.map((dateKey) async {
          final day =
              await ApiClient().getScriptStatisticsDay(scriptName, dateKey);
          return MapEntry(dateKey, day);
        }),
      );
      if (activeScript.value != scriptName) return;
      final byWeekday = <int, Set<String>>{};
      for (final entry in days) {
        final parsedDate = DateTime.tryParse(entry.key);
        if (parsedDate == null) continue;
        final dayTasks =
            byWeekday.putIfAbsent(parsedDate.weekday, () => <String>{});
        for (final taskEntry in entry.value.tasks.entries) {
          if (taskEntry.value.runCount > 0 ||
              taskEntry.value.totalDurationSeconds > 0) {
            final key = taskEntry.key.trim().toLowerCase();
            if (key.isNotEmpty) {
              dayTasks.add(key);
            }
          }
        }
      }
      completedTasksByWeekday
        ..clear()
        ..addAll(byWeekday);
    } catch (_) {
      // Keep the weekly planner usable if statistics are unavailable.
    }
  }

  void selectPreviewDay(int day) {
    previewDay.value = day;
  }

  List<WeeklyPlannerTask> previewTasksForDay(int day) {
    final data = summary.value;
    if (data == null || day < 1 || day > 7) return const [];
    final list = data.tasks
        .where((t) => t.enable && t.assignedDays.contains(day))
        .toList();
    list.sort((a, b) {
      final timeCmp = _nextRunMinutesOfDay(a).compareTo(_nextRunMinutesOfDay(b));
      if (timeCmp != 0) return timeCmp;
      return a.priority.compareTo(b.priority);
    });
    return list;
  }

  static int _nextRunMinutesOfDay(WeeklyPlannerTask task) {
    final raw = task.nextRun.trim();
    if (raw.length >= 16) {
      final parsed = DateTime.tryParse(raw.replaceFirst(' ', 'T'));
      if (parsed != null) {
        return parsed.hour * 60 + parsed.minute;
      }
      final hh = int.tryParse(raw.substring(11, 13));
      final mm = int.tryParse(raw.substring(14, 16));
      if (hh != null && mm != null) {
        return hh * 60 + mm;
      }
    }
    return 1 << 20;
  }

  void toggleFilterDay(int day) {
    filterDay.value = filterDay.value == day ? 0 : day;
  }

  List<WeeklyPlannerTask> get filteredTasks {
    final data = summary.value;
    if (data == null) return const [];
    final kw = searchQuery.value.trim().toLowerCase();
    final day = filterDay.value;
    final weeklyOnly = onlyWeekly.value;
    return data.tasks.where((t) {
      if (weeklyOnly &&
          !t.isWeeklyMenu &&
          t.weeklyDays.isEmpty &&
          t.assignedDays.isEmpty) {
        return false;
      }
      if (day > 0 && !t.assignedDays.contains(day)) return false;
      if (kw.isNotEmpty &&
          !t.displayTitle.toLowerCase().contains(kw) &&
          !t.title.toLowerCase().contains(kw) &&
          !t.task.toLowerCase().contains(kw)) {
        return false;
      }
      return true;
    }).toList();
  }

  Future<void> toggleTaskDay(WeeklyPlannerTask task, int day) async {
    final script = activeScript.value;
    if (script.isEmpty) return;
    final set = task.weeklyDays
        .split(',')
        .map((e) => int.tryParse(e.trim()))
        .whereType<int>()
        .where((e) => e >= 1 && e <= 7)
        .toSet();
    if (set.contains(day)) {
      set.remove(day);
    } else {
      set.add(day);
    }
    final sorted = set.toList()..sort();
    await ApiClient().updateWeeklyPlannerTask(
      script,
      task.task,
      weeklyDays: sorted.join(','),
    );
    await loadForConfig(script, force: true);
  }

  Future<void> setTaskEnable(WeeklyPlannerTask task, bool enable) async {
    final script = activeScript.value;
    if (script.isEmpty) return;
    await ApiClient().updateWeeklyPlannerTask(
      script,
      task.task,
      enable: enable,
    );
    await loadForConfig(script, force: true);
  }

  Future<void> setTaskNextRunNow(WeeklyPlannerTask task) async {
    final script = activeScript.value;
    if (script.isEmpty) return;
    await ApiClient().updateWeeklyPlannerTask(
      script,
      task.task,
      nextRun: 'now',
    );
    await loadForConfig(script, force: true);
  }

  Future<void> clearTaskDays(WeeklyPlannerTask task) async {
    final script = activeScript.value;
    if (script.isEmpty) return;
    await ApiClient().updateWeeklyPlannerTask(
      script,
      task.task,
      weeklyDays: '',
    );
    await loadForConfig(script, force: true);
  }
}
