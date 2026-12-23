import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'casino_chip.dart';

/// 赢钱时从下注区飞到余额处的筹码。
///
/// 为什么值得做：赢了只有数字变大的话，玩家不会把「这一注」和「这笔钱」连起来。
/// 筹码沿弧线飞过去、落进余额牌，钱从哪来到哪去就一目了然了。
///
/// **两个必须守住的实现细节**（都踩过）：
///
/// 1. 整个控件用 [Positioned.fill] 铺满承载它的 Stack，内部再用自己的 Stack
///    摆放筹码。**不能**把 `Positioned` 藏在 `IgnorePointer`/`AnimatedBuilder`
///    底下直接丢给外层 Stack —— `Positioned` 必须是 Stack 的直接子节点，
///    隔了层就是非法 ParentData，release 下会渲染成一片空白。
///
/// 2. 错峰的分母要跟着实际起始时刻走。写死成常数的话，排在后面的筹码
///    算出来的进度到不了 1，动画会在半路硬停 —— 看起来就是「生硬」。
class FlyingChips extends StatefulWidget {
  const FlyingChips({
    super.key,
    required this.from,
    required this.to,
    required this.amount,
    required this.onDone,
  });

  /// 起点与终点，都是相对承载这个控件的 Stack 的坐标。
  final Offset from;
  final Offset to;

  /// 赢了多少 —— 决定飞几枚、什么面额。
  final int amount;

  final VoidCallback onDone;

  /// 最多飞几枚。再多会挡住牌面，而且看不清。
  static const int maxChips = 5;

  /// 相邻两枚之间的出发间隔（占总时长的比例）。
  static const double stagger = 0.08;

  static const Duration duration = Duration(milliseconds: 1050);

  @override
  State<FlyingChips> createState() => _FlyingChipsState();
}

class _FlyingChipsState extends State<FlyingChips>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: FlyingChips.duration,
  );

  late final List<int> _denoms = _breakdown(widget.amount);

  static List<int> _breakdown(int amount) {
    const denoms = [500, 100, 25, 5];
    final out = <int>[];
    var left = amount;
    for (final d in denoms) {
      while (left >= d && out.length < FlyingChips.maxChips) {
        out.add(d);
        left -= d;
      }
    }
    // 赢得很少（比如 4）时也要至少飞一枚，否则什么都看不到。
    if (out.isEmpty) out.add(5);
    return out;
  }

  @override
  void initState() {
    super.initState();
    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed) widget.onDone();
    });
    _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = _denoms.length;
    // 最后一枚的出发时刻；每枚的飞行时长 = 1 - 自己的出发时刻，
    // 这样所有筹码都能飞完整段，不会被截断。
    final lastStart = FlyingChips.stagger * (n - 1);
    final span = 1 - lastStart;

    return Positioned.fill(
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, _) {
            final kids = <Widget>[];
            for (var i = 0; i < n; i++) {
              final start = FlyingChips.stagger * i;
              final raw = ((_c.value - start) / span).clamp(0.0, 1.0);
              if (raw <= 0) continue;

              // 起步稍快、收尾很缓 —— 筹码是被推出去的，落点要「贴」上去
              final e = Curves.easeOutCubic.transform(raw);

              // 抛物线：控制点抬到起终点连线上方，横向略偏，每枚偏得不一样
              final mid = Offset(
                (widget.from.dx + widget.to.dx) / 2 + (i.isEven ? -22 : 18),
                math.min(widget.from.dy, widget.to.dy) - 70 - i * 7,
              );
              final p = _quad(widget.from, mid, widget.to, e);

              // 出场放大一点再回落，像被弹出去的
              final pop = raw < 0.18
                  ? Curves.easeOutBack.transform(raw / 0.18)
                  : 1.0;
              final scale = (0.55 + 0.45 * pop) * (1 - 0.30 * e);

              // 尾段淡出，别在余额牌上硬生生消失
              final fade = raw < 0.80 ? 1.0 : (1 - (raw - 0.80) / 0.20);

              kids.add(
                Positioned(
                  left: p.dx - 15,
                  top: p.dy - 15,
                  child: Opacity(
                    opacity: fade.clamp(0.0, 1.0),
                    child: Transform.rotate(
                      // 转小半圈就够了，转太多像在翻跟头
                      angle: e * math.pi * 0.45 * (i.isEven ? 1 : -1),
                      child: Transform.scale(
                        scale: scale,
                        child: CasinoChip(value: _denoms[i], size: 30),
                      ),
                    ),
                  ),
                ),
              );
            }
            return Stack(children: kids);
          },
        ),
      ),
    );
  }

  /// 二次贝塞尔。
  static Offset _quad(Offset a, Offset b, Offset c, double t) {
    final u = 1 - t;
    return Offset(
      u * u * a.dx + 2 * u * t * b.dx + t * t * c.dx,
      u * u * a.dy + 2 * u * t * b.dy + t * t * c.dy,
    );
  }
}

/// 赢的那个下注区上炸开的一圈光。
///
/// 和飞出的筹码同时开始 —— 先有「这里赢了」，再有「钱飞走了」。
/// 同样用 [Positioned.fill] + 自绘，理由见 [FlyingChips] 的注释。
class WinBurst extends StatefulWidget {
  const WinBurst({
    super.key,
    required this.center,
    required this.color,
    required this.onDone,
  });

  final Offset center;
  final Color color;
  final VoidCallback onDone;

  @override
  State<WinBurst> createState() => _WinBurstState();
}

class _WinBurstState extends State<WinBurst>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 820),
  );

  @override
  void initState() {
    super.initState();
    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed) widget.onDone();
    });
    _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Positioned.fill(
    child: IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) => CustomPaint(
          painter: _BurstPainter(
            center: widget.center,
            color: widget.color,
            t: _c.value,
          ),
        ),
      ),
    ),
  );
}

/// 一颗火花：出射角、初速、大小。用固定种子生成，每次迸射形态一致，
/// 不会因为重建而跳变。
typedef _Spark = ({double angle, double speed, double size, double spin});

final List<_Spark> _sparks = () {
  final r = math.Random(31);
  return List<_Spark>.generate(22, (i) {
    // 角度均匀铺开再加扰动，避免看起来像钟表刻度
    final base = i / 22 * math.pi * 2;
    return (
      angle: base + (r.nextDouble() - 0.5) * 0.42,
      speed: 58 + r.nextDouble() * 86,
      size: 1.6 + r.nextDouble() * 2.6,
      spin: (r.nextDouble() - 0.5) * 2,
    );
  });
}();

class _BurstPainter extends CustomPainter {
  _BurstPainter({required this.center, required this.color, required this.t});

  final Offset center;
  final Color color;
  final double t;

  /// 火花受一点重力往下坠，纯径向射出去像烟花图标，加了重力才像迸溅。
  static const double _gravity = 140;

  void _paintSparks(Canvas canvas) {
    final e = Curves.easeOutCubic.transform(t);
    final fade = (1 - t * t).clamp(0.0, 1.0); // 尾段加速消失
    if (fade <= 0) return;

    for (final s in _sparks) {
      final d = s.speed * e;
      final dx = math.cos(s.angle) * d;
      final dy = math.sin(s.angle) * d + _gravity * e * e * 0.5;
      final p = center.translate(dx, dy);

      // 拖尾：沿运动方向画一小段，比画圆点更有速度感
      final tail =
          Offset(math.cos(s.angle), math.sin(s.angle)) * (s.size * 2.4);
      canvas.drawLine(
        p - tail,
        p,
        Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = s.size * (1 - e * 0.55)
          ..color = Color.lerp(
            AppColors.gold,
            color,
            s.spin.abs(),
          )!.withValues(alpha: fade * 0.9),
      );
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    _paintSparks(canvas);
    // 两圈错开扩散，比单圈有层次
    for (var k = 0; k < 2; k++) {
      final tt = (t - k * 0.18).clamp(0.0, 1.0);
      if (tt <= 0) continue;
      final e = Curves.easeOutCubic.transform(tt);
      final r = 26 + 92 * e;
      final a = (1 - e) * (k == 0 ? 0.5 : 0.28);
      if (a <= 0) continue;
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6 * (1 - e) + 0.4
          ..color = color.withValues(alpha: a),
      );
    }
  }

  @override
  bool shouldRepaint(_BurstPainter old) => old.t != t;
}
