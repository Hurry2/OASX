import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:oasx/modules/home/controllers/dashboard_controller.dart';
import 'package:oasx/modules/settings/controllers/settings_controller.dart';
import 'package:oasx/translation/i18n_content.dart';

/// Top-bar icon button for switching between saved backend device addresses.
///
/// Placed next to the Settings button so users can still switch devices even
/// when the initial connection/login fails.
class AddressSwitcherButton extends StatelessWidget {
  const AddressSwitcherButton({super.key});

  @override
  Widget build(BuildContext context) {
    if (!Get.isRegistered<SettingsController>()) {
      return const SizedBox.shrink();
    }
    final settings = Get.find<SettingsController>();
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Obx(() {
      final current = settings.address.value.trim();
      final history = settings.addressHistory.toList(growable: false);
      final items = <String>[
        if (current.isNotEmpty) current,
        for (final item in history)
          if (item != current) item,
      ];
      return PopupMenuButton<String>(
        tooltip: I18n.loginAddress.tr,
        position: PopupMenuPosition.under,
        offset: const Offset(0, 6),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        icon: const Icon(Icons.swap_horiz_rounded),
        onSelected: (selected) {
          if (!settings.switchAddressAndRemember(selected)) {
            return;
          }
          if (Get.isRegistered<HomeDashboardController>()) {
            unawaited(
              Get.find<HomeDashboardController>().refreshAfterSettingsChanged(),
            );
          }
        },
        itemBuilder: (context) {
          if (items.isEmpty) {
            return [
              PopupMenuItem<String>(
                enabled: false,
                height: 34,
                child: Text(
                  I18n.addressHistoryEmpty.tr,
                  style: textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ];
          }
          return [
            for (final item in items)
              PopupMenuItem<String>(
                value: item,
                height: 36,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      item == current
                          ? Icons.check_rounded
                          : Icons.dns_outlined,
                      size: 16,
                      color: item == current
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 220),
                      child: Text(
                        item,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall?.copyWith(
                          fontWeight: item == current
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: item == current ? scheme.primary : null,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ];
        },
      );
    });
  }
}
