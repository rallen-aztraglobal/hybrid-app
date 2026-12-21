import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// 赌场筹码。整个用代码画，不用图片。
///
/// 一枚真筹码的识别特征只有三样：**圆盘、边缘等分的白色条纹、中心面额**。
/// 三样都画出来就立刻像了；少了条纹就会退化成「一个带数字的圆」。
///
/// 面额与颜色沿用常见的赌场惯例（白 5 / 红 25 / 蓝 100 / 黑 500），
/// 这样老玩家不用看数字也知道哪枚大。
class CasinoChip extends StatelessWidget {
  const CasinoChip({
    super.key,
    required this.value,
    this.size = 46,
    this.selected = false,
    this.dimmed = false,
  });

  final int value;
  final double size;

  /// 选中态：外圈加一道金环并略微放大。
  final bool selected;

  /// 余额不足时压暗。
  final bool dimmed;

  static Color faceOf(int v) => switch (v) {
    5 => const Color(0xFFE8E4DA),
    25 => const Color(0xFFC0392B),
    100 => const Color(0xFF2B6CB0),
    500 => const Color(0xFF23282B),
    _ => const Color(0xFF6B7280),
  };

  static Color inkOf(int v) => v == 5 ? const Color(0xFF2A2A2A) : Colors.white;

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: selected ? 1.06 : 1.0,
      duration: const Duration(milliseconds: 140),
      child: Opacity(
        opacity: dimmed ? 0.38 : 1,
        child: SizedBox(
          width: size,
          height: size,
          child: CustomPaint(
            painter: _ChipPainter(
              face: faceOf(value),
              ink: inkOf(value),
              selected: selected,
            ),
            child: Align(
              alignment: const Alignment(0, -0.17),
              child: Text(
                '$value',
                style: TextStyle(
                  fontSize: size * 0.30,
                  fontWeight: FontWeight.w800,
                  color: inkOf(value),
                  height: 1,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ChipPainter extends CustomPainter {
  _ChipPainter({required this.face, required this.ink, required this.selected});

  final Color face;
  final Color ink;
  final bool selected;

  /// 边缘条纹数。真筹码常见 6 或 8 等分。
  static const int _stripes = 8;

  /// 侧面厚度占半径的比例。有侧面才像实物，没有就是贴纸。
  static const double _thick = 0.17;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final t = r * _thick;
    // 顶面稍微上移，下方空出来的就是侧面
    final top = Offset(size.width / 2, size.height / 2 - t * 0.5);

    final dark = Color.lerp(face, Colors.black, 0.42)!;
    final mid = Color.lerp(face, Colors.black, 0.18)!;

    // ① 落地阴影
    canvas.drawOval(
      Rect.fromCenter(
        center: top.translate(0, t * 1.9),
        width: r * 1.95,
        height: r * 0.8,
      ),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.38)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.2),
    );

    // ② 侧面：把整个圆往下挪一个厚度画一遍，再被顶面盖住上半，
    //    露出来的下缘就是侧壁。用渐变让左右两侧更暗，像柱面。
    final sideRect = Rect.fromCircle(center: top.translate(0, t), radius: r);
    canvas.drawCircle(
      top.translate(0, t),
      r,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [dark, mid, dark],
          stops: const [0, 0.5, 1],
        ).createShader(sideRect),
    );

    // 侧壁上的竖纹，跟顶面的白条对齐
    final sideStripe = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.24
      ..color = Colors.white.withValues(alpha: 0.5);
    const seg = math.pi * 2 / _stripes;
    for (var i = 0; i < _stripes; i++) {
      canvas.drawArc(
        Rect.fromCircle(center: top.translate(0, t), radius: r * 0.88),
        i * seg,
        seg * 0.44,
        false,
        sideStripe,
      );
    }

    // ③ 顶面
    final topRect = Rect.fromCircle(center: top, radius: r);
    canvas.drawCircle(
      top,
      r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.45, -0.5),
          radius: 1.05,
          colors: [
            Color.lerp(face, Colors.white, 0.26)!,
            face,
            Color.lerp(face, Colors.black, 0.16)!,
          ],
          stops: const [0, 0.55, 1],
        ).createShader(topRect),
    );

    // ④ 顶面边缘等分白条
    final stripe = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.26
      ..color = Colors.white.withValues(alpha: 0.94);
    for (var i = 0; i < _stripes; i++) {
      canvas.drawArc(
        Rect.fromCircle(center: top, radius: r * 0.87),
        i * seg,
        seg * 0.46,
        false,
        stripe,
      );
    }

    // ⑤ 内圈压一道同色环，把白条内缘盖整齐
    canvas.drawCircle(
      top,
      r * 0.70,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.10
        ..color = face,
    );

    // ⑥ 中心凹面 + 一圈压印线
    canvas.drawCircle(
      top,
      r * 0.62,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.3, -0.4),
          colors: [mid, Color.lerp(face, Colors.black, 0.26)!],
        ).createShader(Rect.fromCircle(center: top, radius: r * 0.62)),
    );
    canvas.drawCircle(
      top,
      r * 0.62,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = Colors.black.withValues(alpha: 0.22),
    );

    // ⑦ 高光：左上一道弧，右下一点反射光
    canvas.drawArc(
      Rect.fromCircle(center: top, radius: r * 0.80),
      math.pi * 1.08,
      math.pi * 0.62,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.09
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: 0.30),
    );
    canvas.drawArc(
      Rect.fromCircle(center: top, radius: r * 0.80),
      math.pi * 0.18,
      math.pi * 0.30,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.06
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: 0.12),
    );

    // ⑧ 选中：外圈金环
    if (selected) {
      canvas.drawCircle(
        top,
        r - 0.8,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2
          ..color = AppColors.gold,
      );
    }
  }

  @override
  bool shouldRepaint(_ChipPainter old) =>
      old.face != face || old.selected != selected;
}

/// 一摞筹码 —— 下注区里显示已下的注额时用，比一个数字直观。
///
/// 把金额拆成面额组合（贪心法），最多画 [maxVisible] 枚，
/// 再多就只抬高摞子高度，否则大额下注会画出一根柱子。
class ChipStack extends StatelessWidget {
  const ChipStack({super.key, required this.amount, this.chipSize = 26});

  final int amount;
  final double chipSize;

  static const List<int> _denoms = [500, 100, 25, 5];
  static const int maxVisible = 5;

  List<int> _breakdown() {
    final out = <int>[];
    var left = amount;
    for (final d in _denoms) {
      while (left >= d && out.length < 40) {
        out.add(d);
        left -= d;
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    if (amount <= 0) return const SizedBox.shrink();
    final all = _breakdown();
    final shown = all.length > maxVisible ? all.sublist(0, maxVisible) : all;
    // 自下而上叠：列表尾部画在最上面
    const dy = 4.0;
    return SizedBox(
      width: chipSize,
      height: chipSize + dy * (shown.length - 1),
      child: Stack(
        children: [
          for (var i = 0; i < shown.length; i++)
            Positioned(
              bottom: i * dy,
              child: CasinoChip(
                value: shown[shown.length - 1 - i],
                size: chipSize,
              ),
            ),
        ],
      ),
    );
  }
}
