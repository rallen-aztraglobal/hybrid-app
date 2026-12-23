/// 百分比计算核心。
///
/// 六种算式，覆盖日常会遇到的全部提问方式。真正容易出错的不是公式本身，
/// 而是**无定义的边界**：分母为零、从零开始的变化率、-100% 的反推。
/// 这些情况不抛异常、不返回 NaN 偷偷往下传，而是显式返回
/// [PercentResult.undefined] 并带上原因，由 UI 决定怎么说。
library;

/// 为什么某个算式在这组输入下没有结果。
enum UndefinedReason {
  /// 「X 占 Y 的百分之几」里 Y = 0：没有可比的基数。
  zeroBase,

  /// 「从 A 变到 B 变化了百分之几」里 A = 0：
  /// 从 0 涨到任何数都是无穷大的增幅，百分比表达不了。
  zeroOrigin,

  /// 「变化 p% 之后是 R，原来是多少」里 p = -100：
  /// 跌掉 100% 后结果恒为 0，原值无法反推（任何原值都成立）。
  totalLoss,

  /// 「R 是某数的 p%」里 p = 0：0% 对应任何数。
  zeroPercent,

  /// 输入不是有限数（NaN / 无穷）。
  notFinite,
}

/// 一次计算的结果：要么有值，要么无定义并带原因。
class PercentResult {
  const PercentResult._(this.value, this.reason);

  const PercentResult.value(double v) : this._(v, null);
  const PercentResult.undefined(UndefinedReason r) : this._(null, r);

  /// 有值时为结果，无定义时为 null。
  final double? value;

  /// 无定义时为原因，有值时为 null。
  final UndefinedReason? reason;

  bool get isDefined => value != null;

  @override
  String toString() =>
      isDefined ? 'PercentResult($value)' : 'PercentResult.undefined($reason)';

  @override
  bool operator ==(Object other) =>
      other is PercentResult && other.value == value && other.reason == reason;

  @override
  int get hashCode => Object.hash(value, reason);
}

/// 所有入口统一先做有限性检查：NaN 和 ±∞ 一律判无定义，
/// 不让它们污染后续计算（一个 NaN 会让整条链路静默变成 NaN）。
bool _allFinite(List<double> xs) => xs.every((x) => x.isFinite);

/// ① Y 的 p% 是多少。　例：200 的 15% = 30
PercentResult percentOf(double percent, double base) {
  if (!_allFinite([percent, base])) {
    return const PercentResult.undefined(UndefinedReason.notFinite);
  }
  return PercentResult.value(base * percent / 100);
}

/// ② X 占 Y 的百分之几。　例：30 占 200 的 15%
///
/// Y = 0 无定义 —— 没有基数可比。
PercentResult whatPercent(double part, double base) {
  if (!_allFinite([part, base])) {
    return const PercentResult.undefined(UndefinedReason.notFinite);
  }
  if (base == 0) return const PercentResult.undefined(UndefinedReason.zeroBase);
  return PercentResult.value(part / base * 100);
}

/// ③ Y 增减 p% 之后是多少。　例：200 涨 15% = 230，200 跌 15% = 170
PercentResult applyChange(double base, double percent) {
  if (!_allFinite([base, percent])) {
    return const PercentResult.undefined(UndefinedReason.notFinite);
  }
  return PercentResult.value(base * (1 + percent / 100));
}

/// ④ 从 A 变到 B，变化了百分之几。　例：200 → 230 是 +15%
///
/// A = 0 无定义：从 0 涨到任何正数都是无穷大的增幅。
///
/// **关于负数基数**：本实现用带符号的 A 作分母，即标准定义 `(B - A) / A`。
/// 因此 -50 → 50 得到 -200%：数值上涨了，百分比却是负号。
/// 这是标准定义的直接后果，不是 bug；换成 `|A|` 作分母会得到 +200%，
/// 但那样 -50 → -100 又会变成 -100%（看起来像归零）。两种口径各有怪处，
/// 这里选标准定义并用测试固定下来。
PercentResult percentChange(double from, double to) {
  if (!_allFinite([from, to])) {
    return const PercentResult.undefined(UndefinedReason.notFinite);
  }
  if (from == 0)
    return const PercentResult.undefined(UndefinedReason.zeroOrigin);
  return PercentResult.value((to - from) / from * 100);
}

/// ⑤ 变化 p% 之后是 R，原来是多少。　例：打完 8 折是 160，原价 200
///
/// 这一条是最容易算错的：很多人用「160 + 20%」去反推，得到 192，错。
/// 正确是 `R / (1 + p/100)`。
///
/// p = -100 无定义：跌光之后结果恒为 0，原值无从反推。
PercentResult originalBefore(double result, double percent) {
  if (!_allFinite([result, percent])) {
    return const PercentResult.undefined(UndefinedReason.notFinite);
  }
  final factor = 1 + percent / 100;
  if (factor == 0)
    return const PercentResult.undefined(UndefinedReason.totalLoss);
  return PercentResult.value(result / factor);
}

/// ⑥ R 是某数的 p%，那个数是多少。　例：30 是某数的 15%，该数为 200
///
/// p = 0 无定义：0% 对应任何数。
PercentResult wholeFromPart(double part, double percent) {
  if (!_allFinite([part, percent])) {
    return const PercentResult.undefined(UndefinedReason.notFinite);
  }
  if (percent == 0)
    return const PercentResult.undefined(UndefinedReason.zeroPercent);
  return PercentResult.value(part / percent * 100);
}

/// 连续施加多次百分比变化。
///
/// 存在的理由是「+10% 再 -10% 不等于原值」这个几乎人人会错的直觉：
/// 100 → 110 → 99。连乘而不是把百分比相加。
PercentResult applyChain(double base, List<double> percents) {
  if (!_allFinite([base, ...percents])) {
    return const PercentResult.undefined(UndefinedReason.notFinite);
  }
  var v = base;
  for (final p in percents) {
    v *= (1 + p / 100);
  }
  return PercentResult.value(v);
}

/// 把结果格式化成适合显示的字符串。
///
/// 直接 `toString()` 会暴露浮点噪声（0.1 + 0.2 显示成 0.30000000000000004），
/// 固定小数位又会把 1 显示成 1.00。策略：先按 [maxDecimals] 四舍五入，
/// 再去掉尾部多余的 0 和小数点。
String formatNumber(double v, {int maxDecimals = 6}) {
  if (!v.isFinite) return '—';
  // -0.0 规范成 0，否则会显示成 "-0"。
  if (v == 0) return '0';

  var s = v.toStringAsFixed(maxDecimals);
  if (s.contains('.')) {
    s = s.replaceFirst(RegExp(r'0+$'), '');
    s = s.replaceFirst(RegExp(r'\.$'), '');
  }
  // 四舍五入后可能退化成 "-0"。
  if (s == '-0') return '0';
  return s;
}
