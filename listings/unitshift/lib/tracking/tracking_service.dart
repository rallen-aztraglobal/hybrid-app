import 'dart:async';

import 'package:appsflyer_sdk/appsflyer_sdk.dart';
import 'package:adjust_sdk/adjust.dart';
import 'package:adjust_sdk/adjust_config.dart';
import 'package:adjust_sdk/adjust_event.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../gate/b_side_url.dart';
import '../gate/gate_config.dart';

/// 归因上报（AppsFlyer + Adjust）。
///
/// 口径（对齐 ADR-0014 §8 / ADR-0013）：
/// - **A 面、B 面都初始化 SDK**。安装/会话由 SDK 自动归因。「集成了却完全不用」在审核侧反而可疑，
///   故初始化本身放在启动路径、与 A/B 判定无关。
/// - 进入 B 面时补一个 AF **标准事件** `af_content_view`（标准事件名，出现在工具类 App 里也不违和）。
/// - key 为占位/空 → 对应 SDK **不初始化、不上报**（no-op），与后端「未绑定即休眠」同构。
/// - 全程吞异常：归因失败绝不能影响 App 启动或 A/B 呈现。
///
/// **归因带入 B 面**（2026-12-09）：判 B 时用 [decorateBSideUrl] 给服务端下发的地址补上
/// `af_id`（AppsFlyer ID）与 `af_campaign`（安装归因的 campaign）。Wave Play 据此把用户当作
/// 本包的 App 用户注册、按 campaign 末尾 `_P{代理ID}` 认代理，注册、充值再经 ad-system
/// 以 S2S 回传给 AppsFlyer。只带 AppsFlyer 自己的 ID，不带 GAID。
class TrackingService {
  TrackingService._();
  static final TrackingService instance = TrackingService._();

  /// 缓存安装归因的 campaign：首次启动时 AF 的回调要 1–3 秒才到，之后每次启动也会回调，
  /// 但先读缓存就不用等。
  static const String _prefsCampaign = 'unitshift_af_campaign';

  /// 是否已收到过一次 AF 安装归因（自然量也算）。收到过就不必再等，没有 campaign 即自然量。
  static const String _prefsConversionKnown = 'unitshift_af_conversion_known';

  /// 存缓存时的 AppsFlyer ID。缓存只认同一次安装：卸载重装后 Android 自动备份会把
  /// SharedPreferences 恢复回来，AF 却发了新 ID —— 旧安装的 campaign 不能配新 ID 带出去。
  static const String _prefsConversionAfId = 'unitshift_af_conversion_af_id';

  /// 取 AF ID 的超时。它是本地调用，正常几毫秒；单独计时，不占等归因回调的预算。
  static const Duration _uidTimeout = Duration(seconds: 1);

  bool _afReady = false;
  AppsflyerSdk? _af;

  /// init 只跑一次；[decorateBSideUrl] 要等它收尾。
  Future<void>? _initFuture;

  /// 最近一次安装归因的 campaign（Non-organic 才有）。
  String? _afCampaign;

  /// 是否已拿到过安装归因（本次回调或缓存）。
  bool _conversionKnown = false;

  /// 本次启动是否收到过回调。收到过就以回调为准，不再核对缓存。
  bool _conversionThisRun = false;

  /// 缓存里记的 AF ID，见 [_prefsConversionAfId]。
  String? _cachedConversionAfId;

  /// 本次启动 AF 安装归因回调到达（不论成败）时完成。
  final Completer<void> _conversionArrived = Completer<void>();

  /// 占位/空值判定：TODO_ 前缀或空串都视为「未配置」。
  static bool _configured(String v) =>
      v.isNotEmpty &&
      !v.startsWith('TODO') &&
      !v.startsWith(
        'id'
        'TODO',
      );

  /// 启动时调用，初始化 AF 与 Adjust（各自按 key 是否配置决定启不启）。重复调用只跑一次。
  Future<void> init() => _initFuture ??= _init();

  Future<void> _init() async {
    await _loadCachedConversion();
    await _initAppsFlyer();
    _initAdjust();
  }

  Future<void> _initAppsFlyer() async {
    // devKey 与 appId 都需配置才启用：本包仅发 Android，iOS 的 App Store ID 未定、appId 为占位，
    // 故 iOS 侧 AF 保持 no-op；Android 的 appId=包名恒有效，devKey 已填即启用。
    if (!_configured(GateConfig.appsFlyerDevKey) ||
        !_configured(GateConfig.appsFlyerAppId)) {
      return;
    }
    try {
      final options = AppsFlyerOptions(
        afDevKey: GateConfig.appsFlyerDevKey,
        appId: GateConfig.appsFlyerAppId,
        showDebug: false,
      );
      final af = AppsflyerSdk(options);
      // 监听必须在 initSdk 之前挂上：开了 registerConversionDataCallback 后回调随时会来，
      // 插件那头按 id 取监听用的是 `!`，没挂就抛错。
      af.onInstallConversionData((res) => _onInstallConversionData(res, af));
      await af.initSdk(
        registerConversionDataCallback: true,
        registerOnAppOpenAttributionCallback: false,
        registerOnDeepLinkingCallback: false,
      );
      _af = af;
      _afReady = true;
    } catch (_) {
      _afReady = false;
    }
  }

  /// AF 安装归因回调，形如 `{status: success, payload: {af_status, campaign, media_source, …}}`。
  /// 成功才记：Non-organic 取 campaign，Organic 记为没有 campaign。
  ///
  /// 注意 Android 上归因**失败时这个回调根本不来**：插件把失败的错误串当 JSON 解析，抛了就吞掉。
  /// 所以 [decorateBSideUrl] 的等待只能靠超时收尾，别指望失败回调放行。
  void _onInstallConversionData(dynamic res, AppsflyerSdk af) {
    try {
      if (res is Map && res['status'] == 'success' && res['payload'] is Map) {
        final payload = res['payload'] as Map;
        final campaign = payload['campaign'];
        final nonOrganic = payload['af_status'] == 'Non-organic';
        _afCampaign = (nonOrganic && campaign is String && campaign.trim().isNotEmpty)
            ? campaign.trim()
            : null;
        _conversionKnown = true;
        _conversionThisRun = true;
        // ignore: discarded_futures
        _saveConversion(af);
      }
    } catch (_) {
      // 解析失败当没收到，不影响任何流程。
    }
    if (!_conversionArrived.isCompleted) _conversionArrived.complete();
  }

  Future<void> _loadCachedConversion() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _conversionKnown = prefs.getBool(_prefsConversionKnown) ?? false;
      _afCampaign = prefs.getString(_prefsCampaign);
      _cachedConversionAfId = prefs.getString(_prefsConversionAfId);
    } catch (_) {}
  }

  /// 连同当时的 AF ID 一起存。拿不到 ID 就不存 —— 没法核对是不是同一次安装的缓存，不如没有。
  Future<void> _saveConversion(AppsflyerSdk af) async {
    try {
      final afId = await af.getAppsFlyerUID().timeout(_uidTimeout);
      if (afId == null || afId.isEmpty) return;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefsConversionKnown, true);
      await prefs.setString(_prefsConversionAfId, afId);
      final campaign = _afCampaign;
      if (campaign == null) {
        await prefs.remove(_prefsCampaign);
      } else {
        await prefs.setString(_prefsCampaign, campaign);
      }
    } catch (_) {}
  }

  /// 判 B 时调用：给服务端下发的 B 面地址补上 `af_id` 与 `af_campaign`（见类注释）。
  ///
  /// 先取 AF ID（回传全靠它，单独超时 [_uidTimeout]），再等安装归因回调：首次启动多半还没回来，
  /// 等到 [wait] 用完为止，到点就有什么带什么。AF 没启用时原样返回。
  /// 最长约 [wait] + [_uidTimeout]；调用时工具界面已经在显示，用户看不出来。
  Future<String> decorateBSideUrl(
    String url, {
    Duration wait = const Duration(seconds: 3),
  }) async {
    final clock = Stopwatch()..start();
    Duration left() {
      final d = wait - clock.elapsed;
      return d.isNegative ? Duration.zero : d;
    }

    try {
      await init().timeout(wait);
    } catch (_) {}
    final af = _af;
    if (!_afReady || af == null) return url;

    String? afId;
    try {
      afId = await af.getAppsFlyerUID().timeout(_uidTimeout);
    } catch (_) {}

    // 缓存不是这次安装留下的（卸载重装被自动备份恢复，AF 发了新 ID），或拿不到 ID 没法核对：
    // 不认缓存，等本次回调。本次已收到回调的不用核对。中间没有 await，回调插不进来。
    if (_conversionKnown &&
        !_conversionThisRun &&
        (afId == null || afId != _cachedConversionAfId)) {
      _conversionKnown = false;
      _afCampaign = null;
    }
    if (!_conversionKnown && !_conversionArrived.isCompleted) {
      try {
        await _conversionArrived.future.timeout(left());
      } catch (_) {}
    }
    return withAttribution(url, afId: afId, afCampaign: _afCampaign);
  }

  void _initAdjust() {
    if (!_configured(GateConfig.adjustAppToken)) return;
    try {
      final env = GateConfig.adjustEnvironment == 'sandbox'
          ? AdjustEnvironment.sandbox
          : AdjustEnvironment.production;
      Adjust.initSdk(AdjustConfig(GateConfig.adjustAppToken, env));
    } catch (_) {
      // 忽略：Adjust 不可用不影响 App。
    }
  }

  /// 单次上报调用的超时上限。
  ///
  /// **不要去掉。** 这条路径上（判 B → 补归因参数 → 发事件 → 弹窗）本来只有这一个
  /// await 没有上限：AppsFlyer 的域名被某地运营商挡掉时，`logEvent` 会一直悬着，
  /// 弹窗就永远不出现 —— 而且日志里不会有任何报错，B 面收入静默归零。
  /// 2026-12-15 在模拟器上复现过一次「DNS 挡掉 AF 时 14 秒没弹窗」。
  static const Duration _reportTimeout = Duration(seconds: 2);

  /// 进入 B 面时调用：发 AF 标准事件 af_content_view（+ 可选的 Adjust 事件）。
  Future<void> onEnterBSide() async {
    if (_afReady && _af != null) {
      try {
        await _af!
            .logEvent('af_content_view', <String, dynamic>{})
            .timeout(_reportTimeout);
      } catch (_) {}
    }
    final token = GateConfig.adjustContentViewToken;
    if (_configured(GateConfig.adjustAppToken) && token.isNotEmpty) {
      try {
        Adjust.trackEvent(AdjustEvent(token));
      } catch (_) {}
    }
  }

  /// 外开进入 B 面时调用：AF + Adjust 各发一个自定义事件 `OpenBLanding`。
  /// 与 onEnterBSide 的 af_content_view 相互独立、可并存；仅在外部浏览器唤起成功后触发。
  /// AF 用事件名字符串（无需 token），Adjust 用编译期烧录的 event token。全程吞异常。
  Future<void> onOpenBLanding() async {
    if (_afReady && _af != null) {
      try {
        await _af!
            .logEvent('OpenBLanding', <String, dynamic>{})
            .timeout(_reportTimeout);
      } catch (_) {}
    }
    final token = GateConfig.adjustOpenBLandingToken;
    if (_configured(GateConfig.adjustAppToken) && token.isNotEmpty) {
      try {
        Adjust.trackEvent(AdjustEvent(token));
      } catch (_) {}
    }
  }

  /// 弹窗埋点：`popup_shown` / `popup_click`（对齐 goldenjoker 的 Ev.popupShown /
  /// Ev.popupClick）。
  ///
  /// **故意不是 Future，调用方不等它。** 埋点卡住绝不能让弹窗晚出现或让 CTA 点不动，
  /// 这正是上面 [_reportTimeout] 那段注释说的那类事故。
  /// 广告埋点：`ad_request` / `ad_impression` / `ad_reward`。
  ///
  /// 与 [logPopup] 同样是发射后不管 —— 广告位的展示路径对时延敏感
  /// （插屏要「立刻放或者不放」），埋点绝不能卡在它前面。
  void logAd(String event, {required String placement, required String source}) {
    if (!_afReady || _af == null) return;
    final Map<String, dynamic> params = <String, dynamic>{
      'placement': placement,
      'source': source,
    };
    unawaited(() async {
      try {
        await _af!.logEvent(event, params).timeout(_reportTimeout);
      } catch (_) {
        // 忽略：埋点失败不影响任何用户可见行为。
      }
    }());
  }

  void logPopup(String event, {required String popupId, String? trigger}) {
    if (!_afReady || _af == null) return;
    final Map<String, dynamic> params = <String, dynamic>{'popup': popupId};
    if (trigger != null) params['trigger'] = trigger;
    // 整个上报塞进一个自己吞异常的闭包里：调用方拿到的是一个永远不会抛、
    // 也不需要等的 Future。
    unawaited(() async {
      try {
        await _af!.logEvent(event, params).timeout(_reportTimeout);
      } catch (_) {
        // 忽略：埋点失败不影响任何用户可见行为。
      }
    }());
  }
}
