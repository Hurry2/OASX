part of args;

/// One selectable option in an ordered comma-separated string argument.
class OrderedSelectOption {
  const OrderedSelectOption({
    required this.value,
    required this.label,
  });

  /// Token serialized into the comma-separated backend value (e.g. `pass`).
  final String value;

  /// Human-readable label shown in the UI (e.g. `门票`).
  final String label;
}

const String _orderedDividerSentinel = '__oasx_ordered_divider__';

const List<OrderedSelectOption> _defaultGeneralClimbOrderOptions = [
  OrderedSelectOption(value: 'pass', label: '门票'),
  OrderedSelectOption(value: 'ap100', label: '100体'),
  OrderedSelectOption(value: 'boss', label: 'boss战'),
  OrderedSelectOption(value: 'ap', label: '体力'),
];

final RegExp _orderedOptionTokenPattern =
    RegExp(r'^([a-zA-Z0-9_-]+)\s*[\(（]([^()（）]+)[\)）]$');

/// Resolves selectable options if [model] represents a comma-separated ordered
/// multi-select string argument; returns `null` for ordinary text fields.
List<OrderedSelectOption>? resolveOrderedMultiSelectOptions({
  required ArgumentModel model,
  required String groupName,
  String? taskName,
}) {
  if (model.type != 'string') {
    return null;
  }

  final rawDescription = model.description ?? '';
  final translatedDescription =
      rawDescription.isEmpty ? '' : rawDescription.tr;
  final parsed = _parseOptionsFromDescription(translatedDescription) ??
      _parseOptionsFromDescription(rawDescription);
  if (parsed != null) {
    return parsed;
  }

  final normalizedGroup = groupName.trim().toLowerCase();
  final normalizedTask = (taskName ?? '').trim().toLowerCase();
  final titleKey = model.title.trim().toLowerCase();
  final translatedTitle = model.title.tr.trim();
  final isClimbContext = normalizedGroup == 'general_climb' ||
      normalizedTask == 'activityshikigami';
  final isOrderTitle = translatedTitle == '运行顺序' ||
      titleKey == '运行顺序' ||
      titleKey == 'run_order' ||
      titleKey == 'climb_order' ||
      titleKey == 'battle_order';
  if (isClimbContext && isOrderTitle) {
    return _defaultGeneralClimbOrderOptions;
  }

  return null;
}

List<OrderedSelectOption>? _parseOptionsFromDescription(String description) {
  final text = description.trim();
  if (text.isEmpty) {
    return null;
  }
  final hasOrderHint = text.contains('逗号') ||
      text.contains('顺序') ||
      text.contains('依次') ||
      text.contains('->') ||
      text.contains('→');
  if (!hasOrderHint) {
    return null;
  }

  for (final rawLine in text.split(RegExp(r'\r?\n'))) {
    final line = rawLine.trim();
    if (line.isEmpty) {
      continue;
    }
    final segments = line
        .split(RegExp(r'[,，]'))
        .map((segment) => segment.trim())
        .where((segment) => segment.isNotEmpty)
        .toList();
    if (segments.length < 2) {
      continue;
    }
    final options = <OrderedSelectOption>[];
    final seen = <String>{};
    var allMatched = true;
    for (final segment in segments) {
      final match = _orderedOptionTokenPattern.firstMatch(segment);
      if (match == null) {
        allMatched = false;
        break;
      }
      final key = match.group(1)!.trim();
      final label = match.group(2)!.trim();
      if (key.isEmpty || label.isEmpty || !seen.add(key)) {
        continue;
      }
      options.add(OrderedSelectOption(value: key, label: label));
    }
    if (allMatched && options.length >= 2) {
      return options;
    }
  }
  return null;
}

/// Parses a comma-separated string into ordered unique tokens.
List<String> parseOrderedSelectValues(String raw) {
  final result = <String>[];
  final seen = <String>{};
  for (final segment in raw.split(RegExp(r'[,，]'))) {
    final token = segment.trim();
    if (token.isEmpty || !seen.add(token)) {
      continue;
    }
    result.add(token);
  }
  return result;
}

/// Serializes ordered tokens back into the comma-separated backend format.
String formatOrderedSelectValues(List<String> values) {
  return values
      .map((item) => item.trim())
      .where((item) => item.isNotEmpty)
      .join(',');
}

/// Toggles [key] in [enabled], appending newly enabled items to the end while
/// preserving the relative order of existing items.
List<String> toggleOrderedSelectValue({
  required List<String> enabled,
  required String key,
}) {
  final next = List<String>.of(enabled);
  if (next.contains(key)) {
    next.remove(key);
  } else {
    next.add(key);
  }
  return next;
}

/// Applies a `ReorderableListView` drag across `[...enabled, divider, ...disabled]`
/// and returns both the resulting [enabled] and [disabled] token lists.
({List<String> enabled, List<String> disabled}) reorderOrderedSelectSections({
  required List<String> enabled,
  required List<String> disabled,
  required int oldIndex,
  required int newIndex,
}) {
  final working = <String>[...enabled, _orderedDividerSentinel, ...disabled];
  if (oldIndex < 0 ||
      oldIndex >= working.length ||
      working[oldIndex] == _orderedDividerSentinel) {
    return (
      enabled: List<String>.of(enabled),
      disabled: List<String>.of(disabled),
    );
  }
  var insertAt = newIndex > oldIndex ? newIndex - 1 : newIndex;
  insertAt = insertAt.clamp(0, working.length - 1);
  final moved = working.removeAt(oldIndex);
  working.insert(insertAt, moved);
  final dividerIndex = working.indexOf(_orderedDividerSentinel);
  if (dividerIndex < 0) {
    return (
      enabled: List<String>.of(enabled),
      disabled: List<String>.of(disabled),
    );
  }
  return (
    enabled: working.sublist(0, dividerIndex),
    disabled: working.sublist(dividerIndex + 1),
  );
}

/// Applies a `ReorderableListView` drag across `[...enabled, divider, ...disabled]`
/// and returns the resulting ordered [enabled] token list.
List<String> reorderOrderedSelectValues({
  required List<String> enabled,
  required List<String> disabled,
  required int oldIndex,
  required int newIndex,
}) {
  return reorderOrderedSelectSections(
    enabled: enabled,
    disabled: disabled,
    oldIndex: oldIndex,
    newIndex: newIndex,
  ).enabled;
}

/// Describes an inline count limit editor embedded at the trailing edge of an
/// [OrderedMultiSelectPicker] option card.
class OrderedCountBinding {
  const OrderedCountBinding({
    required this.value,
    required this.onChanged,
    this.enabled = true,
    this.errorText,
    this.unit = '次',
    this.isInteger = true,
  });

  final String value;
  final ValueChanged<String> onChanged;
  final bool enabled;
  final String? errorText;
  final String unit;
  final bool isInteger;
}

/// Matches integer/number count-limit arguments in the same group to each
/// [OrderedSelectOption] so their inputs can be embedded inside each card.
Map<String, ArgumentModel> resolveOrderedCountBindings({
  required List<ArgumentModel> members,
  required List<OrderedSelectOption> options,
}) {
  final bindings = <String, ArgumentModel>{};
  final usedTitles = <String>{};

  // Match longer option labels first (e.g. `100体` before `体力`) so
  // `100体爬塔次数限制` never gets paired with `ap`.
  final sortedOptions = List<OrderedSelectOption>.of(options)
    ..sort((a, b) => b.label.length.compareTo(a.label.length));

  for (final option in sortedOptions) {
    final aliases = _countLabelAliases(option);
    for (final member in members) {
      if (usedTitles.contains(member.title)) {
        continue;
      }
      if (member.type != 'integer' && member.type != 'number') {
        continue;
      }
      final titleText = member.title.tr.trim().toLowerCase();
      final rawTitle = member.title.trim().toLowerCase();
      final looksLikeCount = titleText.contains('次数') ||
          titleText.contains('limit') ||
          titleText.contains('max') ||
          rawTitle.contains('limit') ||
          rawTitle.contains('max') ||
          rawTitle.contains('count');
      if (!looksLikeCount) {
        continue;
      }
      final matched = aliases.any(
        (alias) => titleText.contains(alias) || rawTitle.contains(alias),
      );
      if (matched) {
        bindings[option.value] = member;
        usedTitles.add(member.title);
        break;
      }
    }
  }
  return bindings;
}

List<String> _countLabelAliases(OrderedSelectOption option) {
  final aliases = <String>{
    option.label.trim().toLowerCase(),
    option.value.trim().toLowerCase(),
  };
  final normalizedLabel = option.label.trim().toLowerCase();
  final normalizedValue = option.value.trim().toLowerCase();
  if (normalizedValue == 'boss' || normalizedLabel.contains('boss')) {
    aliases.add('首领');
    aliases.add('boss');
  }
  if (normalizedValue == 'ap100' || normalizedLabel.contains('100体')) {
    aliases.add('100体');
    aliases.add('ap100');
  }
  if (normalizedValue == 'pass' || normalizedLabel.contains('门票')) {
    aliases.add('门票');
    aliases.add('pass');
  }
  if (normalizedValue == 'ap') {
    aliases.add('体力');
  }
  return aliases.where((item) => item.isNotEmpty).toList();
}

/// Multi-select + drag-to-reorder/enable editor for comma-separated ordered
/// string arguments (such as ActivityShikigami's climb run order).
class OrderedMultiSelectPicker extends StatefulWidget {
  const OrderedMultiSelectPicker({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.enabled = true,
    this.countBindings = const <String, OrderedCountBinding>{},
  });

  final List<OrderedSelectOption> options;
  final String value;
  final ValueChanged<String> onChanged;
  final bool enabled;

  /// Optional per-option count limit editors rendered inside each option card.
  final Map<String, OrderedCountBinding> countBindings;

  @override
  State<OrderedMultiSelectPicker> createState() =>
      _OrderedMultiSelectPickerState();
}

class _OrderedMultiSelectPickerState extends State<OrderedMultiSelectPicker> {
  List<String> _disabledOrder = <String>[];

  List<String> _resolvedDisabledKeys(List<String> enabledKeys) {
    final enabledSet = enabledKeys.toSet();
    final validDisabled = <String>{
      for (final option in widget.options)
        if (!enabledSet.contains(option.value)) option.value,
    };
    final result = <String>[
      for (final key in _disabledOrder)
        if (validDisabled.contains(key)) key,
    ];
    final seen = result.toSet();
    for (final option in widget.options) {
      final key = option.value;
      if (validDisabled.contains(key) && seen.add(key)) {
        result.add(key);
      }
    }
    return result;
  }

  @override
  void initState() {
    super.initState();
    _disabledOrder = _resolvedDisabledKeys(
      parseOrderedSelectValues(widget.value),
    );
  }

  @override
  void didUpdateWidget(covariant OrderedMultiSelectPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value ||
        oldWidget.options != widget.options) {
      _disabledOrder = _resolvedDisabledKeys(
        parseOrderedSelectValues(widget.value),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final optionByKey = <String, OrderedSelectOption>{
      for (final option in widget.options) option.value: option,
    };

    final enabledKeys = parseOrderedSelectValues(widget.value);
    final disabledKeys = _resolvedDisabledKeys(enabledKeys);
    final enabledOptions = <OrderedSelectOption>[
      for (final key in enabledKeys)
        optionByKey[key] ?? OrderedSelectOption(value: key, label: key),
    ];
    final disabledOptions = <OrderedSelectOption>[
      for (final key in disabledKeys)
        optionByKey[key] ?? OrderedSelectOption(value: key, label: key),
    ];
    final totalCount = enabledOptions.length + disabledOptions.length;

    final listChildren = <Widget>[
      for (var i = 0; i < enabledOptions.length; i++)
        _OrderedOptionTile(
          key: ValueKey<String>('ordered-option-${enabledOptions[i].value}'),
          option: enabledOptions[i],
          listIndex: i,
          orderNumber: i + 1,
          selected: true,
          interactive: widget.enabled,
          countBinding: widget.countBindings[enabledOptions[i].value],
          onToggle: () {
            final next = toggleOrderedSelectValue(
              enabled: enabledKeys,
              key: enabledOptions[i].value,
            );
            setState(() {
              _disabledOrder = _resolvedDisabledKeys(next);
            });
            widget.onChanged(formatOrderedSelectValues(next));
          },
        ),
      _OrderedSectionDivider(
        key: const ValueKey<String>('ordered-option-divider'),
        enabledCount: enabledOptions.length,
        disabledCount: disabledOptions.length,
      ),
      for (var i = 0; i < disabledOptions.length; i++)
        _OrderedOptionTile(
          key: ValueKey<String>('ordered-option-${disabledOptions[i].value}'),
          option: disabledOptions[i],
          listIndex: enabledOptions.length + 1 + i,
          orderNumber: null,
          selected: false,
          interactive: widget.enabled,
          countBinding: widget.countBindings[disabledOptions[i].value],
          onToggle: () {
            final next = toggleOrderedSelectValue(
              enabled: enabledKeys,
              key: disabledOptions[i].value,
            );
            setState(() {
              _disabledOrder = _resolvedDisabledKeys(next);
            });
            widget.onChanged(formatOrderedSelectValues(next));
          },
        ),
    ];

    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.75),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildHeader(context, enabledOptions, totalCount),
          const SizedBox(height: 6),
          ReorderableListView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            proxyDecorator: (child, index, animation) {
              return Material(
                color: Colors.transparent,
                elevation: 4,
                borderRadius: BorderRadius.circular(8),
                child: child,
              );
            },
            onReorder: (oldIndex, newIndex) {
              if (!widget.enabled) {
                return;
              }
              final next = reorderOrderedSelectSections(
                enabled: enabledKeys,
                disabled: disabledKeys,
                oldIndex: oldIndex,
                newIndex: newIndex,
              );
              setState(() {
                _disabledOrder = next.disabled;
              });
              final formatted = formatOrderedSelectValues(next.enabled);
              if (formatted != formatOrderedSelectValues(enabledKeys)) {
                widget.onChanged(formatted);
              }
            },
            children: listChildren,
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context,
    List<OrderedSelectOption> enabledOptions,
    int totalCount,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasSelection = enabledOptions.isNotEmpty;
    final summaryText = hasSelection
        ? enabledOptions.map((item) => item.label).join(' → ')
        : '未启用任何模式';

    return Row(
      children: [
        Icon(
          Icons.format_list_numbered_rounded,
          size: 15,
          color: hasSelection ? scheme.primary : scheme.error,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            summaryText,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelMedium?.copyWith(
              color: hasSelection ? scheme.onSurface : scheme.error,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            '${enabledOptions.length}/$totalCount',
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

class _OrderedOptionTile extends StatelessWidget {
  const _OrderedOptionTile({
    super.key,
    required this.option,
    required this.listIndex,
    required this.orderNumber,
    required this.selected,
    required this.interactive,
    required this.onToggle,
    this.countBinding,
  });

  final OrderedSelectOption option;
  final int listIndex;
  final int? orderNumber;
  final bool selected;
  final bool interactive;
  final VoidCallback onToggle;
  final OrderedCountBinding? countBinding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final backgroundColor = selected
        ? scheme.primaryContainer.withValues(alpha: 0.45)
        : scheme.surfaceContainerLow;
    final borderColor = selected
        ? scheme.primary.withValues(alpha: 0.45)
        : scheme.outlineVariant.withValues(alpha: 0.6);

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: backgroundColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: borderColor),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: interactive ? onToggle : null,
          child: SizedBox(
            height: 36,
            child: Padding(
              padding: const EdgeInsets.only(left: 8, right: 4),
              child: Row(
                children: [
                  _CompactCheckMark(selected: selected),
                  const SizedBox(width: 8),
                  if (orderNumber != null) ...[
                    Container(
                      width: 18,
                      height: 18,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: scheme.primary,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        '$orderNumber',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onPrimary,
                          fontWeight: FontWeight.w700,
                          fontSize: 11,
                          height: 1,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              option.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: selected
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                color: selected
                                    ? scheme.onSurface
                                    : scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          if (option.label != option.value) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: selected
                                    ? scheme.surface.withValues(alpha: 0.7)
                                    : scheme.surfaceContainerHighest
                                        .withValues(alpha: 0.7),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                option.value,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontSize: 10.5,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (countBinding != null) ...[
                    const SizedBox(width: 8),
                    _InlineCountField(
                      key: ValueKey<String>(
                        'ordered-count-${option.value}',
                      ),
                      binding: countBinding!,
                      selected: selected,
                    ),
                    const SizedBox(width: 4),
                  ],
                  ReorderableDragStartListener(
                    index: listIndex,
                    enabled: interactive,
                    child: MouseRegion(
                      cursor: interactive
                          ? SystemMouseCursors.grab
                          : SystemMouseCursors.basic,
                      child: Tooltip(
                        message: '拖动排序或跨区启用/停用',
                        child: SizedBox(
                          width: 28,
                          height: 28,
                          child: Icon(
                            Icons.drag_indicator_rounded,
                            size: 17,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CompactCheckMark extends StatelessWidget {
  const _CompactCheckMark({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      width: 18,
      height: 18,
      decoration: BoxDecoration(
        color: selected ? scheme.primary : Colors.transparent,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(
          color: selected ? scheme.primary : scheme.outline,
          width: 1.5,
        ),
      ),
      child: selected
          ? Icon(
              Icons.check_rounded,
              size: 13,
              color: scheme.onPrimary,
            )
          : null,
    );
  }
}

class _InlineCountField extends StatefulWidget {
  const _InlineCountField({
    super.key,
    required this.binding,
    required this.selected,
  });

  final OrderedCountBinding binding;
  final bool selected;

  @override
  State<_InlineCountField> createState() => _InlineCountFieldState();
}

class _InlineCountFieldState extends State<_InlineCountField> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.binding.value);
    _focusNode = FocusNode();
  }

  @override
  void didUpdateWidget(covariant _InlineCountField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focusNode.hasFocus && _controller.text != widget.binding.value) {
      _controller.value = TextEditingValue(
        text: widget.binding.value,
        selection: TextSelection.collapsed(offset: widget.binding.value.length),
      );
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasError =
        widget.binding.errorText != null && widget.binding.errorText!.isNotEmpty;
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 62,
          height: 26,
          child: TextField(
            controller: _controller,
            focusNode: _focusNode,
            enabled: widget.binding.enabled,
            autocorrect: false,
            textAlign: TextAlign.center,
            textInputAction: TextInputAction.done,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.allow(
                RegExp(widget.binding.isInteger ? '[-0-9]' : '[-0-9.]'),
              ),
            ],
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: widget.selected
                  ? scheme.onSurface
                  : scheme.onSurfaceVariant,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
            decoration: InputDecoration(
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 6,
                vertical: 4,
              ),
              filled: true,
              fillColor: widget.selected
                  ? scheme.surface.withValues(alpha: 0.9)
                  : scheme.surface.withValues(alpha: 0.65),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
                borderSide: BorderSide(
                  color: hasError ? scheme.error : scheme.outlineVariant,
                ),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
                borderSide: BorderSide(
                  color: hasError ? scheme.error : scheme.outlineVariant,
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
                borderSide: BorderSide(
                  color: hasError ? scheme.error : scheme.primary,
                  width: 1.2,
                ),
              ),
            ),
            onTapOutside:
                PlatformUtils.isWeb ? null : (_) => _focusNode.unfocus(),
            onChanged: (value) {
              _debounce?.cancel();
              _debounce = Timer(
                const Duration(milliseconds: 150),
                () => widget.binding.onChanged(value),
              );
            },
          ),
        ),
        const SizedBox(width: 4),
        Text(
          widget.binding.unit,
          style: theme.textTheme.labelSmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
    if (!hasError) {
      return content;
    }
    return Tooltip(
      message: widget.binding.errorText!,
      child: content,
    );
  }
}

class _OrderedSectionDivider extends StatelessWidget {
  const _OrderedSectionDivider({
    super.key,
    required this.enabledCount,
    required this.disabledCount,
  });

  final int enabledCount;
  final int disabledCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final caption = enabledCount == 0
        ? '勾选或拖至上方启用'
        : disabledCount == 0
            ? '取消勾选或拖至下方停用'
            : '↑ 已启用（按序执行） · ↓ 未启用';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
      child: Row(
        children: [
          Expanded(
            child: Divider(
              height: 1,
              color: scheme.outlineVariant.withValues(alpha: 0.7),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              caption,
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 10.5,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Divider(
              height: 1,
              color: scheme.outlineVariant.withValues(alpha: 0.7),
            ),
          ),
        ],
      ),
    );
  }
}
