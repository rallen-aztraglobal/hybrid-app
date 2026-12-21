/// 广告位配置 —— **所有上架包共用的唯一一套**，对齐 goldenjoker 的
/// `lib/shell/config/remote_config.dart`，由网关响应下发（服务端见
/// `server/internal/service/listing_placements.go`）。
///
/// 一个位，一个开关，一个来源：`source` 是 provider 就走广告网络（AdMob），
/// 是 custom 就展示后台传的素材。运营在 Console 改一下即生效，不用发版。
///
/// **这个文件是模板，新包整份复制过去不用改**。要接广告的包只做两件事：
/// 把 `lib/ads/` 整个目录拷过去，然后在自己的界面上接三个触发点
/// （横幅挂 bottomNavigationBar、周期插屏在一次「动作」之后、退出插屏在
/// 根路由的 PopScope 里）。位置 id 一个字都不要改 —— 后台认的就是这几个串。
///
/// **解析口径**：任何一条配置缺字段或形状不对，就丢掉**这一条**，不是整份配置。
/// 一个位配错不该把其它位一起带下水。
library;

/// 客户端认识的广告位 id。服务端用同一份清单校验，两边对不上时服务端会拒绝保存。
///
/// 五个位一一对应 goldenjoker 的五个点，但名字取的是通用词，不照抄
/// `interstitial_game_exit` / `rewarded_rescue` 那套老虎机词汇 —— 那些词出现在
/// 一个单位换算器的流量里，抓包的人一眼就能看出这包不是它表面的样子。
abstract final class AdPlacements {
  /// 主界面底部横幅。
  static const homeBanner = 'home_banner';

  /// 每 N 次动作（换算器里是一次换算，游戏里是一局）出一次的插屏。
  static const interstitialPeriodic = 'interstitial_periodic';

  /// 按返回退出 App 时的插屏。
  static const interstitialExit = 'interstitial_exit';

  /// 激励位：看完广告换一次「继续」（复活、开新局、补一次机会）。
  /// **只有游戏类的包能配** —— 工具包没有可发的奖励，服务端会拒绝保存，
  /// 下发时也会再滤一遍。
  static const rewardedContinue = 'rewarded_continue';
}

/// 自有素材位的内容。
///
/// 插屏/激励位上是全屏卡片（标题正文 + 倒计时跳过）；横幅位上只用 [imageUrl]
/// 和 [ctaUrl]，按 [bannerHeight] 贴在底部 —— 一条 50dp 高的横幅上画不下文字。
class AdCustomCreative {
  const AdCustomCreative({
    required this.title,
    required this.body,
    this.imageUrl,
    this.ctaLabel,
    this.ctaUrl,
    this.skipAfterSeconds = 5,
    this.bannerHeight = 50,
  });

  final String title;
  final String body;
  final String? imageUrl;
  final String? ctaLabel;
  final String? ctaUrl;
  final int skipAfterSeconds;

  /// 横幅位的逻辑像素高度。服务端不给就用 50（AdMob 标准横幅）。
  final int bannerHeight;

  /// [banner] 为 true 时按横幅口径解析：不要求标题正文，但图片必填 ——
  /// 没有图的横幅是个空白条，占着位置什么都不显示。
  static AdCustomCreative? parse(Object? raw, {bool banner = false}) {
    if (raw is! Map) return null;

    // 图片与落地地址只收 https：客户端拒 http，走明文得给整个 App 开 cleartext。
    String? https(Object? v) {
      if (v is! String || v.isEmpty) return null;
      final u = Uri.tryParse(v);
      if (u == null || u.scheme != 'https' || u.host.isEmpty) return null;
      return v;
    }

    final title = raw['title'];
    final body = raw['body'];
    final image = https(raw['imageUrl']);
    if (banner) {
      if (image == null) return null;
    } else {
      if (title is! String || title.isEmpty) return null;
      if (body is! String || body.isEmpty) return null;
    }

    final ctaUrl = https(raw['ctaUrl']);
    final ctaLabelRaw = raw['ctaLabel'];
    // 有文案没地址的按钮是个点不动的按钮，宁可不画。
    final ctaLabel =
        (ctaUrl != null && ctaLabelRaw is String && ctaLabelRaw.isNotEmpty)
        ? ctaLabelRaw
        : null;

    var skip = raw['skipAfterSeconds'];
    final skipSeconds = (skip is int && skip > 0 && skip <= 30) ? skip : 5;

    final h = raw['bannerHeight'];
    final bannerHeight = (h is int && h >= 24 && h <= 320) ? h : 50;

    return AdCustomCreative(
      title: title is String ? title : '',
      body: body is String ? body : '',
      imageUrl: image,
      ctaLabel: ctaLabel,
      ctaUrl: ctaUrl,
      skipAfterSeconds: skipSeconds,
      bannerHeight: bannerHeight,
    );
  }
}

/// 一个广告位。
class AdPlacement {
  const AdPlacement({
    required this.id,
    required this.format,
    required this.source,
    this.unitIdAndroid,
    this.unitIdIos,
    this.custom,
    this.everyNActions = 0,
    this.minSecondsBetween = 0,
    this.maxPerDay = 0,
  });

  final String id;

  /// banner / interstitial / rewarded，由服务端按 id 回填。
  final String format;

  /// provider（广告网络）或 custom（自有素材）。
  final String source;

  final String? unitIdAndroid;
  final String? unitIdIos;
  final AdCustomCreative? custom;

  /// 0 = 不限 / 不按次数触发。
  final int everyNActions;
  final int minSecondsBetween;
  final int maxPerDay;

  bool get isProvider => source == 'provider';
  bool get isCustom => source == 'custom';

  /// 本平台配置的广告位 id，没配返回 null（调用方会回落到测试 id）。
  String? configuredUnit({required bool ios}) {
    final v = ios ? unitIdIos : unitIdAndroid;
    return (v != null && v.isNotEmpty) ? v : null;
  }

  static const _formats = {'banner', 'interstitial', 'rewarded'};

  static AdPlacement? parse(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final source = raw['source'];
    if (id is! String || id.isEmpty) return null;
    if (source != 'provider' && source != 'custom') return null;

    // format 由服务端回填。缺了就按 id 兜一下 —— 老服务端还没回填时不至于整条丢掉。
    final Object? rawFormat = raw['format'];
    final String format;
    if (rawFormat is String && _formats.contains(rawFormat)) {
      format = rawFormat;
    } else {
      format = switch (id) {
        AdPlacements.homeBanner => 'banner',
        AdPlacements.interstitialExit ||
        AdPlacements.interstitialPeriodic => 'interstitial',
        AdPlacements.rewardedContinue => 'rewarded',
        _ => '',
      };
      // 不认识的 id：服务端会拒绝保存，真到了这里就是版本错位，丢掉这一条。
      if (format.isEmpty) return null;
    }

    final custom = AdCustomCreative.parse(
      raw['custom'],
      banner: format == 'banner',
    );
    // 自有素材位没有素材就是个空位，丢掉。
    if (source == 'custom' && custom == null) return null;

    int cap(Object? v, int hi) => (v is int && v > 0 && v <= hi) ? v : 0;
    String? str(Object? v) => (v is String && v.isNotEmpty) ? v : null;

    return AdPlacement(
      id: id,
      format: format,
      source: source,
      unitIdAndroid: str(raw['unitIdAndroid']),
      unitIdIos: str(raw['unitIdIos']),
      custom: custom,
      everyNActions: cap(raw['everyNActions'], 100),
      minSecondsBetween: cap(raw['minSecondsBetween'], 86400),
      maxPerDay: cap(raw['maxPerDay'], 100),
    );
  }

  /// 从网关响应的 `placements` 数组解析，坏的条目逐条丢弃。
  /// 同一个 id 出现多次只留第一条 —— 频控是按 id 记的，重复会互相挤掉。
  static List<AdPlacement> parseList(Object? raw) {
    if (raw is! List) return const [];
    final out = <AdPlacement>[];
    final seen = <String>{};
    for (final item in raw) {
      final p = parse(item);
      if (p == null || !seen.add(p.id)) continue;
      out.add(p);
    }
    return out;
  }
}
