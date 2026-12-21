import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:oasx/modules/home/controllers/dashboard_controller.dart';
import 'package:oasx/modules/weekly_planner/models/weekly_planner_models.dart';
import 'package:oasx/modules/weekly_planner/weekly_planner_controller.dart';
import 'package:oasx/translation/i18n_content.dart';
import 'package:oasx/utils/app_snackbar.dart';

/// Detail subpage for viewing and arranging weekly task schedules.
class WeeklyPlannerView extends StatefulWidget {
  const WeeklyPlannerView({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<WeeklyPlannerView> createState() => _WeeklyPlannerViewState();
}

class _WeeklyPlannerViewState extends State<WeeklyPlannerView> {
  static const _dayLabels = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
  static const _shortLabels = ['一', '二', '三', '四', '五', '六', '日'];
  late final TextEditingController _searchController;

  WeeklyPlannerController get _controller => Get.find<WeeklyPlannerController>();

  @override
  void initState() {
    super.initState();
    _controller.searchQuery.value = '';
    _searchController = TextEditingController();
    final args = Get.arguments;
    final scriptName = args is Map ? (args['scriptName'] ?? '').toString() : '';
    if (scriptName.isNotEmpty) {
      unawaited(_controller.loadForConfig(scriptName, force: true));
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final body = _buildBody(context);
    if (widget.embedded) {
      return body;
    }
    return Scaffold(
      appBar: AppBar(
        title: Obx(() {
          final name = _controller.activeScript.value;
          return Text(name.isEmpty ? '周常任务排期' : '周常任务排期 · $name');
        }),
        actions: [
          IconButton(
            tooltip: '刷新',
            onPressed: () =>
                _controller.loadForConfig(_controller.activeScript.value, force: true),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: body,
    );
  }

  Widget _buildBody(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Obx(() {
        final summary = _controller.summary.value;
        if (_controller.loading.value && summary == null) {
          return const Center(child: CircularProgressIndicator());
        }
        if (_controller.error.value.isNotEmpty && summary == null) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_controller.error.value, style: TextStyle(color: scheme.error)),
                const SizedBox(height: 8),
                ElevatedButton(
                  onPressed: () => _controller.loadForConfig(
                    _controller.activeScript.value,
                    force: true,
                  ),
                  child: const Text('重试'),
                ),
              ],
            ),
          );
        }

        final tasks = _controller.filteredTasks;
        final today = summary?.todayWeekday ?? DateTime.now().weekday;
        final activeFilterDay = _controller.filterDay.value;

        final isCompactWidth = MediaQuery.sizeOf(context).width < 680;
        final dayCards = <Widget>[
          for (var d = 1; d <= 7; d++) ...[
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => _controller.toggleFilterDay(d),
              child: Container(
                constraints: isCompactWidth
                    ? const BoxConstraints(minWidth: 92)
                    : null,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                decoration: BoxDecoration(
                  color: activeFilterDay == d
                      ? scheme.primaryContainer
                      : (d == today
                          ? scheme.secondaryContainer.withValues(alpha: 0.45)
                          : scheme.surfaceContainerLowest),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: activeFilterDay == d
                        ? scheme.primary
                        : (d == today ? scheme.secondary : scheme.outlineVariant),
                    width: activeFilterDay == d ? 1.5 : 1,
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  mainAxisSize:
                      isCompactWidth ? MainAxisSize.min : MainAxisSize.max,
                  children: [
                    Text(
                      d == today
                          ? '${_dayLabels[d - 1]} · 今'
                          : _dayLabels[d - 1],
                      style: TextStyle(
                        fontWeight:
                            d == today ? FontWeight.w700 : FontWeight.w600,
                      ),
                    ),
                    if (isCompactWidth) const SizedBox(width: 8),
                    CircleAvatar(
                      radius: 12,
                      backgroundColor: scheme.primary,
                      foregroundColor: scheme.onPrimary,
                      child: Text(
                        '${summary?.counts[d] ?? 0}',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (d < 7) const SizedBox(width: 8),
          ],
        ];

        return Padding(
          padding: EdgeInsets.all(isCompactWidth ? 8 : 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Mon-Sun count cards
              if (isCompactWidth)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(children: dayCards),
                )
              else
                Row(
                  children: [
                    for (final w in dayCards)
                      w is SizedBox ? w : Expanded(child: w),
                  ],
                ),
              const SizedBox(height: 12),
              // Filter toolbar
              Wrap(
                spacing: 10,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilterChip(
                    label: const Text('仅看周常 / 已设周几'),
                    selected: _controller.onlyWeekly.value,
                    onSelected: (v) => _controller.onlyWeekly.value = v,
                  ),
                  if (activeFilterDay > 0)
                    InputChip(
                      label: Text('筛选: ${_dayLabels[activeFilterDay - 1]}'),
                      onDeleted: () => _controller.filterDay.value = 0,
                    ),
                  SizedBox(
                    width: isCompactWidth ? double.infinity : 240,
                    child: TextField(
                      controller: _searchController,
                      autocorrect: false,
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: '搜索任务名...',
                        prefixIcon: const Icon(Icons.search, size: 18),
                        suffixIcon: _controller.searchQuery.value.isNotEmpty
                            ? IconButton(
                                tooltip: '清空',
                                icon: const Icon(Icons.close, size: 16),
                                onPressed: () {
                                  _searchController.clear();
                                  _controller.searchQuery.value = '';
                                },
                              )
                            : null,
                        border: const OutlineInputBorder(),
                      ),
                      onChanged: (v) => _controller.searchQuery.value = v,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // Task table
              Expanded(
                child: Card(
                  child: tasks.isEmpty
                      ? const Center(child: Text('当前筛选条件下没有任务'))
                      : Scrollbar(
                          child: ListView.separated(
                            keyboardDismissBehavior:
                                ScrollViewKeyboardDismissBehavior.onDrag,
                            itemCount: tasks.length,
                            separatorBuilder: (_, __) =>
                                const Divider(height: 1),
                            itemBuilder: (context, index) =>
                                _buildTaskRow(context, tasks[index]),
                          ),
                        ),
                ),
              ),
            ],
          ),
        );
      });
  }

  Widget _buildTaskRow(BuildContext context, WeeklyPlannerTask task) {
    final scheme = Theme.of(context).colorScheme;
    final selected = task.weeklyDays
        .split(',')
        .map((e) => int.tryParse(e.trim()))
        .whereType<int>()
        .toSet();

    final titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                task.displayTitle,
                style: const TextStyle(fontWeight: FontWeight.w600),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: task.isWeeklyMenu
                    ? scheme.primaryContainer
                    : scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                task.extraLabel.isNotEmpty
                    ? task.extraLabel
                    : (task.isWeeklyMenu ? '周常' : task.displayGroup),
                style: TextStyle(
                  fontSize: 10,
                  color: task.isWeeklyMenu
                      ? scheme.onPrimaryContainer
                      : scheme.onSurfaceVariant,
                ),
              ),
            ),
            Obx(() {
              final filterDay = _controller.filterDay.value;
              final targetDay = filterDay > 0
                  ? filterDay
                  : (_controller.summary.value?.todayWeekday ??
                      DateTime.now().weekday);
              if (!_controller.isTaskCompletedOnWeekday(task, targetDay)) {
                return const SizedBox.shrink();
              }
              final badgeText = filterDay > 0 ? '当天已完成' : '今日已完成';
              return Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.green.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: Colors.green.withValues(alpha: 0.45),
                      width: 0.7,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.check_circle_rounded,
                        size: 11,
                        color: Colors.green,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        badgeText,
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: Colors.green,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ],
        ),
        Text(
          task.task,
          style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
        ),
      ],
    );

    final dayChips = Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (var d = 1; d <= 7; d++)
          _WeekdayToggleChip(
            label: _shortLabels[d - 1],
            selected: selected.contains(d),
            onTap: () => _controller.toggleTaskDay(task, d),
          ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 680) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: titleBlock),
                    const SizedBox(width: 8),
                    Switch(
                      value: task.enable,
                      onChanged: (v) => _controller.setTaskEnable(task, v),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                dayChips,
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        task.nextRun,
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    _buildTaskActions(context, task, selected),
                  ],
                ),
              ],
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              SizedBox(width: 200, child: titleBlock),
              Switch(
                value: task.enable,
                onChanged: (v) => _controller.setTaskEnable(task, v),
              ),
              const SizedBox(width: 12),
              Expanded(child: dayChips),
              const SizedBox(width: 12),
              SizedBox(
                width: 144,
                child: Text(
                  task.nextRun,
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              _buildTaskActions(context, task, selected),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTaskActions(
    BuildContext context,
    WeeklyPlannerTask task,
    Set<int> selected,
  ) {
    final canClear = selected.isNotEmpty;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildActionIcon(
          icon: Icons.flash_on_rounded,
          tooltip: I18n.homeQuickRun.tr,
          onPressed: () => _quickSchedule(task, true),
        ),
        _buildActionIcon(
          icon: Icons.schedule_rounded,
          tooltip: I18n.homeQuickWait.tr,
          onPressed: () => _quickSchedule(task, false),
        ),
        _buildActionIcon(
          icon: Icons.tune_rounded,
          tooltip: I18n.homeOpenTaskParams.tr,
          onPressed: () => _openTaskParams(context, task),
        ),
        _buildActionIcon(
          icon: Icons.event_busy_rounded,
          tooltip: '清空周几',
          onPressed: canClear ? () => _controller.clearTaskDays(task) : null,
        ),
      ],
    );
  }

  Widget _buildActionIcon({
    required IconData icon,
    required String tooltip,
    required VoidCallback? onPressed,
  }) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      iconSize: 18,
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 32, height: 32),
      icon: Icon(icon),
    );
  }

  Future<void> _quickSchedule(WeeklyPlannerTask task, bool runNow) async {
    final scriptName = _controller.activeScript.value.trim();
    if (scriptName.isEmpty) return;
    if (Get.isRegistered<HomeDashboardController>()) {
      final dashboard = Get.find<HomeDashboardController>();
      final ok = await dashboard.quickScheduleTask(
        scriptName: scriptName,
        taskName: task.task,
        runNow: runNow,
      );
      if (ok) {
        showAppSnackbar(
          I18n.success.tr,
          task.displayTitle,
          type: AppNotificationType.success,
        );
        await _controller.loadForConfig(scriptName, force: true);
      }
      return;
    }
    if (runNow) {
      await _controller.setTaskNextRunNow(task);
    }
  }

  void _openTaskParams(BuildContext context, WeeklyPlannerTask task) {
    final scriptName = _controller.activeScript.value.trim();
    if (widget.embedded) {
      Navigator.of(context).pop();
    } else {
      Get.back();
    }
    if (!Get.isRegistered<HomeDashboardController>()) {
      return;
    }
    final dashboard = Get.find<HomeDashboardController>();
    if (scriptName.isNotEmpty &&
        dashboard.activeScriptName.value.trim() != scriptName) {
      dashboard.setActiveScript(scriptName);
    }
    dashboard.openTaskParameters(
      task.task,
      source: HomeTaskParameterEntrySource.tasks,
    );
  }
}

/// Fixed-width weekday toggle chip without a checkmark so all 7 days stay on
/// one horizontal row regardless of selection state.
class _WeekdayToggleChip extends StatelessWidget {
  const _WeekdayToggleChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bg = selected ? scheme.primary : scheme.surface;
    final fg = selected ? scheme.onPrimary : scheme.onSurface;
    final borderColor =
        selected ? scheme.primary : scheme.outlineVariant.withValues(alpha: 0.9);
    return Material(
      color: bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: borderColor),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: SizedBox(
          width: 34,
          height: 30,
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: fg,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
