import 'package:flutter/painting.dart';

/// 广告界面自己的配色。
///
/// **为什么不复用宿主 App 的 `theme/app_colors.dart`**：每个包的 `AppColors`
/// 成员名都不一样（有的有 `accent`，有的连 `primaryText` 都没有）。`lib/ads/`
/// 要能整份拷进任何一个包不改一行，就不能依赖宿主有哪几个颜色常量。
///
/// 全屏广告页本来也不该跟宿主界面一个样子 —— 它要让人一眼认出「这是广告」，
/// 那正是角标和 CTA 按钮存在的理由（见 custom_ad_screen.dart 顶部注释）。
/// 配色跟宿主撞在一起反而削弱这一点。
abstract final class AdTheme {
  /// 全屏广告页的底色。中性深灰，不跟任何一个包的主题撞。
  static const background = Color(0xFF14161A);

  /// 标题等主要文字。
  static const primaryText = Color(0xFFF2F3F5);

  /// 正文、倒计时、角标文字。
  static const mutedText = Color(0xFF9AA0A8);

  /// CTA 按钮底色。
  static const accent = Color(0xFF3B82F6);

  /// 「广告」角标的底色。
  static const badge = Color(0xFF2A2E35);
}
