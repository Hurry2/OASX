import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:oasx/modules/home/controllers/dashboard_controller.dart';
import 'package:oasx/modules/home/controllers/statistics_controller.dart';
import 'package:oasx/modules/home/models/config_model.dart';
import 'package:oasx/modules/home/models/home_workbench_layout.dart';
import 'package:oasx/modules/home/widgets/config_state_indicator.dart';
import 'package:oasx/modules/home/widgets/log_center_panel.dart';
import 'package:oasx/modules/home/widgets/statistics_panel.dart';
import 'package:oasx/modules/home/widgets/storage_stats_panel.dart';
import 'package:oasx/modules/home/widgets/task_catalog_panel.dart';
import 'package:oasx/modules/home/widgets/task_status_panel.dart';
import 'package:oasx/modules/home/widgets/workbench_sidebar_panel.dart';
import 'package:oasx/modules/weekly_planner/widgets/weekly_count_strip.dart';
import 'package:oasx/translation/i18n_content.dart';

class ActiveConfigPanel extends StatelessWidget {
  const ActiveConfigPanel({
    super.key,
    required this.controller,
    required this.layoutMode,
    required this.onChangeTab,
    required this.onOpenTask,
    required this.onTogglePower,
    required this.onRenameScript,
    required this.onDeleteScript,
    required this.onSetNextRun,
    required this.onQuickRun,
    required this.onQuickWait,
    required this.onBulkQuickRun,
    required this.onBulkQuickWait,
    this.onExpandRightSidebar,
    this.onBackToScripts,
  });

  final HomeDashboardController controller;
  final HomeWorkbenchLayoutMode layoutMode;
  final Future<void> Function(HomeWorkbenchTab tab) onChangeTab;
  final Future<void> Function(
    String taskName,
    HomeTaskParameterEntrySource source,
  )
  onOpenTask;
  final Future<void> Function(String scriptName, bool enable) onTogglePower;
  final Future<void> Function(String scriptName) onRenameScript;
  final Future<void> Function(String scriptName) onDeleteScript;
  final Future<void> Function(String taskName, String nextRun) onSetNextRun;
  final Future<void> Function(String taskName) onQuickRun;
  final Future<void> Function(String taskName) onQuickWait;
  final Future<void> Function() onBulkQuickRun;
  final Future<void> Function() onBulkQuickWait;
  final VoidCallback? onExpandRightSidebar;
  final VoidCallback? onBackToScripts;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
        child: Obx(() {
          final script = controller.activeScriptModel;
          final currentTab = controller.displayedWorkbenchTabFor(layoutMode);
          final tabs = controller.workbenchTabsFor(layoutMode);
          if (script == null) {
            return Center(child: Text(I18n.homeNoScriptSelected.tr));
          }
          final isRunning = script.state.value == ScriptState.running;
          final bulkMode = controller.bulkQuickScheduleMode.value;
          final hasBulkTasks = controller
              .quickSchedulableTaskNamesFor(script)
              .isNotEmpty;
          final isBulkIdle = bulkMode == HomeBulkQuickScheduleMode.none;
          final isSinglePane = layoutMode == HomeWorkbenchLayoutMode.singlePane;
          final displayedTabs = isSinglePane
              ? const <HomeWorkbenchTab>[
                  HomeWorkbenchTab.status,
                  HomeWorkbenchTab.tasks,
                  HomeWorkbenchTab.logs,
                  HomeWorkbenchTab.storageStats,
                ]
              : tabs;
          final resolvedTab = displayedTabs.contains(currentTab)
              ? currentTab
              : HomeWorkbenchTab.status;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 36,
                child: Row(
                  children: [
                  if (onBackToScripts != null)
                    IconButton(
                      tooltip: I18n.scriptList.tr,
                      onPressed: onBackToScripts,
                      iconSize: isSinglePane ? 20 : 16,
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: BoxConstraints.tightFor(
                        width: isSinglePane ? 34 : 28,
                        height: isSinglePane ? 34 : 28,
                      ),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                  ConfigStateIndicator(
                    state: controller.scriptStateFor(script),
                    size: 14,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      script.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  _BulkQuickScheduleButton(
                    icon: Icons.flash_on_rounded,
                    tooltip: I18n.homeQuickRunAll.tr,
                    loading: bulkMode == HomeBulkQuickScheduleMode.runNow,
                    compact: isSinglePane,
                    onPressed: isBulkIdle && hasBulkTasks
                        ? onBulkQuickRun
                        : null,
                  ),
                  _BulkQuickScheduleButton(
                    icon: Icons.schedule_rounded,
                    tooltip: I18n.homeQuickWaitAll.tr,
                    loading: bulkMode == HomeBulkQuickScheduleMode.waitNow,
                    compact: isSinglePane,
                    onPressed: isBulkIdle && hasBulkTasks
                        ? onBulkQuickWait
                        : null,
                  ),
                  IconButton(
                    tooltip: isRunning ? I18n.stop.tr : I18n.run.tr,
                    onPressed: () => onTogglePower(script.name, !isRunning),
                    iconSize: isSinglePane ? 22 : 24,
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 36,
                      height: 36,
                    ),
                    icon: Icon(
                      Icons.power_settings_new_rounded,
                      color: isRunning
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (isSinglePane)
                    _MobileWorkspaceMoreMenu(
                      onOpenWeeklyPlanner: () =>
                          showWeeklyPlannerDialog(context, script.name),
                      onOpenStats: () => _openStatsDialog(context),
                      onOpenClickStats: () =>
                          _openClickStatsDialog(context, script.name),
                    ),
                  if (onExpandRightSidebar != null) const SizedBox(width: 4),
                  if (onExpandRightSidebar != null)
                    IconButton.filledTonal(
                      key: const ValueKey<String>(
                        'home-workbench-expand-right-sidebar',
                      ),
                      tooltip: I18n.homeRestoreSidebar.tr,
                      onPressed: onExpandRightSidebar,
                      iconSize: 16,
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(
                        width: 28,
                        height: 28,
                      ),
                      icon: const Icon(
                        Icons.keyboard_double_arrow_left_rounded,
                      ),
                    ),
                ],
                ),
              ),
              const SizedBox(height: 8),
              _PillTabSwitch<HomeWorkbenchTab>(
                tabs: displayedTabs,
                currentTab: resolvedTab,
                labelOf: _tabLabel,
                onTap: onChangeTab,
                expanded: isSinglePane,
              ),
              const SizedBox(height: 8),
              Expanded(child: _buildTabContent(script, resolvedTab)),
            ],
          );
        }),
      ),
    );
  }

  Widget _buildTabContent(ScriptModel script, HomeWorkbenchTab currentTab) {
    return switch (currentTab) {
      HomeWorkbenchTab.status => TaskStatusPanel(
        controller: controller,
        scriptModel: script,
        compactActions: layoutMode == HomeWorkbenchLayoutMode.singlePane,
        canQuickScheduleTask: (taskName) =>
            controller.canQuickScheduleTask(script, taskName),
        onSetNextRun: onSetNextRun,
        onQuickRun: onQuickRun,
        onQuickWait: onQuickWait,
        onEditTask: (taskName) =>
            onOpenTask(taskName, HomeTaskParameterEntrySource.overview),
      ),
      HomeWorkbenchTab.tasks => TaskCatalogPanel(
        controller: controller,
        scriptModel: script,
        onOpenTask: (taskName) =>
            onOpenTask(taskName, HomeTaskParameterEntrySource.tasks),
        onQuickRun: onQuickRun,
        onQuickWait: onQuickWait,
      ),
      HomeWorkbenchTab.stats => const ScriptStatisticsPanel(),
      HomeWorkbenchTab.logs => LogCenterPanel(scriptName: script.name),
      HomeWorkbenchTab.storageStats => StorageStatsPanel(
        scriptName: script.name,
      ),
      HomeWorkbenchTab.clickStats => WorkbenchClickStatisticsPanel(
        scriptName: script.name,
      ),
    };
  }

  Future<void> _openStatsDialog(BuildContext context) {
    final statsController = Get.isRegistered<HomeStatisticsController>()
        ? Get.find<HomeStatisticsController>()
        : Get.put<HomeStatisticsController>(HomeStatisticsController());
    statsController.setDialogVisible(true);
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760, maxHeight: 680),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.bar_chart_rounded,
                      size: 18,
                      color: Theme.of(dialogContext).colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      I18n.homeStatsTab.tr,
                      style: Theme.of(dialogContext).textTheme.titleMedium,
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const Divider(height: 12),
                const Expanded(child: ScriptStatisticsPanel()),
              ],
            ),
          ),
        ),
      ),
    ).whenComplete(() => statsController.setDialogVisible(false));
  }

  Future<void> _openClickStatsDialog(BuildContext context, String scriptName) {
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820, maxHeight: 680),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.local_fire_department_rounded,
                      size: 18,
                      color: Colors.deepOrange.shade500,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      I18n.homeClickStatsTab.tr,
                      style: Theme.of(dialogContext).textTheme.titleMedium,
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const Divider(height: 12),
                Expanded(
                  child: WorkbenchClickStatisticsPanel(scriptName: scriptName),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _tabLabel(HomeWorkbenchTab value) {
    return switch (value) {
      HomeWorkbenchTab.status => I18n.overview.tr,
      HomeWorkbenchTab.tasks => I18n.homeTasksTab.tr,
      HomeWorkbenchTab.stats => I18n.homeStatsTab.tr,
      HomeWorkbenchTab.logs => I18n.log.tr,
      HomeWorkbenchTab.storageStats => I18n.storageStatsTab.tr,
      HomeWorkbenchTab.clickStats => I18n.homeClickStatsTab.tr,
    };
  }
}

class _BulkQuickScheduleButton extends StatelessWidget {
  const _BulkQuickScheduleButton({
    required this.icon,
    required this.tooltip,
    required this.loading,
    required this.onPressed,
    this.compact = false,
  });

  final IconData icon;
  final String tooltip;
  final bool loading;
  final VoidCallback? onPressed;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final size = compact ? 34.0 : 40.0;
    return IconButton(
      tooltip: tooltip,
      onPressed: loading ? null : onPressed,
      iconSize: compact ? 20 : 24,
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: BoxConstraints.tightFor(width: size, height: size),
      icon: loading
          ? SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: scheme.primary,
              ),
            )
          : Icon(icon, color: scheme.onSurfaceVariant),
    );
  }
}

/// 胶囊风格 Tab 切换条，与日志/统计面板保持一致。
class _PillTabSwitch<T> extends StatelessWidget {
  const _PillTabSwitch({
    required this.tabs,
    required this.currentTab,
    required this.labelOf,
    required this.onTap,
    this.expanded = false,
  });

  final List<T> tabs;
  final T currentTab;
  final String Function(T) labelOf;
  final void Function(T) onTap;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final items = tabs.map((tab) {
      final isSelected = tab == currentTab;
      final pill = InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: () => onTap(tab),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: isSelected ? scheme.primaryContainer : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            labelOf(tab),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: isSelected
                  ? scheme.onPrimaryContainer
                  : scheme.onSurfaceVariant,
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      );
      return expanded ? Expanded(child: pill) : pill;
    }).toList();

    final bar = Container(
      width: expanded ? double.infinity : null,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: expanded ? MainAxisSize.max : MainAxisSize.min,
        children: items,
      ),
    );
    if (expanded) {
      return bar;
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: bar,
    );
  }
}

class _MobileWorkspaceMoreMenu extends StatelessWidget {
  const _MobileWorkspaceMoreMenu({
    required this.onOpenWeeklyPlanner,
    required this.onOpenStats,
    required this.onOpenClickStats,
  });

  final VoidCallback onOpenWeeklyPlanner;
  final VoidCallback onOpenStats;
  final VoidCallback onOpenClickStats;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: 36,
      child: PopupMenuButton<String>(
        tooltip: '',
        padding: EdgeInsets.zero,
        icon: const Icon(Icons.more_vert_rounded, size: 20),
        onSelected: (value) {
          switch (value) {
            case 'weekly_planner':
              onOpenWeeklyPlanner();
            case 'stats':
              onOpenStats();
            case 'click_stats':
              onOpenClickStats();
          }
        },
        itemBuilder: (context) => [
          const PopupMenuItem(
            value: 'weekly_planner',
            child: Text('周常排期'),
          ),
          PopupMenuItem(
            value: 'stats',
            child: Text(I18n.homeStatsTab.tr),
          ),
          PopupMenuItem(
            value: 'click_stats',
            child: Text(I18n.homeClickStatsTab.tr),
          ),
        ],
      ),
    );
  }
}
