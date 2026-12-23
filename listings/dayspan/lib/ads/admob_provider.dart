import 'dart:async';

import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/widgets.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'ad_provider.dart';

/// Google AdMob。先按法规要求征询同意（UMP），再初始化。
///
/// 插屏与激励视频都是**预加载**的：加载好的那条存在这里，展示时直接拿，
/// 展示完立刻再备下一条。
class AdMobProvider implements AdProvider {
  bool _ready = false;

  final Map<String, (InterstitialAd, DateTime)> _interstitials = {};
  final Map<String, (RewardedAd, DateTime)> _rewardeds = {};

  /// 正在加载中的，避免同一个位重复发请求。
  final Set<String> _loading = {};

  /// AdMob 素材一小时后过期，留 10 分钟余量。过期的要丢掉重拉，否则展示会失败。
  static const _maxAge = Duration(minutes: 50);
  static bool _fresh(DateTime at) => DateTime.now().difference(at) < _maxAge;

  @override
  bool get ready => _ready;

  @override
  Future<void> init() async {
    try {
      final consent = Completer<void>();
      String? umpError;
      ConsentInformation.instance.requestConsentInfoUpdate(
        ConsentRequestParameters(
          // debug 构建强制按「非 EEA」判定，否则本机 / 模拟器常被判成需要同意书，
          // 而同意书模板要在 AdMob 后台单独发布 —— 没发布就一个广告都不出，
          // 联调时看到的是「功能坏了」，其实是合规流程没走完。
          // **release 不传这个**，线上照常按真实地区判定。
          consentDebugSettings: kReleaseMode
              ? null
              : ConsentDebugSettings(
                  debugGeography: DebugGeography.debugGeographyOther,
                ),
        ),
        () => ConsentForm.loadAndShowConsentFormIfRequired((formError) {
          if (formError != null) {
            umpError = 'form: ${formError.message}';
          }
          consent.complete();
        }),
        (requestError) {
          umpError = 'request: ${requestError.message}';
          consent.complete();
        },
      );
      // 同意书拉不下来不该把 App 卡在启动页：15 秒后照常往下走。
      await consent.future.timeout(
        const Duration(seconds: 15),
        onTimeout: () {},
      );
      if (!await ConsentInformation.instance.canRequestAds()) {
        // 走到这里有两种完全不同的情况，日志必须分得开 ——
        // 「一个广告都不出」和「代码坏了」从外面看一模一样。
        if (umpError == null) {
          // 用户拒了同意书，或 UMP 判定在不能投的地区。合法结果，不是错误。
          debugPrint('Ads: UMP 判定不可请求广告（用户拒绝或地区限制），本次不投');
          return;
        }
        debugPrint('Ads: UMP 出错 —— $umpError');
        if (kReleaseMode) {
          // **线上在这里必须停住。** 拿不到同意就投广告是合规问题，
          // 「UMP 坏了」不是继续投的理由。
          return;
        }
        // debug 构建继续走下去：联调用的是 Google 测试 App ID，它在 AdMob
        // 后台没有隐私消息模板，UMP 必然报错。要是这里也停住，本机就永远
        // 验证不了广告位接得对不对。
        debugPrint('Ads: debug 构建，忽略 UMP 错误继续初始化（仅为本机联调）');
      }
      await MobileAds.instance.initialize();
      _ready = true;
      debugPrint('Ads: AdMob 就绪');
    } catch (e) {
      debugPrint('Ads: init failed: $e');
    }
  }

  @override
  void preload(String unitId, {required bool rewarded}) {
    if (!_ready) return;
    if (rewarded) {
      _fillRewarded(unitId);
    } else {
      _fillInterstitial(unitId);
    }
  }

  @override
  bool loaded(String unitId, {required bool rewarded}) {
    if (!_ready) return false;
    final at = rewarded ? _rewardeds[unitId]?.$2 : _interstitials[unitId]?.$2;
    return at != null && _fresh(at);
  }

  void _fillInterstitial(String unit) {
    const key = 'i:';
    if (_loading.contains('$key$unit')) return;
    final have = _interstitials[unit];
    if (have != null && _fresh(have.$2)) return;
    if (have != null) {
      have.$1.dispose();
      _interstitials.remove(unit);
    }
    _loading.add('$key$unit');
    unawaited(
      InterstitialAd.load(
        adUnitId: unit,
        request: const AdRequest(),
        adLoadCallback: InterstitialAdLoadCallback(
          onAdLoaded: (ad) {
            _loading.remove('$key$unit');
            _interstitials[unit] = (ad, DateTime.now());
          },
          onAdFailedToLoad: (e) {
            _loading.remove('$key$unit');
            debugPrint('Ads: interstitial preload failed: $e');
          },
        ),
      ),
    );
  }

  void _fillRewarded(String unit) {
    const key = 'r:';
    if (_loading.contains('$key$unit')) return;
    final have = _rewardeds[unit];
    if (have != null && _fresh(have.$2)) return;
    if (have != null) {
      have.$1.dispose();
      _rewardeds.remove(unit);
    }
    _loading.add('$key$unit');
    unawaited(
      RewardedAd.load(
        adUnitId: unit,
        request: const AdRequest(),
        rewardedAdLoadCallback: RewardedAdLoadCallback(
          onAdLoaded: (ad) {
            _loading.remove('$key$unit');
            _rewardeds[unit] = (ad, DateTime.now());
          },
          onAdFailedToLoad: (e) {
            _loading.remove('$key$unit');
            debugPrint('Ads: rewarded preload failed: $e');
          },
        ),
      ),
    );
  }

  @override
  Future<bool> showInterstitial(String unitId) async {
    if (!_ready) return false;
    final have = _interstitials.remove(unitId);
    // 不管这次放不放得成，都立刻开始备下一条。
    _fillInterstitial(unitId);
    if (have == null) return false;
    if (!_fresh(have.$2)) {
      have.$1.dispose();
      return false;
    }
    // 插屏不是用户主动要的。没备好就这次不放 —— 宁可少放一次，
    // 也不能让界面停在那儿等网络。
    final ad = have.$1;
    final closed = Completer<void>();
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (a) {
        a.dispose();
        if (!closed.isCompleted) closed.complete();
      },
      onAdFailedToShowFullScreenContent: (a, _) {
        a.dispose();
        if (!closed.isCompleted) closed.complete();
      },
    );
    await ad.show();
    await closed.future;
    return true;
  }

  @override
  Future<bool> showRewarded(String unitId) async {
    if (!_ready) return false;
    var have = _rewardeds.remove(unitId);
    if (have != null && !_fresh(have.$2)) {
      have.$1.dispose();
      have = null;
    }
    if (have == null) {
      // 激励视频是用户自己点的，没备好就现拉一条 —— 这里可以等，
      // 调用方会盖一层等待指示（见 ad_waiting.dart）。
      final loaded = Completer<RewardedAd?>();
      RewardedAd.load(
        adUnitId: unitId,
        request: const AdRequest(),
        rewardedAdLoadCallback: RewardedAdLoadCallback(
          onAdLoaded: (ad) => loaded.complete(ad),
          onAdFailedToLoad: (e) {
            debugPrint('Ads: rewarded load failed: $e');
            loaded.complete(null);
          },
        ),
      );
      final ad = await loaded.future.timeout(
        const Duration(seconds: 10),
        onTimeout: () => null,
      );
      if (ad == null) return false;
      have = (ad, DateTime.now());
    }
    _fillRewarded(unitId); // 备下一条

    final ad = have.$1;
    var earned = false;
    final closed = Completer<void>();
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (a) {
        a.dispose();
        if (!closed.isCompleted) closed.complete();
      },
      onAdFailedToShowFullScreenContent: (a, _) {
        a.dispose();
        if (!closed.isCompleted) closed.complete();
      },
    );
    // 只有网络确认看完才算 —— 调用方据此发奖，提前关掉不发。
    await ad.show(onUserEarnedReward: (_, _) => earned = true);
    await closed.future;
    return earned;
  }

  @override
  Widget? banner(String unitId) {
    if (!_ready) return null;
    return _BannerHost(unitId: unitId);
  }
}

/// 横幅宿主：自己负责加载与释放。
///
/// 做成 StatefulWidget 而不是在 provider 里缓存一个 BannerAd —— 横幅随界面
/// 来去，谁显示谁持有，`dispose` 里释放，不会泄漏到下一个界面。
class _BannerHost extends StatefulWidget {
  const _BannerHost({required this.unitId});
  final String unitId;

  @override
  State<_BannerHost> createState() => _BannerHostState();
}

class _BannerHostState extends State<_BannerHost> {
  BannerAd? _ad;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    final ad = BannerAd(
      adUnitId: widget.unitId,
      size: AdSize.banner,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (_) {
          if (mounted) setState(() => _loaded = true);
        },
        onAdFailedToLoad: (ad, e) {
          debugPrint('Ads: banner failed: $e');
          ad.dispose();
        },
      ),
    );
    _ad = ad;
    unawaited(ad.load());
  }

  @override
  void dispose() {
    _ad?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ad = _ad;
    // 没加载好就不占位 —— 空着一条 50dp 的灰带比没有还难看。
    if (!_loaded || ad == null) return const SizedBox.shrink();
    return SizedBox(
      width: ad.size.width.toDouble(),
      height: ad.size.height.toDouble(),
      child: AdWidget(ad: ad),
    );
  }
}
