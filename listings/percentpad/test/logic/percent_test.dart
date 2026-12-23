import 'package:flutter_test/flutter_test.dart';
import 'package:percentpad4458/logic/percent.dart';

/// 浮点比较。百分比全是乘除，结果几乎不可能是精确的二进制小数，
/// 所以一律按容差比，不用 equals。
void expectValue(PercentResult r, double expected, {double tol = 1e-9}) {
  expect(r.isDefined, isTrue, reason: '期望有值，实际无定义：${r.reason}');
  expect(r.value!, closeTo(expected, tol));
}

void expectUndefined(PercentResult r, UndefinedReason reason) {
  expect(r.isDefined, isFalse, reason: '期望无定义，实际得到 ${r.value}');
  expect(r.reason, reason);
}

void main() {
  group('① percentOf —— Y 的 p%', () {
    test('基本', () => expectValue(percentOf(15, 200), 30));
    test('p = 0 得 0', () => expectValue(percentOf(0, 200), 0));
    test('基数为 0 得 0（这个有定义，不是边界）', () => expectValue(percentOf(15, 0), 0));
    test('p > 100', () => expectValue(percentOf(250, 80), 200));
    test('负百分比', () => expectValue(percentOf(-15, 200), -30));
    test('负基数', () => expectValue(percentOf(15, -200), -30));
    test('小数', () => expectValue(percentOf(8.25, 1234.56), 101.8512));
    test('NaN 判无定义', () => expectUndefined(percentOf(double.nan, 1), UndefinedReason.notFinite));
    test('无穷判无定义',
        () => expectUndefined(percentOf(1, double.infinity), UndefinedReason.notFinite));
  });

  group('② whatPercent —— X 占 Y 的百分之几', () {
    test('基本', () => expectValue(whatPercent(30, 200), 15));
    test('相等得 100%', () => expectValue(whatPercent(200, 200), 100));
    test('超过基数', () => expectValue(whatPercent(250, 200), 125));
    test('分子为 0 得 0%', () => expectValue(whatPercent(0, 200), 0));
    test('基数为 0 → 无定义', () => expectUndefined(whatPercent(30, 0), UndefinedReason.zeroBase));
    test('0 占 0 也无定义', () => expectUndefined(whatPercent(0, 0), UndefinedReason.zeroBase));
    test('负数', () => expectValue(whatPercent(-30, 200), -15));
  });

  group('③ applyChange —— Y 增减 p%', () {
    test('上涨', () => expectValue(applyChange(200, 15), 230));
    test('下跌', () => expectValue(applyChange(200, -15), 170));
    test('跌 100% 归零', () => expectValue(applyChange(200, -100), 0));
    test('跌超过 100% 变负', () => expectValue(applyChange(200, -150), -100));
    test('0% 不变', () => expectValue(applyChange(200, 0), 200));
    test('打八折 = -20%', () => expectValue(applyChange(200, -20), 160));
  });

  group('④ percentChange —— 从 A 到 B', () {
    test('上涨', () => expectValue(percentChange(200, 230), 15));
    test('下跌', () => expectValue(percentChange(200, 170), -15));
    test('不变得 0%', () => expectValue(percentChange(200, 200), 0));
    test('跌到 0 得 -100%', () => expectValue(percentChange(200, 0), -100));
    test('起点为 0 → 无定义', () => expectUndefined(percentChange(0, 50), UndefinedReason.zeroOrigin));
    test('0 到 0 也无定义', () => expectUndefined(percentChange(0, 0), UndefinedReason.zeroOrigin));

    // 负数基数的口径由实现选定（标准定义，带符号分母），用测试固定下来。
    // 换口径会让这两条失败——这是故意的，口径变更必须是显式决定。
    test('负数起点：-50 → 50 得 -200%（标准定义的直接后果）',
        () => expectValue(percentChange(-50, 50), -200));
    test('负数起点：-50 → -100 得 +100%', () => expectValue(percentChange(-50, -100), 100));
  });

  group('⑤ originalBefore —— 变化 p% 后是 R，原来是多少', () {
    test('打八折后 160，原价 200', () => expectValue(originalBefore(160, -20), 200));
    test('涨 15% 后 230，原来 200', () => expectValue(originalBefore(230, 15), 200));

    test('人人会错的那一步：不能拿结果再加回同样的百分比', () {
      // 错误做法：160 再涨 20% = 192
      expectValue(applyChange(160, 20), 192);
      // 正确答案是 200，两者差 8。
      expectValue(originalBefore(160, -20), 200);
      expect(192, isNot(200));
    });

    test('与 applyChange 互为逆运算', () {
      for (final base in [1.0, 37.5, 1234.56, -80.0]) {
        for (final p in [5.0, -30.0, 120.0, -99.0]) {
          final after = applyChange(base, p).value!;
          expectValue(originalBefore(after, p), base, tol: 1e-7);
        }
      }
    });

    test('p = -100 → 无定义（跌光了反推不回来）',
        () => expectUndefined(originalBefore(0, -100), UndefinedReason.totalLoss));
    test('0% 时原值等于结果', () => expectValue(originalBefore(160, 0), 160));
  });

  group('⑥ wholeFromPart —— R 是某数的 p%', () {
    test('基本：30 是某数的 15%，该数 200', () => expectValue(wholeFromPart(30, 15), 200));
    test('100% 时等于自身', () => expectValue(wholeFromPart(30, 100), 30));
    test('p = 0 → 无定义', () => expectUndefined(wholeFromPart(30, 0), UndefinedReason.zeroPercent));
    test('与 percentOf 互为逆运算', () {
      for (final whole in [1.0, 37.5, 1234.56]) {
        for (final p in [5.0, 15.0, 250.0]) {
          final part = percentOf(p, whole).value!;
          expectValue(wholeFromPart(part, p), whole, tol: 1e-7);
        }
      }
    });
  });

  group('⑦ applyChain —— 连续变化', () {
    test('+10% 再 -10% 不等于原值', () {
      expectValue(applyChain(100, [10, -10]), 99);
      expect(99, isNot(100));
    });
    test('-10% 再 +10% 也不等于原值，且与上面同值', () {
      expectValue(applyChain(100, [-10, 10]), 99);
    });
    test('百分比不能相加：+50% 再 +50% 是 +125% 不是 +100%',
        () => expectValue(applyChain(100, [50, 50]), 225));
    test('空列表原样返回', () => expectValue(applyChain(100, []), 100));
    test('中途归零后不再变化', () => expectValue(applyChain(100, [-100, 500]), 0));
    test('多步连乘', () => expectValue(applyChain(1000, [10, -5, 20]), 1254));
  });

  group('formatNumber —— 显示', () {
    test('整数不带小数点', () => expect(formatNumber(200), '200'));
    test('去掉尾部 0', () => expect(formatNumber(1.50), '1.5'));
    test('吃掉浮点噪声', () => expect(formatNumber(0.1 + 0.2), '0.3'));
    test('0.30000000000000004 直接 toString 会露馅（反例）',
        () => expect((0.1 + 0.2).toString(), '0.30000000000000004'));
    test('负数', () => expect(formatNumber(-15.25), '-15.25'));
    test('负零显示成 0', () => expect(formatNumber(-0.0), '0'));
    test('四舍五入到 -0 也显示成 0', () => expect(formatNumber(-0.0000001), '0'));
    test('非有限数显示破折号', () => expect(formatNumber(double.nan), '—'));
    test('可调小数位', () => expect(formatNumber(1 / 3, maxDecimals: 2), '0.33'));
  });
}
