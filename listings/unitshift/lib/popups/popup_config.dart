import 'package:flutter/foundation.dart';

import '../core/url_policy.dart';

/// 弹窗点位。四个，**与 goldenjoker 一一对应**，只是换成这个工具里真实存在的时刻：
///
/// | goldenjoker      | unitshift        | 什么时候 |
/// | ---------------- | ---------------- | --- |
/// | `app_open`       | `app_open`       | 网关判定完成、工具本体刚挂上 |
/// | `home`           | `home`           | 回到工具首页：启动时首页画出来之后，以及**内开的落地页返回时** |
/// | `after_win`      | `after_convert`  | 用户完成一次换算 |
/// | `free_spins_end` | `resume`         | 从后台切回前台 |
///
/// 没有照抄 `after_win` / `free_spins_end` 这两个名字，是因为这个包里不存在
/// 「赢」和「免费旋转」—— 一个单位换算器的响应里出现老虎机字段，抓包的人一眼就看出
/// 这不是它自称的那个 App。机制一模一样，名字按本包的实际说。
abstract final class PopupTrigger {
  static const String appOpen = 'app_open';
  static const String home = 'home';
  static const String afterConvert = 'after_convert';
  static const String resume = 'resume';

  static const Set<String> all = <String>{appOpen, home, afterConvert, resume};
}

/// 一条弹窗配置（服务端 `popups[]` 下发的一项，或客户端为判 B 合成的那一条）。
@immutable
class PopupConfig {
  const PopupConfig({
    required this.id,
    required this.enabled,
    required this.trigger,
    required this.title,
    required this.body,
    this.imageUrl,
    this.ctaLabel,
    this.ctaUrl,
    this.maxPerDay = 1,
    this.minSecondsBetween = 0,
    this.openMode = 'internal',
  });

  /// 频次计数的键，也是上报事件里的 `popup` 字段。服务端保证唯一。
  final String id;
  final bool enabled;

  /// [PopupTrigger] 之一。
  final String trigger;
  final String title;
  final String body;

  /// 配图，只认 https（和自有广告素材同一条理由：走明文就得给整个 App 开 cleartext）。
  final String? imageUrl;

  /// 行动按钮的文案。为空就只有一个「关闭」—— 这是合法配置，用来发纯公告。
  final String? ctaLabel;

  /// 点 CTA 要去的地址。**必须过 [UrlPolicy] 白名单**，过不了就不显示按钮
  /// （对齐 goldenjoker：不是「按钮点了没反应」，是根本不给按钮）。
  final String? ctaUrl;

  /// 一天最多弹几次。**0 = 不限**。
  final int maxPerDay;

  /// 两次之间至少隔多少秒。
  final int minSecondsBetween;

  /// CTA 的打开方式：`internal`=应用内 WebView / `external`=外部浏览器。
  /// 默认内开（与 goldenjoker 一致）。判 B 那条由网关的 `openMode` 决定。
  final String openMode;

  bool get isExternal => openMode == 'external';

  /// 解析服务端下发的一项。**缺字段、trigger 不认识，整条丢掉**（不猜、不兜底）。
  static PopupConfig? parse(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final trigger = raw['trigger'];
    final title = raw['title'];
    final body = raw['body'];
    if (id is! String || id.isEmpty) return null;
    if (trigger is! String || !PopupTrigger.all.contains(trigger)) return null;
    if (title is! String || body is! String) return null;

    String? https(Object? v) {
      if (v is! String || v.isEmpty) return null;
      final u = Uri.tryParse(v);
      return (u != null && u.scheme == 'https' && u.host.isNotEmpty) ? v : null;
    }

    final cap = raw['frequencyCap'];
    int n(String k, int fallback, int lo, int hi) {
      if (cap is! Map) return fallback;
      final v = cap[k];
      if (v is! num) return fallback;
      final i = v.toInt();
      return (i < lo || i > hi) ? fallback : i;
    }

    final label = raw['ctaLabel'];
    return PopupConfig(
      id: id,
      // 没写 enabled 就是没开。每条独立开关，关一条不影响别的。
      enabled: raw['enabled'] == true,
      trigger: trigger,
      title: title,
      body: body,
      imageUrl: https(raw['imageUrl']),
      ctaLabel: (label is String && label.isNotEmpty) ? label : null,
      ctaUrl: https(raw['ctaUrl']),
      maxPerDay: n('maxPerDay', 1, 0, 50),
      minSecondsBetween: n('minSecondsBetween', 0, 0, 86400),
      openMode: raw['openMode'] == 'external' ? 'external' : 'internal',
    );
  }
}
