import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// 牌桌毡面。全部用代码画，不依赖任何图片素材。
///
/// **让它像赌桌的关键不是渐变，是毡面上印的那些东西。** 真实百家乐桌有：
/// 座位号圆圈、佣金格、「BANKER PAYS 1 TO 1」这类沿弧排的赔率文字、
/// 下注区的印刷轮廓，外圈还有一道皮质护栏。少了这些，再好的光影也只是
/// 一块绿布。
///
/// 这里画的是半张桌子（竖屏放不下整张）：上方是荷官位，下方弧线是玩家侧，
/// 座位号沿着那条弧排开。
class TableFelt extends StatelessWidget {
  const TableFelt({super.key, this.child});

  final Widget? child;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _FeltPainter(), child: child);
}

class _FeltPainter extends CustomPainter {
  /// 噪点用固定种子，每帧一致 —— 否则毡面会「沙沙」地闪。
  static final math.Random _rng = math.Random(7);
  static final List<Offset> _grain = List.generate(
    1200,
    (_) => Offset(_rng.nextDouble(), _rng.nextDouble()),
  );

  static const Color _rail = Color(0xFF4A3220); // 木质护栏
  static const Color _railHi = Color(0xFF6B4A2E);
  static const Color _print = Color(0xFFE8D9A8); // 毡面印刷色（米黄）

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final w = size.width, h = size.height;

    // ——— ① 护栏：铺满整屏的皮革底，桌面再盖在上面 ———
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_rail, const Color(0xFF2E1E13)],
        ).createShader(rect),
    );

    // ——— ② 桌面轮廓：上下对称，两端各鼓出一道弧 ———
    //
    // 原来是上窄下宽的梯形（灭点在画面上方的透视），远端还被画到了屏幕外，
    // 于是顶部是一刀切平的，两侧还挂着两条很宽的棕色护栏。现在改成**上下
    // 完全对称**：远近两端等宽、鼓出的幅度相同（0.085h），两侧收到几乎满屏，
    // 只在左右各留一条很窄的护栏，其余全部让毡面盖掉。
    //
    // 弧的方向是镜像的 —— 远端向上鼓、近端向下鼓，所以棕色护栏在顶部和
    // 底部都是「两角厚、中间薄」，上下一个样。
    final nearY = h * 0.955;
    final farY = h * 0.045;
    final half = w * 0.49;
    const bulge = 0.085;

    Path tableShape() {
      final p = Path()
        ..moveTo(w / 2 - half, farY)
        // 远端（荷官侧）向上鼓
        ..quadraticBezierTo(w / 2, farY - h * bulge, w / 2 + half, farY)
        ..lineTo(w / 2 + half, nearY)
        // 近端（玩家侧）向下鼓，幅度与远端相同
        ..quadraticBezierTo(w / 2, nearY + h * bulge, w / 2 - half, nearY)
        ..close();
      return p;
    }

    final table = tableShape();

    // 护栏高光：沿桌面轮廓外描一圈亮边，做出皮革的圆润感
    canvas.drawPath(
      table,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 13
        ..color = _railHi.withValues(alpha: 0.9)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    canvas.drawPath(
      table,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..color = Colors.black.withValues(alpha: 0.45),
    );

    // ——— ③ 毡面 ———
    canvas.save();
    canvas.clipPath(table);

    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, -0.5),
          radius: 1.2,
          colors: const [
            Color(0xFF2A9068),
            Color(0xFF1D7C58),
            AppColors.felt,
            Color(0xFF0A4330),
          ],
          stops: const [0.0, 0.26, 0.58, 1.0],
        ).createShader(rect),
    );

    // 织纹
    final grainPaint = Paint()..color = Colors.white.withValues(alpha: 0.018);
    for (final g in _grain) {
      canvas.drawCircle(Offset(g.dx * w, g.dy * h), 0.9, grainPaint);
    }

    // ——— ④ 聚光锥 ———
    final lamp = Offset(w / 2, -h * 0.12);
    final poolY = h * 0.40;
    final cone = Path()
      ..moveTo(lamp.dx - w * 0.07, lamp.dy)
      ..lineTo(lamp.dx + w * 0.07, lamp.dy)
      ..lineTo(lamp.dx + w * 0.60, poolY)
      ..lineTo(lamp.dx - w * 0.60, poolY)
      ..close();
    canvas.saveLayer(rect, Paint());
    canvas.drawPath(
      cone,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: 0.10),
            Colors.white.withValues(alpha: 0.05),
            Colors.white.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(Rect.fromLTRB(0, lamp.dy, w, poolY))
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 24),
    );
    canvas.restore();

    // ——— ⑤ 毡面印刷 ———
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = _print.withValues(alpha: 0.28);

    // 荷官侧那道印刷弧去掉了 —— 远端桌沿收进画面之后，这条线正好落在
    // 顶栏（标题 + 余额）那一带，横穿文字。DealerArea 本来就在筹码盘上方
    // 画了同样一条弧，位置还跟着盘走，留一条就够。

    // 中间那条把荷官侧和玩家侧分开的大弧
    final midArc = Path()
      ..moveTo(w * 0.045, h * 0.645)
      ..quadraticBezierTo(w / 2, h * 0.600, w * 0.955, h * 0.645);
    canvas.drawPath(midArc, line);

    // 赔率不在这里印 —— 扇形下注区上已经有 x1 / x8 / x0.95 了，
    // 再印一遍既重复又会和统计行叠在一起。

    // 座位号和佣金格去掉了 —— 下注区挪到下方之后，扇形正好盖在那片，
    // 两者叠在一起反而乱。

    // 近端弧（玩家侧桌沿内线）
    final nearArc = Path()
      ..moveTo(w * 0.03, h * 0.782)
      ..quadraticBezierTo(w / 2, h * 0.822, w * 0.97, h * 0.782);
    canvas.drawPath(
      nearArc,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = _print.withValues(alpha: 0.20),
    );

    // ——— ⑥ 四角压暗 ———
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, -0.2),
          radius: 1.05,
          colors: [Colors.transparent, Colors.black.withValues(alpha: 0.34)],
          stops: const [0.56, 1.0],
        ).createShader(rect),
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(_FeltPainter oldDelegate) => false;
}
