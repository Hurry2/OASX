import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, VoidCallback, defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:oasx/api/api_client.dart';
import 'package:oasx/api/sse_client.dart';
import 'package:oasx/modules/log/log_browser_models.dart';
import 'package:oasx/translation/i18n_content.dart';
import 'package:oasx/utils/app_snackbar.dart';
import 'package:oasx/utils/browser_download_io.dart'
    if (dart.library.html) 'package:oasx/utils/browser_download_web.dart';
import 'package:oasx/utils/file_save_stub.dart'
    if (dart.library.io) 'package:oasx/utils/file_save_io.dart';

part 'script_log_browser_actions.dart';
part 'script_log_browser_error_detail_render.dart';
part 'script_log_browser_errors.dart';
part 'script_log_browser_error_render.dart';
part 'script_log_browser_info.dart';
part 'script_log_browser_sections.dart';
part 'script_log_browser_state.dart';
part 'script_log_browser_stream.dart';
part 'script_log_browser_window.dart';

/// Lines requested for initial info-log window load (covers the latest task).
const int kLogWindowLoadLines = 1000;

/// Bytes requested for initial info-log window load (512 KB).
const int kLogWindowLoadBytes = 512 * 1024;

/// Lines requested when user scrolls or clicks to load older logs.
const int kLogOlderWindowLoadLines = 4000;

/// Bytes requested when loading older logs (1 MB).
const int kLogOlderWindowLoadBytes = 1024 * 1024;

/// 窗口保留的最新日志天数（用户要求保留两天）。
const int kLogRetainedDays = 2;

/// 常驻窗口的文本字节软上限（按实测约 316 B/行，32 MB ≈ 10 万行）。
///
/// 两天内如果超过它就从最旧的一端提前收缩 —— 内存不会被日志量无限拉高。
const int kLogMaxRetainedBytes = 32 * 1024 * 1024;

/// 单个任务点进去最多看多少行（只看最近这些行；更完整的日志直接看 txt 文件）。
const int kLogTaskMaxLines = 1000;

/// 实时追加一次最多取多少行（服务端 MAX_STREAM_LIMIT_LINES = 1000）。
const int kLogStreamLoadLines = 1000;

/// Script-scoped log browser controller.
class ScriptLogBrowserController extends GetxController {
  /// Creates one script log browser controller.
  ScriptLogBrowserController({required this.scriptName});

  /// Script name owned by this controller.
  final String scriptName;

  /// Current selected tab.
  final activeTab = ScriptLogBrowserTab.info.obs;

  /// Info log lines.
  final lines = <ScriptLogLine>[].obs;

  /// Cached set of info log keys for fast deduplication.
  final _lineKeys = <String>{};

  /// Cached score for the widest info log line (recomputed lazily).
  int _maxLineWidthScore = 0;

  /// Signature the cached widest-line score was computed from.
  String _widthScoreSignature = '';

  /// Cached list of visible task sections, plus the signature it was built from.
  ///
  /// 缓存用"行列表签名"校验而不是靠 ever 钩子：控制器可能被直接 new 出来（测试），
  /// 那时 onInit 不会跑，靠钩子失效会拿到过期数据。
  List<ScriptLogSection>? _visibleSectionCache;
  String _visibleSectionCacheSignature = '';

  /// Cached list of every task section in the window.
  List<ScriptLogSection>? _allSectionCache;
  String _allSectionCacheSignature = '';

  /// Key → section index over [_allSectionCache] for O(1) lookups.
  Map<String, ScriptLogSection>? _sectionIndexCache;

  /// Whether info latest window is loading.
  final infoLoading = false.obs;

  /// Whether an older info window is loading.
  final olderLoading = false.obs;

  /// User-visible info error.
  final infoError = ''.obs;

  /// Current live stream status.
  final streamStatus = ScriptLogStreamStatus.idle.obs;

  /// Whether info logs should follow bottom.
  final autoScroll = true.obs;

  /// Whether long log lines should wrap in the viewport.
  final wrapLines = true.obs;

  /// Error log list items.
  final errorItems = <ScriptErrorLogItem>[].obs;

  /// Selected error item id.
  final selectedErrorId = ''.obs;

  /// Selected error item title captured from the list page.
  final selectedErrorTitle = ''.obs;

  /// Selected error detail.
  final selectedErrorDetail = Rxn<ScriptErrorLogDetail>();

  /// Prepared error detail log lines for virtual rendering.
  final selectedErrorLogLines = <String>[].obs;

  /// Cached score for the widest error detail log line.
  final selectedErrorLogMaxWidthScore = 0.obs;

  /// Image download keys currently running.
  final downloadingImageKeys = <String>[].obs;

  /// Whether the selected error report Markdown is being saved.
  final downloadingErrorReport = false.obs;

  /// Whether the error detail page is visible.
  final errorDetailVisible = false.obs;

  /// Whether error list is loading.
  final errorListLoading = false.obs;

  /// Whether error detail is loading.
  final errorDetailLoading = false.obs;

  /// Whether error log lines are being prepared.
  final errorLogPreparing = false.obs;

  /// Whether remaining error log lines are still appending.
  final errorLogAppending = false.obs;

  /// User-visible error page failure.
  final errorMessage = ''.obs;

  /// Whether error list has more pages.
  final errorHasMore = false.obs;

  /// Last saved viewport offset.
  double savedScrollOffset = 0;

  /// First visible log anchor key.
  String savedAnchorKey = '';

  /// Pixel delta from viewport top to anchor.
  double savedAnchorDelta = 0;

  /// Callback used by UI to follow bottom.
  VoidCallback? scrollToBottom;

  /// Callback used by UI to restore saved offset.
  void Function(double offset)? restoreScrollOffset;

  /// Callback used by UI after history prepend.
  void Function(int insertedCount)? preserveViewportAfterPrepend;

  /// Callback used by UI to reset the error detail viewport.
  VoidCallback? resetErrorDetailViewport;

  /// UI owner currently bound to viewport callbacks.
  Object? viewportOwner;

  /// Cursor for loading older log lines.
  String? olderCursor;

  /// Cursor for starting live stream.
  String liveCursor = '';

  /// Whether the history start has been reached.
  bool reachedStart = false;

  /// Active SSE client.
  ApiSseClient? streamClient;

  /// Periodic refresh timer for the visible error list.
  Timer? errorListRefreshTimer;

  /// Revision used to drop stale async results.
  int revision = 0;

  /// Error list next page cursor.
  String? errorNextCursor;

  /// Active info load request id.
  int _infoLoadRequestId = 0;

  /// Whether the latest task section has already been auto-opened once.
  bool _hasAutoOpenedLatestTask = false;

  /// Active older log request id.
  int _olderLoadRequestId = 0;

  /// Active error list request id.
  int _errorListRequestId = 0;

  /// Active error detail request id.
  int _errorDetailRequestId = 0;

  /// Token used to cancel stale error detail render work.
  int _errorDetailRenderToken = 0;

  /// Whether a bottom sync has already been queued for this frame.
  bool _bottomSyncQueued = false;

  /// Whether info view should reload the latest window when re-entered.
  bool _shouldRefreshLatestOnInfoResume = false;

  /// Task section currently opened in the info log view ('' = card list).
  final selectedLogTaskKey = ''.obs;

  /// Display label of the opened task, kept even when its section stops
  /// resolving so the sub-view never falls back on its own.
  final openedLogTaskLabel = ''.obs;

  /// Snapshot of the opened task's lines, taken when the task was opened.
  final openedLogTaskLines = <ScriptLogLine>[].obs;

  /// Section bounds the current snapshot was built from (skip needless rebuilds).
  int _openedSectionFirstIndex = -1;
  int _openedSectionLineCount = -1;

  /// 打开任务前卡片列表的滚动位置；返回时恢复（0 表示不恢复）。
  double _cardListOffset = 0;

  /// Returns whether info view should reload latest logs on the next activate.
  bool get shouldRefreshLatestOnInfoResume => _shouldRefreshLatestOnInfoResume;

  @override
  void onInit() {
    // 打开的活任务会持续追加新行, 需要跟着刷新快照。
    // 其余缓存按签名惰性校验（见 _sectionCacheSignature），不依赖这个钩子。
    ever(lines, (_) => refreshOpenedLogTask());
    super.onInit();
  }

  /// Cheap signature of the current line list, used to validate cached sections.
  ///
  /// 日志只会追加/前插/裁剪，不会原地改内容，所以"长度 + 首尾行 key"足够当签名。
  String get _sectionCacheSignature => lines.isEmpty
      ? '0'
      : '${lines.length}|${lines.first.key}|${lines.last.key}';

  /// Widest info log line score, computed on demand.
  ///
  /// 只有横向滚动（不换行）时才需要它，所以惰性算，避免每次增删都全量扫一遍。
  int get maxLineWidthScore {
    final signature = _sectionCacheSignature;
    if (signature != _widthScoreSignature) {
      _recomputeMaxLineWidthScore(signature);
    }
    return _maxLineWidthScore;
  }

  /// Number of rows the info list would render right now (O(1)).
  int get logRowCount =>
      isLogTaskOpened ? openedLogTaskLines.length : visibleLogSections.length;

  /// Anchor line key of one rendered row index (O(1); avoids building every row).
  String logRowAnchorKeyAt(int index) {
    if (index < 0) {
      return '';
    }
    if (isLogTaskOpened) {
      if (index >= openedLogTaskLines.length) {
        return '';
      }
      return openedLogTaskLines[index].key;
    }
    final sections = visibleLogSections;
    if (index >= sections.length) {
      return '';
    }
    final section = sections[index];
    if (section.firstIndex >= lines.length) {
      return '';
    }
    return lines[section.firstIndex].key;
  }

  @override
  void onClose() {
    scrollToBottom = null;
    restoreScrollOffset = null;
    preserveViewportAfterPrepend = null;
    resetErrorDetailViewport = null;
    stopErrorListAutoRefresh();
    unawaited(stopStream());
    super.onClose();
  }
}

/// Scores a log line width by a rough monospace character budget.
int _scoreScriptLogLineWidth(String text) {
  return text.runes.fold(0, (total, rune) {
    return total + (rune > 255 ? 2 : 1);
  });
}
