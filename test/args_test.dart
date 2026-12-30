import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oasx/modules/args/index.dart';

void main() {
  test('ArgsController can load model from json string', () {
    const payload =
        '{"scheduler":[{"name":"enable","value":true,"type":"boolean"}]}';
    final controller = ArgsController();
    controller.loadModelfromStr(payload);

    expect(controller.groups.value.length, 1);
    expect(controller.groups.value.first.groupName, 'scheduler');
  });

  group('resolveOrderedMultiSelectOptions', () {
    test('parses climb tower run order options from description', () {
      final model = ArgumentModel.fromJson({
        'name': '运行顺序',
        'value': 'pass',
        'type': 'string',
        'description':
            'pass(门票),ap100(100体),boss(boss战),ap(体力)\n逗号分隔,从前到后依次运行\n例: pass,ap100,boss,ap (门票->100体->boss战->体力)',
      });

      final options = resolveOrderedMultiSelectOptions(
        model: model,
        groupName: 'general_climb',
        taskName: 'ActivityShikigami',
      );

      expect(options, isNotNull);
      expect(
        options!.map((item) => '${item.value}:${item.label}').toList(),
        ['pass:门票', 'ap100:100体', 'boss:boss战', 'ap:体力'],
      );
    });

    test('falls back to default climb options when description is omitted', () {
      final model = ArgumentModel.fromJson({
        'name': '运行顺序',
        'value': 'pass,ap',
        'type': 'string',
        'description': '',
      });

      final options = resolveOrderedMultiSelectOptions(
        model: model,
        groupName: 'general_climb',
        taskName: 'ActivityShikigami',
      );

      expect(options, isNotNull);
      expect(options!.length, 4);
      expect(options.first.value, 'pass');
    });

    test('does not match ordinary comma-separated free-text fields', () {
      final model = ArgumentModel.fromJson({
        'name': 'unwanted_boss_name',
        'value': '酒吞童子,阎魔',
        'type': 'string',
        'description': '英文逗号分隔鬼王名称, 示例: 酒吞童子,阎魔',
      });

      final options = resolveOrderedMultiSelectOptions(
        model: model,
        groupName: 'wanted_quests_config',
        taskName: 'WantedQuests',
      );

      expect(options, isNull);
    });
  });

  group('ordered multi-select state transitions', () {
    test('toggle appends newly enabled items and preserves order on remove', () {
      final added = toggleOrderedSelectValue(
        enabled: const ['pass'],
        key: 'ap100',
      );
      expect(added, ['pass', 'ap100']);

      final addedBoss = toggleOrderedSelectValue(enabled: added, key: 'boss');
      expect(addedBoss, ['pass', 'ap100', 'boss']);

      final removedMiddle =
          toggleOrderedSelectValue(enabled: addedBoss, key: 'ap100');
      expect(removedMiddle, ['pass', 'boss']);
    });

    test('reorder handles reorder, drag-enable, drag-disable, and boundaries',
        () {
      // [pass(0), ap100(1), DIV(2), boss(3), ap(4)]
      // 1. Reorder within enabled: move pass below ap100
      expect(
        reorderOrderedSelectValues(
          enabled: const ['pass', 'ap100'],
          disabled: const ['boss', 'ap'],
          oldIndex: 0,
          newIndex: 2,
        ),
        ['ap100', 'pass'],
      );

      // 2. Drag-enable: drag boss(3) to top(0)
      expect(
        reorderOrderedSelectValues(
          enabled: const ['pass', 'ap100'],
          disabled: const ['boss', 'ap'],
          oldIndex: 3,
          newIndex: 0,
        ),
        ['boss', 'pass', 'ap100'],
      );

      // 3. Drag-enable right above divider(2)
      expect(
        reorderOrderedSelectValues(
          enabled: const ['pass', 'ap100'],
          disabled: const ['boss', 'ap'],
          oldIndex: 3,
          newIndex: 2,
        ),
        ['pass', 'ap100', 'boss'],
      );

      // 4. Drag-disable: drag pass(0) below divider(2) -> newIndex = 3
      expect(
        reorderOrderedSelectValues(
          enabled: const ['pass', 'ap100'],
          disabled: const ['boss', 'ap'],
          oldIndex: 0,
          newIndex: 3,
        ),
        ['ap100'],
      );

      // 5. Drag-enable from empty state: [DIV(0), pass(1), ap100(2)]
      expect(
        reorderOrderedSelectValues(
          enabled: const [],
          disabled: const ['pass', 'ap100'],
          oldIndex: 2,
          newIndex: 0,
        ),
        ['ap100'],
      );

      // 6. Drag-disable from all-enabled state: [pass(0), ap100(1), DIV(2)]
      expect(
        reorderOrderedSelectValues(
          enabled: const ['pass', 'ap100'],
          disabled: const [],
          oldIndex: 1,
          newIndex: 3,
        ),
        ['pass'],
      );

      // 7. Reordering inside disabled section does not mutate enabled,
      // and returns the updated disabled order.
      final disabledReorder = reorderOrderedSelectSections(
        enabled: const ['pass'],
        disabled: const ['ap100', 'boss', 'ap'],
        oldIndex: 4,
        newIndex: 2,
      );
      expect(disabledReorder.enabled, ['pass']);
      expect(disabledReorder.disabled, ['ap', 'ap100', 'boss']);
    });
  });

  testWidgets('OrderedMultiSelectPicker toggles items and updates summary',
      (tester) async {
    var currentValue = 'pass';
    const options = [
      OrderedSelectOption(value: 'pass', label: '门票'),
      OrderedSelectOption(value: 'ap100', label: '100体'),
      OrderedSelectOption(value: 'boss', label: 'boss战'),
      OrderedSelectOption(value: 'ap', label: '体力'),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return OrderedMultiSelectPicker(
                options: options,
                value: currentValue,
                onChanged: (next) => setState(() => currentValue = next),
              );
            },
          ),
        ),
      ),
    );

    expect(find.text('1/4'), findsOneWidget);
    expect(find.text('门票'), findsWidgets);

    await tester.tap(find.text('100体'));
    await tester.pumpAndSettle();
    expect(currentValue, 'pass,ap100');
    expect(find.text('2/4'), findsOneWidget);
    expect(find.text('门票 → 100体'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('ordered-option-pass')));
    await tester.pumpAndSettle();
    expect(currentValue, 'ap100');
    expect(find.text('1/4'), findsOneWidget);

    await tester
        .tap(find.byKey(const ValueKey<String>('ordered-option-ap100')));
    await tester.pumpAndSettle();
    expect(currentValue, '');
    expect(find.text('未启用任何模式'), findsOneWidget);
    expect(find.text('0/4'), findsOneWidget);
  });

  test('resolveOrderedCountBindings pairs climb count limits without colliding ap100/ap', () {
    final members = <ArgumentModel>[
      ArgumentModel.fromJson({
        'name': '门票爬塔次数限制',
        'value': 50,
        'type': 'integer',
      }),
      ArgumentModel.fromJson({
        'name': '体力爬塔次数限制',
        'value': 300,
        'type': 'integer',
      }),
      ArgumentModel.fromJson({
        'name': '首领爬塔次数限制',
        'value': 20,
        'type': 'integer',
      }),
      ArgumentModel.fromJson({
        'name': '100体爬塔次数限制',
        'value': 20,
        'type': 'integer',
      }),
    ];
    const options = [
      OrderedSelectOption(value: 'pass', label: '门票'),
      OrderedSelectOption(value: 'ap100', label: '100体'),
      OrderedSelectOption(value: 'boss', label: 'boss战'),
      OrderedSelectOption(value: 'ap', label: '体力'),
    ];

    final bindings = resolveOrderedCountBindings(
      members: members,
      options: options,
    );

    expect(bindings['pass']?.title, '门票爬塔次数限制');
    expect(bindings['ap100']?.title, '100体爬塔次数限制');
    expect(bindings['boss']?.title, '首领爬塔次数限制');
    expect(bindings['ap']?.title, '体力爬塔次数限制');
  });

  testWidgets('OrderedMultiSelectPicker renders inline count inputs and updates them',
      (tester) async {
    String? updatedPassCount;
    const options = [
      OrderedSelectOption(value: 'pass', label: '门票'),
      OrderedSelectOption(value: 'ap100', label: '100体'),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OrderedMultiSelectPicker(
            options: options,
            value: 'pass',
            onChanged: (_) {},
            countBindings: {
              'pass': OrderedCountBinding(
                value: '50',
                onChanged: (v) => updatedPassCount = v,
              ),
              'ap100': OrderedCountBinding(
                value: '20',
                onChanged: (_) {},
              ),
            },
          ),
        ),
      ),
    );

    expect(find.byKey(const ValueKey<String>('ordered-count-pass')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('ordered-count-ap100')), findsOneWidget);
    expect(find.text('次'), findsNWidgets(2));

    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey<String>('ordered-count-pass')),
        matching: find.byType(TextField),
      ),
      '88',
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(updatedPassCount, '88');
  });
}
