import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:get_storage/get_storage.dart';
import 'package:oasx/modules/common/models/storage_key.dart';
import 'package:oasx/modules/common/models/window_state.dart';
import 'package:oasx/modules/common/widgets/exit_confirm_dialog.dart';
import 'package:oasx/service/app_exit_service.dart';
import 'package:oasx/service/system_tray_service.dart';
import 'package:oasx/utils/platform_utils.dart';
import 'package:window_manager/window_manager.dart';

part 'window_service_exit.dart';

const Size _defaultDesktopWindowSize = Size(1200, 800);
const Size _minimumWindowsWindowSize = Size(260, 420);

class WindowService extends GetxService with WindowListener {
  // ignore: unused_field
  final _storage = GetStorage();
  final Completer<void> _readyCompleter = Completer<void>();
  Future<void> get ready => _readyCompleter.future;

  bool _didInitDesktop = false;
  bool _isSystemTrayReady = false;
  int _trayInitToken = 0;

  Timer? _debounceTimer;
  DateTime? _lastSaveTime;
  final enableWindowState = false.obs;
  final enableSystemTray = false.obs;

  /// 窗口整体不透明度（1 = 不透明；< 1 时桌面会透出来）。
  final windowOpacity = 1.0.obs;

  @override
  Future<void> onInit() async {
    try {
      await _initDesktopIfNeeded();
    } catch (e) {
      printError(info: 'window init failed: $e');
    } finally {
      if (!_readyCompleter.isCompleted) {
        _readyCompleter.complete();
      }
    }
    super.onInit();
  }

  Future<void> _initDesktopIfNeeded() async {
    if (_didInitDesktop || !PlatformUtils.isDesktop) return;
    _didInitDesktop = true;

    await windowManager.ensureInitialized();

    enableWindowState.value =
        _storage.read(StorageKey.enableWindowState.name) ?? false;
    enableSystemTray.value =
        _storage.read(StorageKey.enableSystemTray.name) ?? false;
    windowOpacity.value =
        (_storage.read(StorageKey.windowOpacity.name) as num?)?.toDouble() ??
        1.0;

    final lastState = await initWindowState();

    await windowManager.waitUntilReadyToShow(buildWindowOptions(lastState));
    windowManager.addListener(this);
    await _applyWindowOpacity();

    _kickoffSystemTrayInit();
  }

  /// 应用窗口整体不透明度（< 1 时桌面会透出来）。
  Future<void> _applyWindowOpacity() async {
    if (!PlatformUtils.isDesktop) {
      return;
    }
    // 1.0 = 完全不透明，也就是默认值：这时别白打一次原生调用 ——
    // 它挂在窗口就绪之前的关键路径上（启动实测 windowReady ≈ 331ms）。
    if (windowOpacity.value >= 1.0) {
      return;
    }
    try {
      await windowManager.setOpacity(windowOpacity.value);
    } catch (e) {
      // 某些平台不支持，静默忽略即可。
      printError(info: 'set window opacity failed: $e');
    }
  }

  /// 调整窗口整体不透明度（1 = 不透明）。
  void setWindowOpacity(double value) {
    final clamped = value.clamp(0.4, 1.0).toDouble();
    if (windowOpacity.value == clamped) {
      return;
    }
    windowOpacity.value = clamped;
    _storage.write(StorageKey.windowOpacity.name, clamped);
    unawaited(_applyWindowOpacity());
  }

  void _kickoffSystemTrayInit() {
    if (!PlatformUtils.isDesktop) return;

    if (!enableSystemTray.value) {
      _isSystemTrayReady = false;
      unawaited(windowManager.setPreventClose(true));
      return;
    }

    _isSystemTrayReady = false;
    unawaited(windowManager.setPreventClose(true));

    final token = ++_trayInitToken;
    unawaited(_ensureSystemTrayReady(token));
  }

  Future<void> _ensureSystemTrayReady(int token) async {
    const maxAttempts = 30;
    const retryDelay = Duration(seconds: 1);

    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      if (!PlatformUtils.isDesktop) return;
      if (!enableSystemTray.value) return;
      if (token != _trayInitToken) return;
      if (!Get.isRegistered<SystemTrayService>()) return;

      final ok = await Get.find<SystemTrayService>().showTray();
      if (ok) {
        _isSystemTrayReady = true;
        await windowManager.setPreventClose(true);
        return;
      }

      await Future.delayed(retryDelay);
    }

    printInfo(info: 'system tray init failed, allow window close.');
    _isSystemTrayReady = false;
    await windowManager.setPreventClose(true);
  }

  WindowOptions buildWindowOptions(WindowStateModel? lastState) {
    final minimumSize = PlatformUtils.isWindows
        ? _minimumWindowsWindowSize
        : null;
    final initialSize = _resolveInitialWindowSize(
      lastState,
      minimumSize: minimumSize,
    );
    return WindowOptions(
      size: initialSize,
      center: lastState == null,
      minimumSize: minimumSize,
      backgroundColor: Colors.transparent,
      skipTaskbar: false,
      titleBarStyle: TitleBarStyle.hidden,
    );
  }

  Size _resolveInitialWindowSize(
    WindowStateModel? lastState, {
    Size? minimumSize,
  }) {
    if (lastState == null) {
      return _defaultDesktopWindowSize;
    }
    if (minimumSize == null) {
      return Size(lastState.width, lastState.height);
    }
    return Size(
      lastState.width < minimumSize.width ? minimumSize.width : lastState.width,
      lastState.height < minimumSize.height
          ? minimumSize.height
          : lastState.height,
    );
  }

  static bool _isValidWindowBounds(
    double x,
    double y,
    double width,
    double height,
  ) {
    if (!x.isFinite || !y.isFinite || !width.isFinite || !height.isFinite) {
      return false;
    }
    // Windows 最小化时会报告 -32000（按 DPI 缩放后约 -21333）及极小尺寸；
    // 用 -10000 作为阈值，既能保留多显示器负坐标，又能拦截最小化哨兵值。
    if (x <= -10000 || y <= -10000) {
      return false;
    }
    if (width < _minimumWindowsWindowSize.width ||
        height < _minimumWindowsWindowSize.height) {
      return false;
    }
    return true;
  }

  Future<WindowStateModel?> initWindowState() async {
    if (!enableWindowState.value) return null;
    final jsonStr = _storage.read(StorageKey.windowState.name);
    if (jsonStr == null) return null;
    try {
      final lastState = WindowStateModel.fromJson(
        json.decode(jsonStr) as Map<String, dynamic>,
      );
      if (!_isValidWindowBounds(
        lastState.x,
        lastState.y,
        lastState.width,
        lastState.height,
      )) {
        _storage.remove(StorageKey.windowState.name);
        return null;
      }
      await windowManager.setBounds(
        Rect.fromLTWH(
          lastState.x,
          lastState.y,
          lastState.width,
          lastState.height,
        ),
      );
      return lastState;
    } catch (_) {
      _storage.remove(StorageKey.windowState.name);
      return null;
    }
  }

  Future<void> _saveWindowState() async {
    if (!PlatformUtils.isDesktop || !enableWindowState.value) return;
    if (await windowManager.isMinimized()) return;
    final size = await windowManager.getSize();
    final pos = await windowManager.getPosition();
    if (!_isValidWindowBounds(pos.dx, pos.dy, size.width, size.height)) {
      return;
    }
    final state = WindowStateModel(
      x: pos.dx,
      y: pos.dy,
      width: size.width,
      height: size.height,
    );
    _storage.write(StorageKey.windowState.name, json.encode(state.toJson()));
    printInfo(info: 'save window state:${state.toJson()}');
  }

  void _scheduleSave() {
    if (!PlatformUtils.isDesktop || !enableWindowState.value) return;
    final now = DateTime.now();
    if (_lastSaveTime == null ||
        now.difference(_lastSaveTime!) > const Duration(seconds: 2)) {
      _lastSaveTime = now;
      _saveWindowState();
    }
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 500), () async {
      _lastSaveTime = DateTime.now();
      await _saveWindowState();
    });
  }

  @override
  void onWindowMove() => _scheduleSave();
  @override
  void onWindowResize() => _scheduleSave();

  @override
  void onWindowClose() async {
    _debounceTimer?.cancel();
    final preventClose = await windowManager.isPreventClose();
    if (!preventClose) return;
    await _saveWindowState();
    final result = await _resolveCloseAction();
    if (result == null) return;
    await _applyCloseAction(result);
  }

  @override
  void onClose() {
    if (PlatformUtils.isDesktop) {
      windowManager.removeListener(this);
    }
    _debounceTimer?.cancel();
    super.onClose();
  }

  void updateWindowStateEnable(bool newVal) {
    enableWindowState.value = newVal;
    _storage.write(StorageKey.enableWindowState.name, newVal);
  }

  Future<void> updateSystemTrayEnable(bool newVal) async {
    _updateSystemTrayPreference(newVal);

    if (!PlatformUtils.isDesktop) return;

    if (newVal) {
      _kickoffSystemTrayInit();
      return;
    }

    _trayInitToken++;
    _isSystemTrayReady = false;
    await windowManager.setPreventClose(true);
    if (!Get.isRegistered<SystemTrayService>()) {
      return;
    }
    await Get.find<SystemTrayService>().hideTray();
  }

  void _updateSystemTrayPreference(bool enabled) {
    enableSystemTray.value = enabled;
    _storage.write(StorageKey.enableSystemTray.name, enabled);
  }
}
