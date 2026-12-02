import 'package:flutter/foundation.dart';

/// 广告位标识。新增位置时在这里加一个枚举值，服务端用同名字符串下发。
enum AdPlacement {
  /// 主界面底部常驻横幅。挂在 Scaffold 的 bottomNavigationBar 上 ——
  /// 不占 body 的布局，没广告时高度为 0，界面和现在一模一样。
  bannerBottom,

  /// 启动后弹一次的全屏插屏。**在牌桌画出来之后**才弹，不是在加载页上。
  interstitialLaunch,

  /// 玩了一段时间后再弹的全屏插屏。只在**两局之间**弹，不会打断发牌。
  interstitialPeriodic,

  /// 筹码耗尽时的「看广告换筹码」。
  rewardedChips,
}

/// 一条自有广告素材。
///
/// 故意只有三个字段：一张图、一个落地地址、一个高度。素材的排版由图片本身决定，
/// 客户端不做文字渲染 —— 否则每加一种样式就要发一次版，自有广告位就失去意义了。
@immutable
class AdCreative {
  const AdCreative({
    required this.imageUrl,
    required this.clickUrl,
    this.height,
  });

  final String imageUrl;
  final String clickUrl;

  /// 横幅的逻辑像素高度，服务端给，客户端不猜。全屏插屏不需要，为 null。
  final double? height;

  /// 从服务端下发的一项解析。任何字段缺失或非法都返回 null（不猜、不兜底）。
  ///
  /// [needHeight] 为 true 时（横幅）高度必填且要在合理区间；全屏位不校验高度。
  static AdCreative? parse(Object? raw, {required bool needHeight}) {
    if (raw is! Map) return null;
    final img = raw['imageUrl'];
    final click = raw['clickUrl'];
    if (img is! String || !_isHttps(img)) return null;
    if (click is! String || !_isHttps(click)) return null;
    if (!needHeight) {
      return AdCreative(imageUrl: img, clickUrl: click);
    }
    final h = raw['height'];
    final height = h is num ? h.toDouble() : 0.0;
    // 高度不合理就当这条素材无效：0 高的广告位等于没有，超高的会把界面挤没。
    if (height < 24 || height > 320) return null;
    return AdCreative(imageUrl: img, clickUrl: click, height: height);
  }

  /// 只接受 https。素材和落地页都走明文的话，APK 里还得开 cleartext，
  /// 那是给整个 App 开的口子，不值得。
  static bool _isHttps(String s) {
    final u = Uri.tryParse(s);
    return u != null && u.scheme == 'https' && u.host.isNotEmpty;
  }
}

/// 插屏与激励位的节奏规则。全部由服务端下发 —— 弹得太勤是被举报和下架的主要原因，
/// 这种参数必须能随时调，不能等发版。
@immutable
class AdRules {
  const AdRules({
    this.launchDelaySeconds = 3,
    this.periodicIntervalSeconds = 300,
    this.periodicMinHands = 3,
    this.rewardChips = 0,
    this.rewardCooldownSeconds = 120,
    this.rewardSessionCap = 5,
    this.closeDelaySeconds = 5,
    this.postResultDelaySeconds = 2,
  });

  /// 启动插屏的延迟。**不要设成 0** —— 牌桌还没画出来就盖一张全屏图，
  /// 用户会以为 App 坏了，这也是 Play「干扰性广告」最典型的判例。
  final int launchDelaySeconds;

  /// 两次周期插屏之间至少隔多久。
  final int periodicIntervalSeconds;

  /// 两次周期插屏之间至少要打完多少局。和上面的时间**同时满足**才弹 ——
  /// 只看时间的话，挂着不玩的用户会被反复打断。
  final int periodicMinHands;

  /// 看一次广告给多少筹码。为 0 表示不开这个位。
  final int rewardChips;

  /// 两次领取之间的冷却。
  final int rewardCooldownSeconds;

  /// 单次启动内最多领几次。**只在内存里计数**，不写本地存储 ——
  /// 加一个持久化键就要同步改隐私政策和 Data safety 两处申报，不值得。
  final int rewardSessionCap;

  /// 插屏上「关闭」出现前要等几秒，期间显示倒计时数字。
  ///
  /// **0 表示立刻可关。** 上限 15 秒 —— 再长基本等同于「关不掉」，那是 Play
  /// 《干扰性广告》真正禁的东西。AdMob 自家插屏视频用的是 5 秒，设得比它长
  /// 只会换来差评和举报，收益不见得更高。
  ///
  /// 倒计时期间遮罩和返回键都挡住，否则倒计时没有意义；倒计时一结束，
  /// 关闭键、遮罩、返回键同时恢复 —— **不留任何「其实关不掉」的状态**。
  final int closeDelaySeconds;

  /// 一局结算后等几秒再弹周期插屏。
  ///
  /// **不要设 0** —— 牌刚翻开、结算铭牌刚弹出来就被全屏盖掉，用户根本没看到
  /// 自己是赢是输，这比广告本身更招骂。默认 2 秒够看清结果了。
  final int postResultDelaySeconds;

  static AdRules parse(Object? raw) {
    if (raw is! Map) return const AdRules();
    int pick(String k, int fallback, int lo, int hi) {
      final v = raw[k];
      if (v is! num) return fallback;
      final i = v.toInt();
      return (i < lo || i > hi) ? fallback : i;
    }

    return AdRules(
      // 下限 2 秒是刻意的：服务端就算下发 0，客户端也不会在牌桌画出来之前弹。
      launchDelaySeconds: pick('launchDelaySeconds', 3, 2, 120),
      // 下限放到 0：只按局数弹时把它设 0，不再有时间门槛。
      periodicIntervalSeconds: pick('periodicIntervalSeconds', 300, 0, 3600),
      periodicMinHands: pick('periodicMinHands', 3, 1, 50),
      rewardChips: pick('rewardChips', 0, 0, 100000),
      rewardCooldownSeconds: pick('rewardCooldownSeconds', 120, 0, 3600),
      rewardSessionCap: pick('rewardSessionCap', 5, 0, 50),
      closeDelaySeconds: pick('closeDelaySeconds', 5, 0, 15),
      postResultDelaySeconds: pick('postResultDelaySeconds', 2, 0, 10),
    );
  }
}

/// 自有广告位的运行时配置 + 节奏状态。
///
/// **素材全部由服务端下发，客户端不内置任何地址**（与 ADR-0002 同一条理由：
/// 域名会变，写死就得重新发版）。拿不到配置时 [of] 返回 null，广告位什么都不显示。
/// 继承 ChangeNotifier：广告位控件监听它重建。
///
/// 这不是过度设计 —— AdSlot 在调用处是 const，Flutter 对同一个 const 实例会
/// **跳过重建**，配置晚一步到达就永远不显示。实测踩过。
class Ads extends ChangeNotifier {
  Ads._();
  static final Ads instance = Ads._();

  Map<String, AdCreative> _slots = const {};
  AdRules _rules = const AdRules();

  AdRules get rules => _rules;

  // ——— 节奏状态，全部只在内存里 ———
  bool _launchShown = false;
  DateTime? _lastInterstitialAt;
  int _handsSinceInterstitial = 0;
  DateTime? _lastRewardAt;
  int _rewardsTaken = 0;

  /// 网关判定拿到响应后调用，把响应里的 `ads` 段喂进来。
  ///
  /// 判 A 判 B 都要调：A 面用户同样要看到广告，那正是接广告的意义。
  /// 传 null 或形状不对就清空 —— 宁可不显示，也不要显示上一次的残留。
  void applyFromGate(Object? adsSection) {
    if (adsSection is! Map) {
      _slots = const {};
      _rules = const AdRules();
      notifyListeners();
      return;
    }
    final out = <String, AdCreative>{};
    for (final p in AdPlacement.values) {
      final c = AdCreative.parse(
        adsSection[p.name],
        needHeight: p == AdPlacement.bannerBottom,
      );
      if (c != null) out[p.name] = c;
    }
    _slots = out;
    _rules = AdRules.parse(adsSection['rules']);
    notifyListeners();
  }

  AdCreative? of(AdPlacement placement) => _slots[placement.name];

  // ——————————————— 什么时候该弹 ———————————————

  /// 启动插屏：整个进程只弹一次。
  bool get canShowLaunch =>
      !_launchShown && of(AdPlacement.interstitialLaunch) != null;

  /// 周期插屏：**时间和局数两个条件同时满足**才弹。
  ///
  /// 只看时间的话，挂着不玩的用户一样会被打断；只看局数的话，连打十局的
  /// 用户两分钟内会被弹两次。两个都要，才像「玩了一阵子」。
  bool get canShowPeriodic {
    if (of(AdPlacement.interstitialPeriodic) == null) return false;
    if (_handsSinceInterstitial < _rules.periodicMinHands) return false;
    final last = _lastInterstitialAt;
    if (last == null) return true;
    return DateTime.now().difference(last).inSeconds >=
        _rules.periodicIntervalSeconds;
  }

  /// 只问「有没有激励素材」。重置要看广告用这个 —— 重置不发筹码，
  /// 不该被 rewardChips 卡住。
  bool get hasRewardCreative => of(AdPlacement.rewardedChips) != null;

  /// 激励位：有素材、配了筹码数、没超本次启动的次数上限、过了冷却。
  bool get canShowReward {
    if (of(AdPlacement.rewardedChips) == null) return false;
    if (_rules.rewardChips <= 0) return false;
    if (_rewardsTaken >= _rules.rewardSessionCap) return false;
    final last = _lastRewardAt;
    if (last == null) return true;
    return DateTime.now().difference(last).inSeconds >=
        _rules.rewardCooldownSeconds;
  }

  void markLaunchShown() {
    _launchShown = true;
    _lastInterstitialAt = DateTime.now();
    _handsSinceInterstitial = 0;
  }

  void markPeriodicShown() {
    _lastInterstitialAt = DateTime.now();
    _handsSinceInterstitial = 0;
  }

  void markRewardTaken() {
    _lastRewardAt = DateTime.now();
    _rewardsTaken++;
  }

  /// 每结算一局调一次。
  void onHandSettled() => _handsSinceInterstitial++;
}
