import 'dart:io' show Platform;

import 'package:flutter/widgets.dart';

/// 广告网络的接口与回落规则 —— 照搬 goldenjoker 的 `shell/ads/ad_provider.dart`。
///
/// **这个文件不 import 任何广告 SDK**，AdMob 的实现单独放在 `admob_provider.dart`。
/// 分开是为了让「不接 AdMob 的包」（赌场题材的 baccaratroad）能照搬整个
/// `lib/ads/` 目录、只少拷 `admob_provider.dart` 一个文件，不装
/// `google_mobile_ads` 也能编译 —— 它的每个位都用自有素材（source: custom）。
///
/// **和它的一处差别，故意的**：goldenjoker 的 `AdService.available()` 要求
/// 配置里的 unit id 非空，而它的 mock 配置里那几个位全是空的 —— 结果那套管线
/// 在任何构建下都不会出广告。本包把「取 unit id」的回落规则收进 [resolveUnit]：
/// debug/profile 一律用 Google 的公开测试 id，release 用 Console 配的值。
/// 这样**真 id 还没拿到就能把整条链路验通**，拿到后在 Console 填进去即生效。
///
/// release 下没配 id 就返回 null、那个位不投 —— 绝不拿测试 id 去服务真实用户，
/// 那是白占一个广告位、一分钱不赚。
abstract interface class AdProvider {
  bool get ready;
  Future<void> init();

  /// 展示插屏，true = 真的放出来了。
  Future<bool> showInterstitial(String unitId);

  /// 展示激励视频，只有网络确认「看完了」才返回 true。
  Future<bool> showRewarded(String unitId);

  /// 横幅 widget，没有可用的就返回 null。
  Widget? banner(String unitId);

  /// 预先拉一条备着，好让之后的展示是瞬时的。重复调用安全。
  ///
  /// 不预加载的后果：到该展示那一刻才发请求，一次网络往返动辄几秒，
  /// 这段时间调用方只能干等 —— 用户看到的就是「点了没反应」。
  void preload(String unitId, {required bool rewarded});

  /// 是否已经备好一条可以零等待展示的广告。
  bool loaded(String unitId, {required bool rewarded});
}

/// Google 的公开测试广告位 id。debug / profile 构建一律用这些，
/// 保证开发期永远不会请求到真实广告（那会污染账号数据，也可能被判无效流量）。
String? testUnitFor(String format) => switch ((format, Platform.isIOS)) {
  ('banner', false) => 'ca-app-pub-3940256099942544/6300978111',
  ('banner', true) => 'ca-app-pub-3940256099942544/2934735716',
  ('interstitial', false) => 'ca-app-pub-3940256099942544/1033173712',
  ('interstitial', true) => 'ca-app-pub-3940256099942544/4411468910',
  ('rewarded', false) => 'ca-app-pub-3940256099942544/5224354917',
  ('rewarded', true) => 'ca-app-pub-3940256099942544/1712485313',
  _ => null,
};

/// 解析实际要用的广告位 id。[configured] 是 Console 配的值（可空）。
///
/// release：用配的，没配就 null（不投）。
/// debug / profile：一律测试 id，无视配的值。
String? resolveUnit({
  required String format,
  required String? configured,
  required bool release,
}) {
  if (release) {
    return (configured != null && configured.isNotEmpty) ? configured : null;
  }
  return testUnitFor(format);
}

/// 不投广告时用的空实现。
class NoAdsProvider implements AdProvider {
  const NoAdsProvider();

  @override
  bool get ready => false;
  @override
  Future<void> init() async {}
  @override
  Future<bool> showInterstitial(String unitId) async => false;
  @override
  Future<bool> showRewarded(String unitId) async => false;
  @override
  Widget? banner(String unitId) => null;
  @override
  void preload(String unitId, {required bool rewarded}) {}
  @override
  bool loaded(String unitId, {required bool rewarded}) => false;
}
