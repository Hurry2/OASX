import 'dart:convert';
import 'dart:typed_data';

import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';
import 'package:dio_cache_interceptor_file_store/dio_cache_interceptor_file_store.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_nb_net/flutter_net.dart';
import 'package:get/get.dart' hide FormData, MultipartFile;
import 'package:get_storage/get_storage.dart';
import 'package:oasx/api/api_interceptor.dart';
import 'package:oasx/api/config_transfer_models.dart';
import 'package:oasx/config/constants.dart';
import 'package:oasx/modules/common/models/storage_key.dart';
import 'package:oasx/modules/home/models/script_statistics_models.dart';
import 'package:oasx/modules/home/models/storage_stats_models.dart';
import 'package:oasx/modules/click_statistics/models/click_statistics_models.dart';
import 'package:oasx/modules/weekly_planner/models/weekly_planner_models.dart';
import 'package:oasx/modules/log/log_browser_models.dart';
import 'package:oasx/modules/server/models/deploy_webui_config.dart';
import 'package:oasx/translation/i18n.dart';
import 'package:oasx/translation/i18n_content.dart';
import 'package:oasx/utils/app_snackbar.dart';
import 'package:oasx/api/github_release_model.dart';
import 'package:oasx/utils/logger.dart';

import './home_model.dart';
import './update_info_model.dart';
import 'dio_http_cache/dio_http_cache.dart';

part 'api_client_menu_config.dart';
part 'api_client_config_transfer.dart';
part 'api_client_task_transfer.dart';
part 'api_client_script.dart';
part 'api_client_feedback.dart';
part 'api_client_statistics.dart';
part 'api_client_storage_stats.dart';
part 'api_client_screenshot.dart';
part 'api_client_logs.dart';
part 'api_client_click_statistics.dart';
part 'api_client_weekly_planner.dart';

class ApiResult<T> {
  ApiResult({this.data, this.error, this.code});

  final T? data;
  final String? error;
  final int? code;

  bool get isSuccess => error == null || error!.isEmpty;

  ApiResult.success(this.data) : error = null, code = null;

  ApiResult.failure(this.error, [this.code]) : data = null;

  factory ApiResult.fromJson(Map<String, dynamic> json) {
    return ApiResult(
      data: json['data'],
      error: json['error'],
      code: json['code'],
    );
  }

  factory ApiResult.fromResponse(dynamic value) {
    if (value is Map<String, dynamic> &&
        (value.containsKey('data') ||
            value.containsKey('error') ||
            value.containsKey('code'))) {
      return ApiResult.fromJson(value);
    }
    return ApiResult.success(value as T?);
  }

  Map<String, dynamic> toJson() {
    return {'data': data, 'error': error, 'code': code};
  }
}

class ApiClient {
  /// Base URL dialled while no OAS deploy file has been read yet.
  ///
  /// OAS lets the user change its listener via `Deploy.Webui`, so this is only a
  /// starting point: [applyDeployWebuiConfig] replaces it as soon as the OAS root
  /// path is known.
  static String _fallbackAddress = DeployWebuiConfig.fallback.baseUrl;

  static String get _defaultAddress => _fallbackAddress;

  static final ApiClient _instance = ApiClient._internal();

  factory ApiClient() => _instance;

  late final CacheOptions _cacheOptions;

  /// 客户端构造耗时（毫秒）。
  ///
  /// 登录前的第一个请求实测要 700ms 上下（同一个 /test 用 curl 冷连接只要 ~46ms），
  /// 所以把"构造"与"首个请求"分开量。这里只**记录**、不在构造函数里写日志 ——
  /// `logger` 是 late 变量，而客户端可能在 `initLogger()` 之前就被构造
  /// （`SettingsController` 就会），在构造里写日志会抛 LateInitializationError
  /// 让 App 直接起不来（踩过）。真正打日志的地方是 [testAddress]，那时 logger 一定就绪。
  int initMilliseconds = 0;

  ApiClient._internal() {
    final watch = Stopwatch()..start();
    _configure();
    initMilliseconds = watch.elapsedMilliseconds;
  }

  /// 真正的客户端初始化（缓存存储、拦截器、基址）。
  void _configure() {
    final temporaryDirectory =
        GetStorage().read(StorageKey.temporaryDirectory.name) ?? '';
    final cacheStore = kIsWeb
        ? MemCacheStore()
        : FileCacheStore(temporaryDirectory);
    _cacheOptions = CacheOptions(
      store: cacheStore,
      policy: CachePolicy.request,
      hitCacheOnErrorExcept: [401, 403],
      maxStale: const Duration(days: 7),
      priority: CachePriority.normal,
      cipher: null,
      keyBuilder: CacheOptions.defaultCacheKeyBuilder,
      allowPostMethod: false,
    );
    NetOptions.instance
        .setConnectTimeout(const Duration(seconds: 3))
        .enableLogger(false)
        .addInterceptor(DioCacheInterceptor(options: _cacheOptions))
        .addInterceptor(ApiInterceptor())
        .create();
    NetOptions.instance.dio.transformer = SyncTransformer();
    resetAddress();
  }

  String address = _defaultAddress;

  /// Whether [address] came from the user instead of the OAS deploy file.
  bool _addressIsExplicit = false;

  /// Base URL requests are sent to, with the OAS default filled in.
  ///
  /// Unlike [address] this is never empty, so callers can parse it directly to
  /// build derived URLs such as screenshots or WebSocket endpoints.
  String get baseAddress =>
      address.trim().isEmpty ? _defaultAddress : address.trim();

  bool get hasConfiguredBackendAddress => address.trim().isNotEmpty;

  /// Points the client at a user-supplied backend address.
  ///
  /// A bare `host:port` is accepted and prefixed with `http://`.
  void setAddress(String address) => _applyAddress(address, explicit: true);

  /// Points the client back at the address derived from the OAS deploy file.
  void resetAddress() => _applyAddress(_defaultAddress, explicit: false);

  /// Detaches the client from any backend.
  ///
  /// Used by the web build, which cannot read a local deploy file and therefore
  /// needs an address typed in by the user.
  void clearAddress() => _applyAddress('', explicit: false);

  void _applyAddress(String value, {required bool explicit}) {
    final normalized = _normalizeAddress(value);
    address = normalized;
    _addressIsExplicit = explicit && normalized.isNotEmpty;
    NetOptions.instance.dio.options.baseUrl = normalized.isEmpty
        ? _defaultAddress
        : normalized;
  }

  /// Adds the default scheme to a bare `host:port`, leaving an empty value empty.
  static String _normalizeAddress(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty ||
        trimmed.startsWith('http://') ||
        trimmed.startsWith('https://')) {
      return trimmed;
    }
    return 'http://$trimmed';
  }

  /// Adopts the listener declared by the OAS deploy file.
  ///
  /// Only clients that were never given an explicit address are re-pointed, so
  /// an address typed in by the user always stays authoritative.
  static void applyDeployWebuiConfig(DeployWebuiConfig config) {
    final next = config.baseUrl;
    if (next == _fallbackAddress) {
      return;
    }
    _fallbackAddress = next;
    if (!_instance._addressIsExplicit) {
      _instance._applyAddress(next, explicit: false);
    }
  }

  Future<ApiResult<T>> request<T>(
    Future<Result<dynamic>> Function() apiFn, {
    void Function(String msg, int code)? onError,
  }) async {
    try {
      final res = await apiFn();
      return res.when(
        success: (data) => ApiResult.fromResponse(data),
        failure: (msg, code) {
          onError?.call(msg, code);
          return ApiResult.failure(msg, code);
        },
      );
    } catch (e) {
      printError(info: '$e');
      return ApiResult.failure(e.toString());
    }
  }

  Future<bool> testAddress() async {
    final watch = Stopwatch()..start();
    final res = await request(() => get('/test'), onError: (msg, code) {});
    logger.i(
      '[startup] GET /test in ${watch.elapsedMilliseconds}ms '
      '(client init ${initMilliseconds}ms)',
    );
    return res.isSuccess && res.data == 'success';
  }

  Future<bool> killServer() async {
    final res = await request(
      () => get('/home/kill_server'),
      onError: (msg, code) {},
    );
    return res.isSuccess && res.data == 'success';
  }

  /// Asks the connected OAS backend to pull the latest code and restart.
  Future<bool> updateAndRestartServer() async {
    final res = await request(
      () => get('/home/update_and_restart'),
      onError: (msg, code) {},
    );
    return res.isSuccess && res.data == 'success';
  }

  /// Streams live update progress lines from the OAS backend before restart.
  Stream<String> updateAndRestartStream() async* {
    final streamDio = Dio(
      BaseOptions(
        baseUrl: baseAddress,
        connectTimeout: const Duration(seconds: 5),
        receiveTimeout: const Duration(minutes: 5),
      ),
    );
    try {
      final response = await streamDio.get<ResponseBody>(
        '/home/update_and_restart_stream',
        options: Options(responseType: ResponseType.stream),
      );
      final body = response.data;
      if (body == null) {
        return;
      }
      final lines = body.stream
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter());
      await for (final line in lines) {
        yield line;
      }
    } finally {
      streamDio.close(force: false);
    }
  }

  Future<bool> notifyTest(String setting, String title, String content) async {
    final res = await request(
      () => post(
        '/home/notify_test',
        queryParameters: {
          'setting': setting,
          'title': title,
          'content': content,
        },
      ),
    );
    if (res.isSuccess && res.data == true) {
      Get.snackbar(I18n.notifyTestSuccess.tr, '');
      return true;
    }
    Get.snackbar(I18n.notifyTestFailed.tr, res.data.toString());
    return false;
  }

  Future<GithubReleaseModel> getGithubRelease() async {
    final res = await getGithubReleaseResult();
    return res.isSuccess && res.data != null ? res.data! : GithubReleaseModel();
  }

  Future<ApiResult<GithubReleaseModel>> getGithubReleaseResult() async {
    final res = await request<GithubReleaseModel>(
      () => get(updateUrlGithub, decodeType: GithubReleaseModel()),
    );
    return res;
  }

  Future<ReadmeGithubModel> getGithubReadme() async {
    final res = await request(
      () => get(
        readmeUrlGithub,
        options: buildCacheOptions(
          const Duration(days: 7),
          options: Options(extra: {'cache': true}),
        ),
        decodeType: ReadmeGithubModel(),
      ),
    );
    return res.isSuccess ? res.data : ReadmeGithubModel();
  }

  Future<UpdateInfoModel> getUpdateInfo() async {
    final res = await request(() => get('/home/update_info'));
    return res.isSuccess
        ? UpdateInfoModel.fromJson(res.data)
        : UpdateInfoModel();
  }

  Future<String?> getExecuteUpdate() async {
    final res = await request(() => get('/home/execute_update'));
    if (res.isSuccess) {
      showDialog('Update', res.data.toString());
      return res.data;
    }
    return res.data;
  }

  Future<bool> putChineseTranslate() async {
    final res = await request(
      () => put('/home/chinese_translate', data: Messages().all_cn_translate),
    );
    return res.isSuccess && res.data == true;
  }

  Future<Map<String, Map<String, String>>> getAdditionalTranslate() async {
    final res = await request(() => get('/home/additional_translate'));
    final result = <String, Map<String, String>>{};
    if (res.isSuccess) {
      result['zh_CN'] = (res.data['zh-CN'] as Map).cast<String, String>();
      result['en_US'] = (res.data['en-US'] as Map).cast<String, String>();
    }
    return result;
  }
}
