import 'package:flutter_test/flutter_test.dart';
import 'package:oasx/modules/weekly_planner/models/weekly_planner_models.dart';
import 'package:oasx/modules/weekly_planner/weekly_planner_controller.dart';

void main() {
  group('filterCurrentWeekDateKeys', () {
    test('keeps only Monday-Sunday of the reference week', () {
      // 2026-12-02 is Wednesday; week is 2026-11-30 (Mon) .. 2026-12-06 (Sun).
      final reference = DateTime(2026, 12, 2, 15, 30);
      final filtered = filterCurrentWeekDateKeys(
        const [
          '2026-11-29', // Previous Sunday (cross-week, must exclude)
          '2026-11-30', // Current Monday (cross-month, must include)
          '2026-12-02', // Current Wednesday
          '2026-12-06', // Current Sunday
          '2026-12-07', // Next Monday (must exclude)
          'invalid-date',
        ],
        referenceDate: reference,
      );

      expect(
        filtered,
        equals(const ['2026-11-30', '2026-12-02', '2026-12-06']),
      );
    });
  });

  group('WeeklyPlannerController.isTaskCompletedOnWeekday', () {
    test('scopes completion status to the requested weekday', () {
      final controller = WeeklyPlannerController();
      controller.completedTasksByWeekday[1] = {'hyakkiyakou'};

      final task = WeeklyPlannerTask(
        task: 'Hyakkiyakou',
        title: '百鬼棋局',
        group: '每周任务',
        enable: true,
        nextRun: '2026-12-01 02:00:00',
        priority: 1,
        weeklyDays: '1,2',
        assignedDays: const [1, 2],
        isWeeklyMenu: true,
        extraLabel: '',
      );

      expect(controller.isTaskCompletedOnWeekday(task, 1), isTrue);
      expect(controller.isTaskCompletedOnWeekday(task, 2), isFalse);
      expect(controller.isTaskCompletedThisWeek(task), isTrue);
    });

    test('matches task names case-insensitively', () {
      final controller = WeeklyPlannerController();
      controller.completedTasksByWeekday[1] = {'orochi', 'trueorochi'};

      final matched = WeeklyPlannerTask(
        task: 'Orochi',
        title: '御魂',
        group: '魂土',
        enable: true,
        nextRun: '2026-12-02 10:00:00',
        priority: 1,
        weeklyDays: '1,3,5',
        assignedDays: const [1, 3, 5],
        isWeeklyMenu: true,
        extraLabel: '',
      );
      final unmatched = WeeklyPlannerTask(
        task: 'KekkaiUtilize',
        title: '结界寄养',
        group: '结界',
        enable: true,
        nextRun: '2026-12-02 10:00:00',
        priority: 2,
        weeklyDays: '1,3,5',
        assignedDays: const [1, 3, 5],
        isWeeklyMenu: true,
        extraLabel: '',
      );

      expect(controller.isTaskCompletedOnWeekday(matched, 1), isTrue);
      expect(controller.isTaskCompletedOnWeekday(matched, 2), isFalse);
      expect(controller.isTaskCompletedThisWeek(matched), isTrue);
      expect(controller.isTaskCompletedThisWeek(unmatched), isFalse);
    });

    test('matches SixRealms via sub-category statistics keys', () {
      final sixRealmsTask = WeeklyPlannerTask(
        task: 'SixRealms',
        title: '六道之门',
        group: '六道之门',
        enable: true,
        nextRun: '2026-12-02 10:00:00',
        priority: 3,
        weeklyDays: '1',
        assignedDays: const [1],
        isWeeklyMenu: true,
        extraLabel: '',
      );

      final moonController = WeeklyPlannerController();
      moonController.completedTasksByWeekday[1] = {'月之海椒图'};
      expect(moonController.isTaskCompletedOnWeekday(sixRealmsTask, 1), isTrue);
      expect(moonController.isTaskCompletedOnWeekday(sixRealmsTask, 2), isFalse);

      final peacockController = WeeklyPlannerController();
      peacockController.completedTasksByWeekday[1] = {'孔雀国觉'};
      expect(peacockController.isTaskCompletedOnWeekday(sixRealmsTask, 1), isTrue);

      final emptyController = WeeklyPlannerController();
      expect(emptyController.isTaskCompletedThisWeek(sixRealmsTask), isFalse);

      final gateTask = WeeklyPlannerTask(
        task: 'SixRealmsGate',
        title: '六道之门',
        group: '六道之门',
        enable: true,
        nextRun: '2026-12-02 10:00:00',
        priority: 3,
        weeklyDays: '1',
        assignedDays: const [1],
        isWeeklyMenu: true,
        extraLabel: '',
      );
      expect(moonController.isTaskCompletedOnWeekday(gateTask, 1), isTrue);
      expect(peacockController.isTaskCompletedOnWeekday(gateTask, 1), isTrue);

      final englishMoonController = WeeklyPlannerController();
      englishMoonController.completedTasksByWeekday[1] = {'moonsea'};
      expect(
        englishMoonController.isTaskCompletedOnWeekday(sixRealmsTask, 1),
        isTrue,
      );
      expect(
        englishMoonController.isTaskCompletedOnWeekday(gateTask, 1),
        isTrue,
      );

      final englishPeacockController = WeeklyPlannerController();
      englishPeacockController.completedTasksByWeekday[1] = {'peacockkingdom'};
      expect(
        englishPeacockController.isTaskCompletedOnWeekday(sixRealmsTask, 1),
        isTrue,
      );
      expect(
        englishPeacockController.isTaskCompletedOnWeekday(gateTask, 1),
        isTrue,
      );
    });
  });

  group('WeeklyPlannerController.previewTasksForDay', () {
    test('sorts enabled tasks for the day by hour and minute', () {
      final controller = WeeklyPlannerController();
      controller.summary.value = WeeklyPlannerSummary(
        scriptName: 'test',
        todayWeekday: 1,
        tasks: [
          WeeklyPlannerTask(
            task: 'SixRealms',
            title: '六道之门',
            group: '每周任务',
            isWeeklyMenu: true,
            enable: true,
            weeklyDays: '1',
            assignedDays: const [1],
            nextRun: '2026-11-30 12:00:00',
            priority: 1,
          ),
          WeeklyPlannerTask(
            task: 'Trifles',
            title: '每周琐事',
            group: '每周任务',
            isWeeklyMenu: true,
            enable: true,
            weeklyDays: '1',
            assignedDays: const [1],
            nextRun: '2026-11-30 20:00:00',
            priority: 2,
          ),
          WeeklyPlannerTask(
            task: 'Hyakkiyakou',
            title: '百鬼棋局',
            group: '每周任务',
            isWeeklyMenu: true,
            enable: true,
            weeklyDays: '1',
            assignedDays: const [1],
            nextRun: '2026-12-01 02:00:00',
            priority: 9,
          ),
        ],
        counts: const {1: 3},
        allCounts: const {1: 3},
      );

      final ordered = controller.previewTasksForDay(1);
      expect(
        ordered.map((t) => t.title).toList(),
        equals(const ['百鬼棋局', '六道之门', '每周琐事']),
      );
    });
  });
}
