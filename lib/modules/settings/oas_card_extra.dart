import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:styled_widget/styled_widget.dart';

import 'package:oasx/modules/home/updater_view.dart';
import 'package:oasx/modules/settings/controllers/settings_controller.dart';
import 'package:oasx/service/script_service.dart';
import 'package:oasx/translation/i18n_content.dart';

class AutoScriptButton extends StatelessWidget {
  const AutoScriptButton({super.key});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: () {
        Get.defaultDialog(
          title: I18n.autoRunScriptList.tr,
          content: const SingleChildScrollView(
            child: AutoScriptDialogContent(),
          ).constrained(maxHeight: 250).card(),
        );
      },
      icon: const Icon(Icons.settings_rounded),
    );
  }
}

void updater() {
  final screenWidth = Get.width;
  final screenHeight = Get.height;
  final proportionalWidth = screenWidth * 0.8;
  final proportionalHeight = screenHeight * 0.7;
  const contentIdealMaxWidth = 700.0;
  final finalMaxWidth = min(contentIdealMaxWidth, proportionalWidth);
  final finalMaxHeight = proportionalHeight;

  Get.defaultDialog(
    title: I18n.updater.tr,
    content: const UpdaterView()
        .constrained(maxWidth: finalMaxWidth, maxHeight: finalMaxHeight),
  );
}

void updateAndRestartServer() {
  final settingsController = Get.find<SettingsController>();
  final isRestarting = false.obs;
  final hasFinishedWithError = false.obs;
  final logs = <String>[].obs;
  final scrollController = ScrollController();
  BuildContext? dialogContext;
  var isDialogClosed = false;

  void closeDialog() {
    if (isDialogClosed) return;
    final ctx = dialogContext;
    if (ctx != null && ctx.mounted) {
      final route = ModalRoute.of(ctx);
      if (route != null && route.isCurrent) {
        Navigator.of(ctx).pop();
      } else if (route != null) {
        route.navigator?.removeRoute(route);
      }
    }
  }

  void appendLog(String line) {
    if (isDialogClosed) return;
    logs.add(line);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!isDialogClosed && scrollController.hasClients) {
        scrollController.jumpTo(scrollController.position.maxScrollExtent);
      }
    });
  }

  Get.dialog(
    Builder(builder: (ctx) {
      dialogContext = ctx;
      return Obx(() {
        final restarting = isRestarting.value;
        final showLogs = logs.isNotEmpty;
        return AlertDialog(
          title: const Text('更新并重启 OAS'),
          content: SizedBox(
            width: min(520.0, Get.width * 0.84),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  restarting
                      ? '正在让远程 OAS 拉取最新代码并重新部署，可随时切到后台等待...'
                      : (hasFinishedWithError.value
                          ? '更新过程中出现异常，请查看下方日志：'
                          : '将通知当前连接的 OAS 拉取最新代码、更新依赖并重启服务，确认继续？'),
                ),
                if (showLogs) ...[
                  const SizedBox(height: 10),
                  Container(
                    height: 200,
                    width: double.infinity,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Theme.of(Get.context!).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: ListView.builder(
                      controller: scrollController,
                      itemCount: logs.length,
                      itemBuilder: (_, index) => Text(
                        logs[index],
                        style: const TextStyle(
                          fontSize: 12,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: closeDialog,
              child: Text(restarting ? '后台等待' : I18n.cancel.tr),
            ),
            FilledButton(
              onPressed: restarting
                  ? null
                  : () async {
                      isRestarting.value = true;
                      hasFinishedWithError.value = false;
                      logs.clear();
                      final success = await settingsController.updateAndRestartServer(
                        onLog: appendLog,
                      );
                      if (success) {
                        closeDialog();
                        return;
                      }
                      if (!isDialogClosed) {
                        isRestarting.value = false;
                        hasFinishedWithError.value = true;
                      }
                    },
              child: restarting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(hasFinishedWithError.value ? '重试' : I18n.confirm.tr),
            ),
          ],
        );
      });
    }),
    barrierDismissible: true,
  ).whenComplete(() {
    isDialogClosed = true;
    scrollController.dispose();
  });
}

void killServer() {
  final settingsController = Get.find<SettingsController>();
  final isKilling = false.obs;

  Get.dialog(
    Obx(() {
      final killing = isKilling.value;
      return AlertDialog(
        title: Text(I18n.areYouSureKill.tr),
        actions: [
          TextButton(
            onPressed: killing
                ? null
                : () {
                    if (Get.isDialogOpen ?? false) {
                      Get.back();
                    }
                  },
            child: Text(I18n.cancel.tr),
          ),
          FilledButton(
            onPressed: killing
                ? null
                : () async {
                    isKilling.value = true;
                    var closedByTimeout = false;
                    final autoCloseTimer =
                        Timer(const Duration(seconds: 5), () {
                      closedByTimeout = true;
                      if (Get.isDialogOpen ?? false) {
                        Get.back();
                      }
                    });
                    try {
                      final success = await settingsController.killServer();
                      if (success) {
                        if (!closedByTimeout && (Get.isDialogOpen ?? false)) {
                          Get.back();
                        }
                        return;
                      }
                      if (!closedByTimeout) {
                        isKilling.value = false;
                      }
                    } finally {
                      autoCloseTimer.cancel();
                    }
                  },
            child: killing
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(I18n.confirm.tr),
          ),
        ],
      );
    }),
    barrierDismissible: false,
  );
}

class AutoScriptDialogContent extends StatelessWidget {
  const AutoScriptDialogContent({super.key});

  @override
  Widget build(BuildContext context) {
    final scriptService = Get.find<ScriptService>();
    final scriptList = scriptService.scriptModelMap.keys.toList()..sort();
    return scriptList
        .map((item) {
          return Obx(() {
            return <Widget>[
              Expanded(
                child: Text(item, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              Checkbox(
                value: scriptService.autoScriptList.contains(item),
                onChanged: (nv) => scriptService.updateAutoScript(item, nv),
              ),
            ]
                .toRow(mainAxisAlignment: MainAxisAlignment.spaceBetween)
                .paddingSymmetric(vertical: 4, horizontal: 8);
          });
        })
        .toList()
        .toColumn(mainAxisSize: MainAxisSize.min);
  }
}
