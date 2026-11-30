import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:oasx/utils/platform_utils.dart';

/// Shows a bottom-aligned floating notification that avoids obscuring the top
/// caption bar on desktop and the bottom navigation bar on mobile.
SnackbarController showAppSnackbar(
  String title,
  String message, {
  Duration duration = const Duration(seconds: 4),
  bool isError = false,
}) {
  final context = Get.context;
  final scheme = context != null ? Theme.of(context).colorScheme : null;
  final bottomPadding = context != null
      ? MediaQuery.viewPaddingOf(context).bottom
      : 0.0;
  final bottomMargin = PlatformUtils.usesDesktopLayout
      ? 16.0
      : 92.0 + bottomPadding;
  return Get.snackbar(
    title,
    message,
    snackPosition: SnackPosition.BOTTOM,
    isDismissible: true,
    dismissDirection: DismissDirection.horizontal,
    maxWidth: 420,
    margin: EdgeInsets.only(bottom: bottomMargin, left: 16, right: 16),
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    borderRadius: 12,
    backgroundColor: isError
        ? scheme?.errorContainer.withValues(alpha: 0.96)
        : scheme?.inverseSurface.withValues(alpha: 0.92),
    colorText: isError
        ? scheme?.onErrorContainer
        : scheme?.onInverseSurface,
    icon: Icon(
      isError ? Icons.error_outline_rounded : Icons.info_outline_rounded,
      size: 20,
      color: isError ? scheme?.error : scheme?.inversePrimary,
    ),
    boxShadows: [
      BoxShadow(
        color: Colors.black.withValues(alpha: 0.14),
        blurRadius: 12,
        offset: const Offset(0, 4),
      ),
    ],
    duration: duration,
  );
}
