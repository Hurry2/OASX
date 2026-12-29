import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:oasx/modules/home/models/script_statistics_models.dart';
import 'package:oasx/modules/home/widgets/statistics_formatters.dart';
import 'package:oasx/translation/i18n_content.dart';

/// Task execution detail list rendered below the chart.
class ScriptStatisticsDetailSection extends StatelessWidget {
  /// Creates a task execution detail section.
  const ScriptStatisticsDetailSection({
    super.key,
    required this.taskName,
    required this.runs,
    this.taskStatistics,
  });

  /// Task name currently focused by the chart.
  final String taskName;

  /// Visible run records for the focused task.
  final List<ScriptTaskRunRecord> runs;

  /// Optional task-level aggregate statistics for the focused task.
  final ScriptTaskStatistics? taskStatistics;

  @override
  Widget build(BuildContext context) {
    if (taskName.trim().isEmpty) {
      return _DetailPlaceholder(
        label: I18n.homeStatsNoTaskSelected.tr,
      );
    }
    final winLossRuns = runs.where((run) => run.hasBattleWinLoss).toList();
    final totalWins =
        winLossRuns.fold<int>(0, (sum, run) => sum + (run.battleWinCount ?? 0));
    final totalLosses = winLossRuns.fold<int>(
      0,
      (sum, run) => sum + (run.battleLoseCount ?? 0),
    );
    final aggregatedRankCounts = _resolveRankCounts();
    final totalBattles = runs.fold<int>(0, (sum, run) => sum + run.battleCount);
    final showRankHeaderSummary =
        aggregatedRankCounts.isNotEmpty && (runs.length > 1 || totalBattles > 1);
    final showWinLossHeaderSummary =
        !showRankHeaderSummary && runs.length > 1 && winLossRuns.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            Text(
              '${I18n.homeStatsRunDetails.tr}: ${localizeStatisticsTaskName(taskName)}',
              style: Theme.of(context).textTheme.titleMedium,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            if (showRankHeaderSummary)
              _RankSummaryBadge(rankCounts: aggregatedRankCounts)
            else if (showWinLossHeaderSummary)
              _WinLossText(
                wins: totalWins,
                losses: totalLosses,
                style: Theme.of(context).textTheme.labelLarge,
              ),
          ],
        ),
        const SizedBox(height: 10),
        if (runs.isEmpty)
          _DetailPlaceholder(label: I18n.homeStatsTaskDetailEmpty.tr)
        else
          ...List.generate(runs.length, (index) {
            final displayIndex = runs.length - index;
            return Padding(
              padding:
                  EdgeInsets.only(bottom: index == runs.length - 1 ? 0 : 8),
              child: _RunCard(
                taskName: taskName,
                run: runs[index],
                serialNumber: displayIndex,
              ),
            );
          }),
      ],
    );
  }

  Map<int, int> _resolveRankCounts() {
    final taskRanks = taskStatistics?.battleRankCounts;
    if (taskRanks != null && taskRanks.isNotEmpty) {
      return taskRanks;
    }
    final merged = <int, int>{};
    for (final run in runs) {
      for (final entry in run.battleRankCounts.entries) {
        merged[entry.key] = (merged[entry.key] ?? 0) + entry.value;
      }
    }
    return merged;
  }
}

class _DetailPlaceholder extends StatelessWidget {
  const _DetailPlaceholder({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: Theme.of(context).colorScheme.outlineVariant,
        ),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.bodyMedium,
        textAlign: TextAlign.center,
      ),
    );
  }
}

class _RunCard extends StatelessWidget {
  const _RunCard({
    required this.taskName,
    required this.run,
    required this.serialNumber,
  });

  final String taskName;
  final ScriptTaskRunRecord run;
  final int serialNumber;

  @override
  Widget build(BuildContext context) {
    final color = statisticsTaskColor(taskName);
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                '$serialNumber',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: color,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Expanded(
                        child: Text(
                          formatStatisticsClockTimeRange(
                            run.startTime,
                            run.endTime,
                          ),
                          style:
                              Theme.of(context).textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        formatStatisticsDuration(run.durationSeconds),
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  _RunBattleSummary(run: run),
                  if (run.hasBattleRecords) ...[
                    const SizedBox(height: 8),
                    _RunBattleRecordsWrap(
                      taskName: taskName,
                      records: run.battleRecords,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RunBattleSummary extends StatelessWidget {
  const _RunBattleSummary({required this.run});

  final ScriptTaskRunRecord run;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final baseStyle = Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: scheme.onSurfaceVariant,
          fontFeatures: const [FontFeature.tabularFigures()],
        );
    if (run.battleCount <= 0) {
      return Text(I18n.homeStatsNoBattle.tr, style: baseStyle);
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final winColor = isDark ? const Color(0xFF4ADE80) : const Color(0xFF16A34A);
    final loseColor =
        isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626);
    final avgText = formatStatisticsDuration(run.battleAvgDurationSeconds);
    final countLabel = run.hasBattleRecords
        ? I18n.homeStatsMatchCount.tr
        : I18n.homeStatsBattleCount.tr;

    if (!run.hasBattleWinLoss) {
      return Text(
        '$countLabel: ${run.battleCount}  ·  '
        '${I18n.homeStatsBattleAvgDuration.tr}: $avgText',
        style: baseStyle,
      );
    }

    return Text.rich(
      TextSpan(
        style: baseStyle,
        children: [
          TextSpan(text: '$countLabel: ${run.battleCount}'),
          const TextSpan(text: '  ·  '),
          TextSpan(
            text: I18n.homeStatsWinCount.trParams({
              'n': '${run.battleWinCount ?? 0}',
            }),
            style: TextStyle(color: winColor, fontWeight: FontWeight.w600),
          ),
          const TextSpan(text: ' / '),
          TextSpan(
            text: I18n.homeStatsLoseCount.trParams({
              'n': '${run.battleLoseCount ?? 0}',
            }),
            style: TextStyle(color: loseColor, fontWeight: FontWeight.w600),
          ),
          const TextSpan(text: '  ·  '),
          TextSpan(text: '${I18n.homeStatsBattleAvgDuration.tr}: $avgText'),
        ],
      ),
    );
  }
}

class _RunBattleRecordsWrap extends StatelessWidget {
  const _RunBattleRecordsWrap({
    required this.taskName,
    required this.records,
  });

  final String taskName;
  final List<ScriptStatisticsBattleRecord> records;

  bool get _isChessTask => taskName.trim().toLowerCase() == 'chess';

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: List<Widget>.generate(records.length, (index) {
        return _BattleRecordChip(
          index: index + 1,
          record: records[index],
          isChessTask: _isChessTask,
        );
      }),
    );
  }
}

class _BattleRecordChip extends StatelessWidget {
  const _BattleRecordChip({
    required this.index,
    required this.record,
    required this.isChessTask,
  });

  final int index;
  final ScriptStatisticsBattleRecord record;
  final bool isChessTask;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final label = _resolveValueLabel();
    final tone = _resolveTone(scheme, isDark);

    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: tone.background,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: tone.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '#$index',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: tone.foreground,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
          ),
        ],
      ),
    );

    final durationSeconds = record.durationSeconds;
    if (durationSeconds == null || durationSeconds <= 0) {
      return chip;
    }
    return Tooltip(
      message: I18n.homeStatsMatchIndexDuration.trParams({
        'index': '$index',
        'duration': formatStatisticsDuration(durationSeconds),
      }),
      child: chip,
    );
  }

  String _resolveValueLabel() {
    if (record.hasWinLoss) {
      return I18n.homeStatsMatchWinLoss.trParams({
        'win': '${record.winCount}',
        'lose': '${record.loseCount}',
      });
    }
    if (record.hasRank) {
      return formatStatisticsRank(record.rank!);
    }
    return isChessTask
        ? I18n.homeStatsRankUnknown.tr
        : I18n.homeStatsRecordUnrecorded.tr;
  }

  _ChipTone _resolveTone(ColorScheme scheme, bool isDark) {
    if (record.hasWinLoss) {
      final wins = record.winCount ?? 0;
      if (wins >= 6) {
        final accent =
            isDark ? const Color(0xFF4ADE80) : const Color(0xFF15803D);
        return _ChipTone(
          foreground: accent,
          background: accent.withValues(alpha: isDark ? 0.16 : 0.11),
          border: accent.withValues(alpha: 0.35),
        );
      }
      if (wins >= 4) {
        final accent = scheme.primary;
        return _ChipTone(
          foreground: accent,
          background: accent.withValues(alpha: isDark ? 0.18 : 0.10),
          border: accent.withValues(alpha: 0.32),
        );
      }
      if (wins <= 1) {
        final accent =
            isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626);
        return _ChipTone(
          foreground: accent,
          background: accent.withValues(alpha: isDark ? 0.14 : 0.08),
          border: accent.withValues(alpha: 0.30),
        );
      }
      return _ChipTone(
        foreground: scheme.onSurface,
        background: scheme.surfaceContainerHigh,
        border: scheme.outlineVariant,
      );
    }

    if (record.hasRank) {
      final rank = record.rank!;
      if (rank == 1) {
        final accent =
            isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
        return _ChipTone(
          foreground: accent,
          background: accent.withValues(alpha: isDark ? 0.18 : 0.12),
          border: accent.withValues(alpha: 0.38),
        );
      }
      if (rank <= 4) {
        final accent =
            isDark ? const Color(0xFF4ADE80) : const Color(0xFF15803D);
        return _ChipTone(
          foreground: accent,
          background: accent.withValues(alpha: isDark ? 0.14 : 0.09),
          border: accent.withValues(alpha: 0.32),
        );
      }
      final accent = isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626);
      return _ChipTone(
        foreground: accent,
        background: accent.withValues(alpha: isDark ? 0.14 : 0.08),
        border: accent.withValues(alpha: 0.30),
      );
    }

    return _ChipTone(
      foreground: scheme.onSurfaceVariant,
      background: scheme.surfaceContainerHigh,
      border: scheme.outlineVariant,
    );
  }
}

class _ChipTone {
  const _ChipTone({
    required this.foreground,
    required this.background,
    required this.border,
  });

  final Color foreground;
  final Color background;
  final Color border;
}

class _RankSummaryBadge extends StatelessWidget {
  const _RankSummaryBadge({required this.rankCounts});

  final Map<int, int> rankCounts;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Text(
        formatStatisticsRankCounts(rankCounts),
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
      ),
    );
  }
}

class _WinLossText extends StatelessWidget {
  const _WinLossText({
    required this.wins,
    required this.losses,
    required this.style,
  });

  final int wins;
  final int losses;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final winColor = isDark ? const Color(0xFF4ADE80) : const Color(0xFF16A34A);
    final loseColor =
        isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626);
    return Text.rich(
      TextSpan(
        style: style?.copyWith(
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
        children: [
          TextSpan(
            text: I18n.homeStatsWinCount.trParams({'n': '$wins'}),
            style: TextStyle(color: winColor, fontWeight: FontWeight.w600),
          ),
          const TextSpan(text: ' / '),
          TextSpan(
            text: I18n.homeStatsLoseCount.trParams({'n': '$losses'}),
            style: TextStyle(color: loseColor, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
