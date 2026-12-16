import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:oasx/utils/platform_utils.dart';

/// Semantic severity for floating app notifications.
enum AppNotificationType { info, success, warning, error }

/// Shows a non-blocking floating notification using the root [Overlay].
///
/// Desktop layouts anchor notifications to the bottom-right corner; mobile
/// layouts anchor them above the bottom navigation bar so neither the top
/// caption bar nor bottom controls are obscured.
void showAppSnackbar(
  String title,
  String message, {
  Duration duration = const Duration(seconds: 4),
  bool isError = false,
  AppNotificationType? type,
}) {
  final resolvedType =
      type ?? (isError ? AppNotificationType.error : AppNotificationType.info);
  _AppToastManager.instance.show(
    title: title,
    message: message,
    duration: duration,
    type: resolvedType,
  );
}

class _AppToastItem {
  _AppToastItem({
    required this.id,
    required this.title,
    required this.message,
    required this.type,
    required this.duration,
  });

  final int id;
  final String title;
  final String message;
  final AppNotificationType type;
  final Duration duration;
  bool isExiting = false;
  Timer? timer;
}

class _AppToastManager extends ChangeNotifier {
  _AppToastManager._();

  static final _AppToastManager instance = _AppToastManager._();
  static const int _maxVisible = 3;

  final List<_AppToastItem> _items = [];
  OverlayEntry? _overlayEntry;
  int _nextId = 0;

  void show({
    required String title,
    required String message,
    required Duration duration,
    required AppNotificationType type,
  }) {
    final normalizedTitle = title.trim();
    final normalizedMessage = message.trim();
    if (normalizedTitle.isEmpty && normalizedMessage.isEmpty) {
      return;
    }

    // Deduplicate identical active notifications by refreshing the timer.
    for (final existing in _items) {
      if (!existing.isExiting &&
          existing.type == type &&
          existing.title == normalizedTitle &&
          existing.message == normalizedMessage) {
        _restartTimer(existing);
        return;
      }
    }

    final overlay = _resolveOverlay();
    if (overlay == null) {
      return;
    }

    final item = _AppToastItem(
      id: ++_nextId,
      title: normalizedTitle,
      message: normalizedMessage,
      type: type,
      duration: duration,
    );
    _items.add(item);

    // Keep the stack compact by dismissing the oldest active item.
    final activeItems = _items.where((e) => !e.isExiting).toList();
    if (activeItems.length > _maxVisible) {
      dismiss(activeItems.first.id);
    }

    _ensureOverlayInserted(overlay);
    _restartTimer(item);
    notifyListeners();
  }

  void pauseTimer(int id) {
    final item = _findById(id);
    item?.timer?.cancel();
    item?.timer = null;
  }

  void resumeTimer(int id) {
    final item = _findById(id);
    if (item == null || item.isExiting) {
      return;
    }
    _restartTimer(item);
  }

  void dismiss(int id) {
    final item = _findById(id);
    if (item == null || item.isExiting) {
      return;
    }
    item.timer?.cancel();
    item.timer = null;
    item.isExiting = true;
    notifyListeners();
  }

  void removeImmediately(int id) {
    final index = _items.indexWhere((e) => e.id == id);
    if (index == -1) {
      return;
    }
    _items[index].timer?.cancel();
    _items.removeAt(index);
    if (_items.isEmpty) {
      _overlayEntry?.remove();
      _overlayEntry = null;
    } else {
      notifyListeners();
    }
  }

  _AppToastItem? _findById(int id) {
    for (final item in _items) {
      if (item.id == id) {
        return item;
      }
    }
    return null;
  }

  void _restartTimer(_AppToastItem item) {
    item.timer?.cancel();
    item.timer = Timer(item.duration, () => dismiss(item.id));
  }

  OverlayState? _resolveOverlay() {
    final context = Get.overlayContext ?? Get.context;
    if (context == null) {
      return null;
    }
    return Overlay.maybeOf(context, rootOverlay: true);
  }

  void _ensureOverlayInserted(OverlayState overlay) {
    if (_overlayEntry != null) {
      return;
    }
    _overlayEntry = OverlayEntry(
      builder: (_) => _AppToastOverlay(manager: this),
    );
    overlay.insert(_overlayEntry!);
  }
}

class _AppToastOverlay extends StatelessWidget {
  const _AppToastOverlay({required this.manager});

  final _AppToastManager manager;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: manager,
      builder: (context, _) {
        if (manager._items.isEmpty) {
          return const SizedBox.shrink();
        }
        final isDesktop = PlatformUtils.usesDesktopLayout;
        final bottomPadding = MediaQuery.viewPaddingOf(context).bottom;
        final bottomMargin = isDesktop ? 16.0 : 92.0 + bottomPadding;

        return Positioned(
          left: isDesktop ? null : 16,
          right: 16,
          bottom: bottomMargin,
          child: SafeArea(
            top: false,
            left: false,
            right: false,
            bottom: false,
            child: Align(
              alignment:
                  isDesktop ? Alignment.bottomRight : Alignment.bottomCenter,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: isDesktop ? 380 : 420),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: isDesktop
                      ? CrossAxisAlignment.end
                      : CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < manager._items.length; i++) ...[
                      if (i > 0) const SizedBox(height: 8),
                      _AppToastCard(
                        key: ValueKey(manager._items[i].id),
                        item: manager._items[i],
                        onDismissed: () =>
                            manager.removeImmediately(manager._items[i].id),
                        onCloseTap: () =>
                            manager.dismiss(manager._items[i].id),
                        onHoverChanged: (hovered) {
                          if (hovered) {
                            manager.pauseTimer(manager._items[i].id);
                          } else {
                            manager.resumeTimer(manager._items[i].id);
                          }
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _AppToastCard extends StatefulWidget {
  const _AppToastCard({
    super.key,
    required this.item,
    required this.onDismissed,
    required this.onCloseTap,
    required this.onHoverChanged,
  });

  final _AppToastItem item;
  final VoidCallback onDismissed;
  final VoidCallback onCloseTap;
  final ValueChanged<bool> onHoverChanged;

  @override
  State<_AppToastCard> createState() => _AppToastCardState();
}

class _AppToastCardState extends State<_AppToastCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
      reverseDuration: const Duration(milliseconds: 170),
    );
    _opacity = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.16),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      ),
    );
    _controller.forward();
  }

  @override
  void didUpdateWidget(covariant _AppToastCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.item.isExiting && !_controller.isDismissed) {
      _controller.reverse().whenComplete(() {
        if (mounted) {
          widget.onDismissed();
        }
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = _ToastPalette.resolve(theme, widget.item.type);
    final hasTitle = widget.item.title.isNotEmpty;
    final hasMessage = widget.item.message.isNotEmpty;
    final primaryText = hasTitle ? widget.item.title : widget.item.message;
    final secondaryText = hasTitle && hasMessage ? widget.item.message : null;

    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(
        position: _slide,
        child: Dismissible(
          key: ValueKey('dismiss_${widget.item.id}'),
          direction: DismissDirection.horizontal,
          onDismissed: (_) => widget.onDismissed(),
          child: MouseRegion(
            onEnter: (_) => widget.onHoverChanged(true),
            onExit: (_) => widget.onHoverChanged(false),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.14),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Material(
                color: palette.background,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: palette.border),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                  child: Row(
                    crossAxisAlignment: secondaryText != null
                        ? CrossAxisAlignment.start
                        : CrossAxisAlignment.center,
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: palette.badgeBackground,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          palette.icon,
                          size: 17,
                          color: palette.accent,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              primaryText,
                              maxLines: secondaryText == null ? 2 : 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: palette.foreground,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (secondaryText != null) ...[
                              const SizedBox(height: 2),
                              Text(
                                secondaryText,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: palette.secondaryForeground,
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        onPressed: widget.onCloseTap,
                        tooltip: '',
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints.tightFor(
                          width: 28,
                          height: 28,
                        ),
                        padding: EdgeInsets.zero,
                        icon: Icon(
                          Icons.close_rounded,
                          size: 16,
                          color: palette.secondaryForeground,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ToastPalette {
  const _ToastPalette({
    required this.background,
    required this.border,
    required this.foreground,
    required this.secondaryForeground,
    required this.accent,
    required this.badgeBackground,
    required this.icon,
  });

  final Color background;
  final Color border;
  final Color foreground;
  final Color secondaryForeground;
  final Color accent;
  final Color badgeBackground;
  final IconData icon;

  static _ToastPalette resolve(ThemeData theme, AppNotificationType type) {
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    switch (type) {
      case AppNotificationType.success:
        final accent =
            isDark ? const Color(0xFF4ADE80) : const Color(0xFF16A34A);
        return _ToastPalette(
          background: scheme.surfaceContainerHigh,
          border: accent.withValues(alpha: 0.35),
          foreground: scheme.onSurface,
          secondaryForeground: scheme.onSurfaceVariant,
          accent: accent,
          badgeBackground: accent.withValues(alpha: 0.14),
          icon: Icons.check_circle_outline_rounded,
        );
      case AppNotificationType.warning:
        final accent =
            isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706);
        return _ToastPalette(
          background: scheme.surfaceContainerHigh,
          border: accent.withValues(alpha: 0.38),
          foreground: scheme.onSurface,
          secondaryForeground: scheme.onSurfaceVariant,
          accent: accent,
          badgeBackground: accent.withValues(alpha: 0.15),
          icon: Icons.warning_amber_rounded,
        );
      case AppNotificationType.error:
        return _ToastPalette(
          background: scheme.errorContainer,
          border: scheme.error.withValues(alpha: 0.35),
          foreground: scheme.onErrorContainer,
          secondaryForeground: scheme.onErrorContainer.withValues(alpha: 0.85),
          accent: scheme.error,
          badgeBackground: scheme.error.withValues(alpha: 0.14),
          icon: Icons.error_outline_rounded,
        );
      case AppNotificationType.info:
        return _ToastPalette(
          background: scheme.surfaceContainerHigh,
          border: scheme.outlineVariant.withValues(alpha: 0.65),
          foreground: scheme.onSurface,
          secondaryForeground: scheme.onSurfaceVariant,
          accent: scheme.primary,
          badgeBackground: scheme.primary.withValues(alpha: 0.12),
          icon: Icons.info_outline_rounded,
        );
    }
  }
}
