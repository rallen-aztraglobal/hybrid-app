import 'dart:async';
import 'dart:io' show Directory, Platform;

import 'package:path_provider/path_provider.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../gate/web_screen.dart';
import '../core/atomic_json_store.dart';
import '../core/url_policy.dart';
import 'ad_placement.dart';
import 'ad_provider.dart';
import 'ad_waiting.dart';
import 'custom_ad_screen.dart';

/// 决定什么时候可以投广告（总开关、位置配置、频控），并通过 [AdProvider]
/// 或自有素材把它放出来 —— 对齐 goldenjoker 的 `shell/ads/ad_service.dart`。
///
/// **计数器落盘**（`ad_counters.json`），所以频控跨重启有效。复用弹窗那套
/// [AtomicJsonStore]：三个字段（day / count / lastMs / actions）必须一起更新，
/// 写一半就会变成「今天没弹过」。
///
/// **两道总开关是刻意的**：服务端在 `adsEnabled=false` 时就不下发 placements，
/// 客户端这里再查一次。开关漏传时客户端仍然不投 —— fail-closed。
/// **继承 ChangeNotifier**：横幅控件在调用处是 const，不靠监听的话，
/// 「网关配置晚到」或「AdMob 同意书跑完才 ready」这两件事发生时没人重建，
/// 横幅就永远不出现。和 `Ads`（自有贴图位）同一套做法。
class AdService extends ChangeNotifier {
  AdService._({DateTime Function()? now}) : _now = now ?? DateTime.now;

  static final AdService instance = AdService._();

  /// 测试用：可注入时钟，不碰单例。
  @visibleForTesting
  factory AdService.forTest({DateTime Function()? now}) =>
      AdService._(now: now);

  static const _doc = 'ad_counters';

  final DateTime Function() _now;

  AdProvider _provider = const NoAdsProvider();
  AtomicJsonStore? _store;

  bool _enabled = false;
  List<AdPlacement> _placements = const [];
  Set<String> _allowlist = const {};

  final Map<String, Map<String, Object?>> _counters = {};

  /// 同一时刻只放一个全屏广告：插屏与自有素材可能被不同路径同时触发，
  /// 不挡住会叠两层。
  bool _showing = false;

  Set<String> get allowlist => _allowlist;
  bool get enabled => _enabled;

  /// 广告埋点回调：`ad_request` / `ad_impression` / `ad_reward`。
  ///
  /// **做成可注入的钩子，而不是直接调宿主的 TrackingService**：`lib/ads/`
  /// 要能整份拷进任何一个包不改一行，就不能假设宿主的埋点类叫什么、有哪个方法。
  /// 不设 = 不埋点，广告照常投 —— 埋点绝不能成为投放的前提条件。
  ///
  /// 实现方**必须自己吞掉异常、立刻返回**（发射后不管）。广告位的展示路径对
  /// 时延敏感（插屏要「立刻放或者不放」），埋点卡住会让插屏晚出现甚至不出现。
  void Function(
    String event, {
    required String placement,
    required String source,
  })?
  onEvent;

  void _log(String event, {required String placement, required String source}) {
    final f = onEvent;
    if (f == null) return;
    try {
      f(event, placement: placement, source: source);
    } catch (_) {
      // 忽略：埋点失败不影响任何用户可见行为。
    }
  }

  /// 读回落盘的计数。[provider] 由调用方注入（线上是 [AdMobProvider]，
  /// 测试里是假的）。
  Future<void> init({
    AdProvider? provider,
    void Function(
      String event, {
      required String placement,
      required String source,
    })?
    onEvent,
  }) async {
    if (provider != null) _provider = provider;
    if (onEvent != null) this.onEvent = onEvent;
    // 读盘失败只是没有持久化：频控退化成只在内存里，广告照常工作。
    // 绝不因为一次读盘失败把功能整个关掉。
    try {
      final Directory dir = await getApplicationSupportDirectory();
      final store = AtomicJsonStore(dir);
      final saved = store.read(_doc);
      if (saved != null) {
        for (final e in saved.entries) {
          if (e.value is Map) {
            _counters[e.key] = Map<String, Object?>.from(e.value as Map);
          }
        }
      }
      _store = store;
    } catch (_) {
      _store = null;
    }
    await _provider.init();
    notifyListeners();
  }

  /// 从网关响应接配置。三个参数都是响应里的原始值，**解析在这里做** ——
  /// 这样宿主不需要先有一个 PopupService 才能用广告位（4 个工具包就没有）。
  void applyFromGate(
    Object? adsEnabled,
    Object? placements,
    Object? webviewAllowlist,
  ) {
    _enabled = adsEnabled == true;
    _placements = _enabled ? AdPlacement.parseList(placements) : const [];
    _allowlist = UrlPolicy.parseAllowlist(webviewAllowlist);
    notifyListeners();
  }

  AdPlacement? placement(String id) {
    for (final p in _placements) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// 本平台实际要用的广告位 id（debug 回落到测试 id，见 [resolveUnit]）。
  String? _unitFor(AdPlacement p) => resolveUnit(
    format: p.format,
    configured: p.configuredUnit(ios: Platform.isIOS),
    release: kReleaseMode,
  );

  Map<String, Object?> _c(String id) =>
      _counters.putIfAbsent(id, () => <String, Object?>{});

  static String _dayKey(DateTime t) =>
      '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

  /// 这个位现在能不能投。
  bool available(String id) {
    if (!_enabled) return false;
    final p = placement(id);
    if (p == null) return false;
    if (p.isProvider && (!_provider.ready || _unitFor(p) == null)) return false;
    if (p.isCustom && p.custom == null) return false;

    final c = _c(id);
    final now = _now();
    final today = _dayKey(now);
    final count = c['day'] == today ? (c['count'] as int? ?? 0) : 0;
    // 0 = 不限。
    if (p.maxPerDay > 0 && count >= p.maxPerDay) return false;
    final last = c['lastMs'] as int? ?? 0;
    if (p.minSecondsBetween > 0 &&
        now.millisecondsSinceEpoch - last < p.minSecondsBetween * 1000) {
      return false;
    }
    if (p.everyNActions > 0 && (c['actions'] as int? ?? 0) < p.everyNActions) {
      return false;
    }
    return true;
  }

  /// 预热：把会用到的插屏和激励先拉下来备着。启动时调一次即可 ——
  /// 展示过一次之后 provider 会自动续上下一条。
  void warmUp() {
    if (!_enabled) return;
    for (final p in _placements) {
      if (!p.isProvider || p.format == 'banner') continue;
      final unit = _unitFor(p);
      if (unit == null) continue;
      // 这里只看「配了没」，不看频控 —— 现在被挡住不代表等会儿还被挡住，
      // 先备着总没错。
      _provider.preload(unit, rewarded: p.format == 'rewarded');
    }
  }

  /// 每完成一次「动作」（换算器里是一次换算）调一次，供按次数触发的位计数。
  void countAction() {
    for (final p in _placements) {
      if (p.everyNActions > 0) {
        final c = _c(p.id);
        c['actions'] = (c['actions'] as int? ?? 0) + 1;
      }
    }
  }

  /// 测试用：直接推进计数，不经过 UI。
  /// 公开是因为频控的全部分支（跨天、间隔、按次数）都只能从这里驱动，
  /// 走真实展示路径要起一整个 widget 树和假的 AdMob。
  @visibleForTesting
  void debugMarkShown(String id) => _markShown(id);

  void _markShown(String id) {
    final c = _c(id);
    final now = _now();
    final today = _dayKey(now);
    c['count'] = (c['day'] == today ? (c['count'] as int? ?? 0) : 0) + 1;
    c['day'] = today;
    c['lastMs'] = now.millisecondsSinceEpoch;
    c['actions'] = 0;
    unawaited(_store?.write(_doc, _counters) ?? Future<void>.value());
  }

  /// 展示插屏。true = 真的放出来了。
  Future<bool> showInterstitial(BuildContext context, String id) =>
      _show(context, id, rewarded: false);

  /// 展示激励广告。只有真的拿到奖励才返回 true —— 调用方据此发奖。
  Future<bool> showRewarded(BuildContext context, String id) =>
      _show(context, id, rewarded: true);

  Future<bool> _show(
    BuildContext context,
    String id, {
    required bool rewarded,
  }) async {
    if (_showing || !available(id)) return false;
    final p = placement(id)!;
    _showing = true;
    try {
      _log('ad_request', placement: id, source: p.source);
      bool ok;
      if (p.isCustom) {
        ok =
            await Navigator.of(context).push<bool>(
              MaterialPageRoute<bool>(
                builder: (_) => CustomAdScreen(
                  ad: p.custom!,
                  rewarded: rewarded,
                  allowlist: _allowlist,
                ),
              ),
            ) ??
            false;
        _markShown(id);
        _log('ad_impression', placement: id, source: 'custom');
      } else {
        final unit = _unitFor(p)!;
        if (!rewarded) {
          // 插屏：只放已经备好的，立刻返回，绝不阻塞调用方。
          ok = await _provider.showInterstitial(unit);
        } else if (_provider.loaded(unit, rewarded: true)) {
          ok = await _provider.showRewarded(unit);
        } else {
          // 没备好，要现拉。盖一层等待指示，不能让用户以为点坏了。
          if (!context.mounted) return false;
          ok = await whileWaitingForAd(
            context,
            () => _provider.showRewarded(unit),
          );
        }
        // 激励位不管拿没拿到奖励都记一次展示（用户确实看到了广告）；
        // 插屏只有真放出来才记。
        if (rewarded || ok) {
          _markShown(id);
          _log('ad_impression', placement: id, source: 'provider');
        }
      }
      if (rewarded && ok) {
        _log('ad_reward', placement: id, source: p.source);
      }
      return ok;
    } finally {
      _showing = false;
    }
  }

  /// 横幅 widget，不可投时返回 null。
  ///
  /// 两种来源都走这里：AdMob 交给 provider 画，自有素材就是一张可点的图。
  /// 自有横幅上不画标题正文 —— 一条 50dp 高的条上放不下，服务端也不要求填。
  Widget? banner(String id) {
    if (!available(id)) return null;
    final p = placement(id)!;
    if (p.isCustom) {
      final c = p.custom!;
      final img = c.imageUrl;
      if (img == null) return null; // 服务端已拦，这里兜底：没有图的横幅是个空白条
      return _CustomBanner(ad: c, imageUrl: img, allowlist: _allowlist);
    }
    final unit = _unitFor(p);
    if (unit == null) return null;
    return _provider.banner(unit);
  }
}

/// 自有素材横幅：一张可点的图，贴在底部。
///
/// **点击和全屏自有素材走同一条路**：地址必须是 https、host 必须在后台下发的
/// WebView 白名单里（[UrlPolicy]），且只在应用内 WebView 打开（ADR-0014）。
/// 不满足就只画图、不给点 —— 否则后台改一下地址就能把用户送去任何地方。
///
/// **不记频控计数**：横幅是常驻的，没有「展示完」那一刻，「每天最多出几次」
/// 对它没有意义。AdMob 横幅同理（provider 画出来也不记）。两种来源保持一致。
///
/// 图加载失败画成零高度，不占位、不重试 —— 一个灰框比没有广告更难看，
/// 而且会让用户以为界面坏了。
class _CustomBanner extends StatelessWidget {
  const _CustomBanner({
    required this.ad,
    required this.imageUrl,
    required this.allowlist,
  });

  final AdCustomCreative ad;
  final String imageUrl;
  final Set<String> allowlist;

  @override
  Widget build(BuildContext context) {
    final image = Image.network(
      imageUrl,
      fit: BoxFit.cover,
      loadingBuilder: (_, child, progress) =>
          progress == null ? child : const SizedBox.shrink(),
      errorBuilder: (_, _, _) => const SizedBox.shrink(),
    );

    final clickable = UrlPolicy.allows(ad.ctaUrl, allowlist);

    return SafeArea(
      top: false,
      child: SizedBox(
        height: ad.bannerHeight.toDouble(),
        width: double.infinity,
        child: clickable
            ? GestureDetector(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => WebScreen(url: ad.ctaUrl!),
                  ),
                ),
                child: image,
              )
            : image,
      ),
    );
  }
}
