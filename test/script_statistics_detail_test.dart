import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:oasx/modules/home/models/script_statistics_models.dart';
import 'package:oasx/modules/home/widgets/statistics_detail_section.dart';
import 'package:oasx/translation/i18n.dart';

void main() {
  setUp(() {
    Get.testMode = true;
    Get.clearTranslations();
    Get.addTranslations(Messages().keys);
    Get.locale = const Locale('zh', 'CN');
  });

  group('ScriptStatistics models', () {
    test('parses DraftDuel and Chess records, rank_counts, and filters non-tasks',
        () {
      final day = ScriptStatisticsDay.fromSnapshotJson(
        {
          'script_name': '模拟器01大号',
          'total_runtime_seconds': 7200.0,
          'total_task_run_count': 4,
          'total_battle_count': 6,
          'tasks': {
            'DEVICE': {
              'run_count': 2,
              'total_duration_seconds': 20.0,
              'runs': [],
            },
            'DraftDuel': {
              'run_count': 1,
              'total_duration_seconds': 2100.0,
              'battle': {
                'count': 2,
                'avg_duration_seconds': 950.0,
                'win_count': 9,
                'lose_count': 3,
              },
              'runs': [
                {
                  'start_time': '2026-12-29 15:29:06.000',
                  'end_time': '2026-12-29 16:04:06.000',
                  'duration_seconds': 2100.0,
                  'battle': {
                    'count': 2,
                    'avg_duration_seconds': 950.0,
                    'win_count': 9,
                    'lose_count': 3,
                    'records': [
                      {
                        'duration_seconds': 1213.0,
                        'win_count': 6,
                        'lose_count': 1,
                      },
                      {
                        'duration_seconds': 687.0,
                        'win_count': 3,
                        'lose_count': 2,
                      },
                    ],
                  },
                },
              ],
            },
            'Chess': {
              'run_count': 1,
              'total_duration_seconds': 5000.0,
              'battle': {
                'count': 3,
                'avg_duration_seconds': 1600.0,
                'rank_counts': {'3': 1, '1': 1},
              },
              'runs': [
                {
                  'start_time': '2026-12-28 02:00:02.000',
                  'end_time': '2026-12-28 03:23:22.000',
                  'duration_seconds': 5000.0,
                  'battle': {
                    'count': 3,
                    'avg_duration_seconds': 1600.0,
                    'rank_counts': {'3': 1, '1': 1},
                    'records': [
                      {'duration_seconds': 1800.0, 'rank': 3},
                      {'duration_seconds': 1700.0, 'rank': 1},
                      {'duration_seconds': 1300.0},
                    ],
                  },
                },
              ],
            },
          },
        },
        dateKey: '2026-12-29',
      );

      expect(day.taskCount, 2);
      expect(day.filteredTaskRunCount, 2);
      expect(day.filteredBattleCount, 5);

      final draftDuel = day.tasks['DraftDuel']!;
      expect(draftDuel.battleCount, 2);
      expect(draftDuel.battleWinCount, 9);
      expect(draftDuel.battleLoseCount, 3);
      expect(draftDuel.runs.first.battleRecords.length, 2);
      expect(draftDuel.runs.first.battleRecords[0].winCount, 6);
      expect(draftDuel.runs.first.battleRecords[0].loseCount, 1);

      final chess = day.tasks['Chess']!;
      expect(chess.battleRankCounts.keys.toList(), [1, 3]);
      expect(chess.battleRankCounts[1], 1);
      expect(chess.battleRankCounts[3], 1);
      expect(chess.runs.first.battleRecords.length, 3);
      expect(chess.runs.first.battleRecords[2].hasRank, isFalse);
    });
  });

  group('ScriptStatisticsDetailSection widget', () {
    Widget wrap(Widget child) {
      return GetMaterialApp(
        translations: Messages(),
        locale: const Locale('zh', 'CN'),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: child,
          ),
        ),
      );
    }

    testWidgets('renders DraftDuel per-match win/loss chips', (tester) async {
      final task = ScriptTaskStatistics.fromJson({
        'run_count': 1,
        'total_duration_seconds': 2100.0,
        'battle': {
          'count': 2,
          'avg_duration_seconds': 950.0,
          'win_count': 9,
          'lose_count': 3,
        },
        'runs': [
          {
            'start_time': '2026-12-29 15:29:06.000',
            'end_time': '2026-12-29 16:04:06.000',
            'duration_seconds': 2100.0,
            'battle': {
              'count': 2,
              'avg_duration_seconds': 950.0,
              'win_count': 9,
              'lose_count': 3,
              'records': [
                {'duration_seconds': 1213.0, 'win_count': 6, 'lose_count': 1},
                {'duration_seconds': 687.0, 'win_count': 3, 'lose_count': 2},
              ],
            },
          },
        ],
      });

      await tester.pumpWidget(
        wrap(
          ScriptStatisticsDetailSection(
            taskName: 'DraftDuel',
            runs: task.runs,
            taskStatistics: task,
          ),
        ),
      );

      expect(find.textContaining('大场次: 2'), findsOneWidget);
      expect(find.textContaining('胜 9'), findsOneWidget);
      expect(find.textContaining('负 3'), findsOneWidget);
      expect(find.text('6胜1负'), findsOneWidget);
      expect(find.text('3胜2负'), findsOneWidget);
      expect(find.textContaining('null'), findsNothing);
    });

    testWidgets('renders Chess rank distribution and unknown rank fallback',
        (tester) async {
      final task = ScriptTaskStatistics.fromJson({
        'run_count': 1,
        'total_duration_seconds': 5000.0,
        'battle': {
          'count': 3,
          'avg_duration_seconds': 1600.0,
          'rank_counts': {'1': 1, '3': 1},
        },
        'runs': [
          {
            'start_time': '2026-12-28 02:00:02.000',
            'end_time': '2026-12-28 03:23:22.000',
            'duration_seconds': 5000.0,
            'battle': {
              'count': 3,
              'avg_duration_seconds': 1600.0,
              'rank_counts': {'1': 1, '3': 1},
              'records': [
                {'duration_seconds': 1800.0, 'rank': 3},
                {'duration_seconds': 1700.0, 'rank': 1},
                {'duration_seconds': 1300.0},
              ],
            },
          },
        ],
      });

      await tester.pumpWidget(
        wrap(
          ScriptStatisticsDetailSection(
            taskName: 'Chess',
            runs: task.runs,
            taskStatistics: task,
          ),
        ),
      );

      expect(find.text('第1名×1 · 第3名×1'), findsOneWidget);
      expect(find.textContaining('大场次: 3'), findsOneWidget);
      expect(find.text('第3名'), findsOneWidget);
      expect(find.text('第1名'), findsOneWidget);
      expect(find.text('排名未知'), findsOneWidget);
      expect(find.textContaining('null'), findsNothing);
    });
  });
}
