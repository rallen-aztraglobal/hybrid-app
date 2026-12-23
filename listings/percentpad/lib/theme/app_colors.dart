import 'package:flutter/material.dart';

/// PercentPad 的配色表。浅色系（挂 `ap`，浅色站）。
///
/// 这是个「问一句、看一眼答案」的工具：输入区要安静，结果要跳出来。
/// 所以大面积用冷白，只有答案那一块上主色。
///
/// 主色取靛紫 `#7C3AED`，与同批其他包完全错开
/// （DaySpan 暖橙 `#B45309`、EdgeLoop 墨蓝 `#2B3A67`、RepTimer 青绿 `#2DD4BF`、
/// SplitTab 砖红、LapWatch 深色系）。
class AppColors {
  AppColors._();

  static const Color background = Color(0xFFF5F4F8);
  static const Color backgroundTint = Color(0xFFFBFAFD);

  /// 卡片底：纯白。
  static const Color surface = Color(0xFFFFFFFF);
  static const Color border = Color(0xFFE4E1EC);

  /// 输入框底色，比卡片略深，暗示「这里可以打字」。
  static const Color field = Color(0xFFEFEDF5);

  static const Color primaryText = Color(0xFF2A2740);
  static const Color mutedText = Color(0xFF807C95);

  /// 主色。答案数字、选中的算式、键盘上的功能键。
  static const Color accent = Color(0xFF7C3AED);

  /// 结果区底色 —— 主色的极淡版，把答案从输入区里托出来。
  static const Color accentWash = Color(0xFFF3EEFE);

  /// 无定义时的提示色（除零、-100% 反推这类）。
  /// 不用纯红 —— 那是「出错了」；这里是「这个问题没有答案」，是中性事实。
  static const Color undefinedText = Color(0xFF9A6B00);
  static const Color undefinedWash = Color(0xFFFDF6E3);
}
