import 'package:flutter/material.dart';

/// Baccarat Road 的配色。深色系 —— 牌桌毡面。
///
/// 百家乐的颜色语言是固定的，不该自己发明：
/// **庄家红、闲家蓝、和局绿**。路单全世界都这么画，换成别的配色
/// 等于把这张图的意义抹掉了。所以这三个色是语义色，不是装饰色。
///
/// 深色主题对应 `gp` 深色站；品牌尚未分配，`bSideChromeColor`
/// 暂按深色取值。当前一律外开，那个常量用不到。
class AppColors {
  AppColors._();

  /// 桌布。不是纯黑 —— 纯黑上面放红蓝会刺眼。
  /// 毡面。对着真实百家乐 App 的截图调亮调饱和过 —— 之前那版
  /// (#0E3B2E) 比参考暗一大截，整体像蒙了层灰。
  static const Color felt = Color(0xFF14704F);
  static const Color feltDeep = Color(0xFF0C5038);

  /// 面板、卡片底。
  static const Color surface = Color(0xFF14211C);
  static const Color surfaceHigh = Color(0xFF1B2D26);
  static const Color border = Color(0xFF2A463C);

  static const Color primaryText = Color(0xFFF2F5F3);
  static const Color mutedText = Color(0xFF8FA69C);

  /// —— 语义三色，不要改 ——
  /// 庄家红
  static const Color banker = Color(0xFFD23B3B);

  /// 闲家蓝
  static const Color player = Color(0xFF2F7FD4);

  /// 和局绿
  static const Color tie = Color(0xFF2FA866);

  /// 金色：筹码、金额、强调。
  static const Color gold = Color(0xFFD9A441);

  /// 扑克牌面。
  static const Color cardFace = Color(0xFFF7F4EC);
  static const Color cardRed = Color(0xFFC62828);
  static const Color cardBlack = Color(0xFF1F2420);

  /// —— 以下两个名字是 lib/gate/ 那套复用组件约定的，各包都要有 ——
  /// 闸门页与 B 面内开时的底色。
  static const Color background = felt;

  /// 闸门页进度指示等处的强调色。
  static const Color accent = gold;

  /// 下注区未选中时的底。
  static const Color betIdle = Color(0xFF172821);
}
