part of 'dashboard_controller.dart';

extension HomeDashboardStartupX on HomeDashboardController {
  Future<void> checkStartupConnection() async {
    if (HomeDashboardController._hasCheckedStartupConnection) {
      return;
    }
    HomeDashboardController._hasCheckedStartupConnection = true;
    await _runStartupConnectionCheck(
      enableAutoDeploy: true,
      showFailureSnack: true,
      triggerAutoRun: true,
    );
  }

  Future<void> refreshAfterSettingsChanged() async {
    try {
      // 状态重置失败（例如某个长连接关不掉）不能阻断重新连接：否则切换后端
      // 地址后界面会一直停在旧主机的数据上，只能手动点刷新。settings_controller
      // 里杀服务后的同类调用也是这么兜的。
      await _scriptService.resetDashboardState().timeout(
        const Duration(seconds: 5),
      );
    } catch (e) {
      printError(info: 'resetDashboardState failed: $e');
    }
    await _runStartupConnectionCheck(
      enableAutoDeploy: true,
      showFailureSnack: true,
      triggerAutoRun: true,
    );
  }

  Future<void> retryStartupConnection() async {
    await _runStartupConnectionCheck(
      enableAutoDeploy: false,
      showFailureSnack: false,
      triggerAutoRun: false,
    );
  }

  Future<void> refreshAfterExternalConnected() async {
    if (isStartupChecking.value) {
      return;
    }
    isStartupChecking.value = true;
    try {
      await _refreshScriptsAfterConnected(triggerAutoRun: true);
    } finally {
      isStartupChecking.value = false;
      startupLoadingMessage.value = '';
    }
  }

  /// Reconnects stale sockets and reloads script states when mobile resumes
  /// from background.
  Future<void> refreshOnAppResumed() async {
    if (isStartupChecking.value || isStartupConnectionFailed.value) {
      return;
    }
    if (ApiClient().baseAddress.trim().isEmpty) {
      return;
    }
    try {
      await _scriptService.wsService.closeAll().timeout(
        const Duration(seconds: 3),
      );
    } catch (_) {}
    try {
      await _scriptService.reloadFromServer();
    } catch (e) {
      printError(info: 'refreshOnAppResumed failed: $e');
    }
  }

  void markConnectionFailedFromKillServer() {
    isStartupChecking.value = false;
    isStartupAutoDeploying.value = false;
    startupLoadingMessage.value = '';
    isStartupConnectionFailed.value = true;
  }

  Future<void> _runStartupConnectionCheck({
    required bool enableAutoDeploy,
    required bool showFailureSnack,
    required bool triggerAutoRun,
  }) async {
    if (isStartupChecking.value) {
      return;
    }
    isStartupChecking.value = true;
    isStartupConnectionFailed.value = false;
    try {
      if (PlatformUtils.isWeb && !ApiClient().hasConfiguredBackendAddress) {
        isStartupConnectionFailed.value = true;
        return;
      }
      startupLoadingMessage.value = I18n.homeLoadingAutoLogin;
      final startupWatch = Stopwatch()..start();
      final connected = await ApiClient().testAddress();
      logger.i(
        '[startup] testAddress connected=$connected '
        'in ${startupWatch.elapsedMilliseconds}ms',
      );
      if (connected) {
        final scriptsWatch = Stopwatch()..start();
        await _refreshScriptsAfterConnected(triggerAutoRun: triggerAutoRun);
        logger.i(
          '[startup] scripts loaded in ${scriptsWatch.elapsedMilliseconds}ms',
        );
        final translationsWatch = Stopwatch()..start();
        await _refreshTranslationsAfterLogin();
        logger.i(
          '[startup] translations loaded in '
          '${translationsWatch.elapsedMilliseconds}ms '
          '(login total ${startupWatch.elapsedMilliseconds}ms)',
        );
        return;
      }

      if (showFailureSnack) {
        showAppSnackbar(
          I18n.loginError.tr,
          I18n.loginErrorMsg.tr,
          isError: true,
        );
      }
      if (!enableAutoDeploy || !Get.isRegistered<SettingsController>()) {
        isStartupConnectionFailed.value = true;
        return;
      }

      final settings = Get.find<SettingsController>();
      if (!PlatformUtils.isDesktop || !settings.autoDeploy.value) {
        isStartupConnectionFailed.value = true;
        return;
      }

      final serverController = Get.isRegistered<ServerController>()
          ? Get.find<ServerController>()
          : Get.put<ServerController>(ServerController(), permanent: true);
      startupLoadingMessage.value = I18n.homeLoadingAutoDeploying;
      isStartupAutoDeploying.value = true;
      try {
        await serverController.run();
        await _waitUntilDeployFinished(serverController);
      } finally {
        isStartupAutoDeploying.value = false;
      }

      startupLoadingMessage.value = I18n.homeLoadingAutoLogin;
      final connectedAfterDeploy = await _waitForAddressConnected();
      if (connectedAfterDeploy) {
        await _refreshScriptsAfterConnected(triggerAutoRun: triggerAutoRun);
        await _refreshTranslationsAfterLogin();
        return;
      }

      isStartupConnectionFailed.value = true;
    } finally {
      isStartupChecking.value = false;
      startupLoadingMessage.value = '';
    }
  }

  Future<void> _refreshScriptsAfterConnected({
    required bool triggerAutoRun,
  }) async {
    isStartupConnectionFailed.value = false;
    startupLoadingMessage.value = I18n.homeLoadingConfigDetail;
    await _scriptService.reloadFromServer();

    if (!triggerAutoRun) {
      return;
    }
    unawaited(_scriptService.autoRunScript());
  }

  Future<void> _refreshTranslationsAfterLogin() async {
    if (!Get.isRegistered<LocaleService>()) {
      return;
    }
    try {
      await Get.find<LocaleService>().refreshTransFromRemote();
    } catch (_) {
      // Keep login flow working even if translation refresh fails.
    }
  }

  Future<bool> _waitForAddressConnected({
    int retries = 10,
    Duration delay = const Duration(milliseconds: 500),
  }) async {
    for (var i = 0; i < retries; i++) {
      final connected = await ApiClient().testAddress();
      if (connected) {
        return true;
      }
      if (i < retries - 1) {
        await Future.delayed(delay);
      }
    }
    return false;
  }

  Future<void> _waitUntilDeployFinished(ServerController controller) async {
    var retries = 0;
    while (controller.isDeployLoading.value && retries < 20) {
      retries += 1;
      await Future.delayed(const Duration(milliseconds: 250));
    }
  }
}
