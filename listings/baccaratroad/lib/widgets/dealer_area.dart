import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// 荷官区：筹码盘 + 牌靴 + 弃牌盒。
///
/// 这三样是「桌子对面有人在发牌」最直接的视觉线索。参考的 App 这里放荷官
/// 照片 —— 那是位图素材做不出来；但这三件是几何体，画得出来，而且信息量
/// 更高：牌从哪来、钱往哪去、这靴还剩多少，一眼全有。
///
/// **整块区域摆在一条弧上**，和下方的扇形下注区同构：圆心在荷官区下方，
/// 所以弧是 ∩ 形 —— 中间的筹码盘最高，两侧的牌靴、弃牌盒各自沉下去一截，
/// 并且跟着弧的切线转。筹码盘本身也不是圆角矩形，而是一段**扇环**。
/// 一横排平直摆开的话，上半屏是方的、下半屏是弧的，两头对不上。
///
/// 画「真」还靠三件事，缺一件就露馅：
/// 1. **筹码是一摞一摞的圆片**，不是色条 —— 要看得见每片的圆边、顶片的
///    白条纹、片与片之间的暗缝。
/// 2. **牌靴和弃牌盒是敞口的盒子**，不是实心块 —— 要看得见内腔、壁厚和
///    口沿高光，否则里头的牌叠就成了贴在板上的一张纸。
/// 3. **三件都往桌面投影**，光源跟 TableFelt 的聚光锥一致（正上方偏左）。
///
/// [remaining] 是牌靴剩余张数，靴里那叠牌的厚度跟着它走 —— 发到后面肉眼
/// 能看出变薄，弃牌盒同步变厚。
class DealerArea extends StatelessWidget {
  const DealerArea({super.key, required this.remaining, required this.total});

  final int remaining;
  final int total;

  /// 器具那一层（筹码盘 / 牌靴 / 弃牌盒）的高度。整块区域的几何全按它算。
  static const double rigHeight = 92;

  @override
  Widget build(BuildContext context) => SizedBox(
    // 比平排时高 —— 两侧要留出沿弧下沉的那一截
    height: rigHeight,
    child: CustomPaint(
      painter: _DealerPainter(
        fill: total == 0 ? 0 : (remaining / total).clamp(0.0, 1.0),
      ),
      size: Size.infinite,
    ),
  );
}

class _DealerPainter extends CustomPainter {
  _DealerPainter({required this.fill});

  /// 牌靴剩余比例 0–1。
  final double fill;

  /// 盘里六槽的面额配色，和 CasinoChip 一致。
  static const List<Color> _slots = [
    Color(0xFFE8E4DA), // 5
    Color(0xFFC0392B), // 25
    Color(0xFF2B6CB0), // 100
    Color(0xFF23282B), // 500
    Color(0xFFC0392B),
    Color(0xFFE8E4DA),
  ];

  /// 桌面上的投影。灯在正上方偏左，所以影子往右下偏一点点。
  static void _shadow(Canvas canvas, RRect r) {
    canvas.drawRRect(
      r.shift(const Offset(1.6, 2.8)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.38)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.2),
    );
  }

  /// 扇环：圆心 [c]，内外半径 [rIn]/[rOut]，角度 [a0]–[a1]。
  ///
  /// 角度以**正上方为 0、顺时针为正**计 —— 这样 0 就是弧顶，和
  /// [_Arc.at] 里的参数一致，不用在两套坐标里来回换算。
  static Path _sector(Offset c, double rIn, double rOut, double a0, double a1) {
    double x(double r, double a) => c.dx + r * math.sin(a);
    double y(double r, double a) => c.dy - r * math.cos(a);
    // canvas 的极角：正右为 0、顺时针为正，所以是本地角 - 90°
    final s0 = a0 - math.pi / 2, s1 = a1 - math.pi / 2;
    return Path()
      ..moveTo(x(rIn, a0), y(rIn, a0))
      ..arcTo(Rect.fromCircle(center: c, radius: rIn), s0, s1 - s0, false)
      ..lineTo(x(rOut, a1), y(rOut, a1))
      ..arcTo(Rect.fromCircle(center: c, radius: rOut), s1, s0 - s1, false)
      ..close();
  }

  /// 一摞筹码：自下而上叠椭圆，每片下缘压一道暗缝，顶片加白条纹。
  ///
  /// 画在**局部坐标系**里（原点 = 弧上的落点，已经转过切线角），所以
  /// 每一摞都自然地朝着弧外侧立着，不会出现中间立着、两边歪着的情况。
  void _stack(Canvas canvas, Offset bottom, double rx, Color face, int count) {
    const step = 2.6; // 每片露出的厚度
    final ry = rx * 0.34; // 椭圆扁度 = 俯视角度

    for (var i = 0; i < count; i++) {
      final r = Rect.fromCenter(
        center: Offset(bottom.dx, bottom.dy - i * step),
        width: rx * 2,
        height: ry * 2,
      );
      canvas.drawOval(
        r,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color.lerp(face, Colors.white, 0.26)!,
              face,
              Color.lerp(face, Colors.black, 0.34)!,
            ],
            stops: const [0, 0.42, 1],
          ).createShader(r),
      );
      // 片缝：下一片压上来的暗线
      canvas.drawArc(
        r,
        0,
        3.14159,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.6
          ..color = Colors.black.withValues(alpha: 0.28),
      );
    }

    // 顶片：完整椭圆 + 边缘白条纹（筹码的识别特征）
    final top = Rect.fromCenter(
      center: Offset(bottom.dx, bottom.dy - (count - 1) * step),
      width: rx * 2,
      height: ry * 2,
    );
    canvas.drawOval(
      top,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.3, -0.5),
          colors: [Color.lerp(face, Colors.white, 0.34)!, face],
        ).createShader(top),
    );
    for (var k = 0; k < 4; k++) {
      canvas.drawArc(
        top.deflate(rx * 0.12),
        k * 1.5708 + 0.42,
        0.72,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = ry * 0.52
          ..color = Colors.white.withValues(alpha: 0.80),
      );
    }
    // 顶片中心凹面
    canvas.drawOval(
      top.deflate(rx * 0.42),
      Paint()..color = Color.lerp(face, Colors.black, 0.16)!,
    );
  }

  /// 牌靴：上半敞口（看得见牌叠），下半前壁（有出牌缝）。
  ///
  /// 之前画成一块斜木板加一张白纸 —— 不像靴，像插了张便条的板子。
  /// 关键是那个**敞口**：内缩一圈的深坑，牌叠沉在坑里，口沿一条亮线
  /// 把壁厚交代清楚。
  void _shoe(Canvas canvas, Offset at, double rot, double sw, double sh) {
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.rotate(rot);

    final box = Rect.fromCenter(center: Offset.zero, width: sw, height: sh);
    final boxR = RRect.fromRectAndRadius(box, const Radius.circular(3));
    _shadow(canvas, boxR);

    // 盒身：深木，左上受光
    canvas.drawRRect(
      boxR,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: const [
            Color(0xFF6E4C2A),
            Color(0xFF3A2614),
            Color(0xFF20150A),
          ],
          stops: const [0, 0.5, 1],
        ).createShader(box),
    );

    // 敞口
    final mouth = Rect.fromLTWH(
      box.left + sw * 0.14,
      box.top + sh * 0.10,
      sw * 0.72,
      sh * 0.50,
    );
    canvas.drawRect(mouth, Paint()..color = const Color(0xFF130C05));

    // 里头那叠牌
    final deckH = mouth.height * 0.88 * fill;
    if (deckH > 2) {
      final deck = Rect.fromLTWH(
        mouth.left + 0.8,
        mouth.bottom - deckH,
        mouth.width - 1.6,
        deckH,
      );
      canvas.drawRect(
        deck,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: const [Color(0xFFF4EFE1), Color(0xFF9D957F)],
          ).createShader(deck),
      );
      final seam = Paint()
        ..strokeWidth = 0.5
        ..color = Colors.black.withValues(alpha: 0.20);
      for (var y = deck.top + 1.8; y < deck.bottom; y += 2.3) {
        canvas.drawLine(Offset(deck.left, y), Offset(deck.right, y), seam);
      }
      // 最上面那张的切口
      canvas.drawLine(
        Offset(deck.left, deck.top + 0.4),
        Offset(deck.right, deck.top + 0.4),
        Paint()
          ..strokeWidth = 0.9
          ..color = Colors.white.withValues(alpha: 0.75),
      );
    }

    // 口沿高光 —— 壁厚全靠这一条
    canvas.drawLine(
      Offset(mouth.left - 1, mouth.top - 0.8),
      Offset(mouth.right + 1, mouth.top - 0.8),
      Paint()
        ..strokeWidth = 1.0
        ..color = Colors.white.withValues(alpha: 0.18),
    );

    // 前壁：正对着灯，比盒身亮一档
    final frontTop = box.top + sh * 0.64;
    final front = Rect.fromLTRB(box.left, frontTop, box.right, box.bottom - 1);
    canvas.drawRect(
      front,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: const [Color(0xFF7A552F), Color(0xFF42290F)],
        ).createShader(front),
    );
    // 金属压条
    canvas.drawRect(
      Rect.fromLTWH(box.left, frontTop - 1.2, sw, 2.0),
      Paint()..color = const Color(0xFFA8905E),
    );
    // 出牌缝
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          box.left + sw * 0.18,
          frontTop + sh * 0.12,
          sw * 0.64,
          sh * 0.09,
        ),
        const Radius.circular(1),
      ),
      Paint()..color = Colors.black.withValues(alpha: 0.72),
    );

    canvas.drawRRect(
      boxR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..color = Colors.black.withValues(alpha: 0.55),
    );
    canvas.restore();
  }

  /// 弃牌盒：敞口直壁，用过的牌（红背）沉在里头。
  ///
  /// 牌靴满的时候它是空的 —— 空也得看得出是「空盒子」而不是一块色块，
  /// 所以内腔、壁厚、口沿高光一个都不能省。
  void _discard(Canvas canvas, Offset at, double rot, double dw, double dh) {
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.rotate(rot);

    final box = Rect.fromCenter(center: Offset.zero, width: dw, height: dh);
    final boxR = RRect.fromRectAndRadius(box, const Radius.circular(3));
    _shadow(canvas, boxR);

    canvas.drawRRect(
      boxR,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: const [
            Color(0xFF5C3F22),
            Color(0xFF2C1C0E),
            Color(0xFF190F06),
          ],
          stops: const [0, 0.55, 1],
        ).createShader(box),
    );

    // 内腔
    final cav = Rect.fromLTWH(
      box.left + dw * 0.17,
      box.top + dh * 0.13,
      dw * 0.66,
      dh * 0.74,
    );
    canvas.drawRect(
      cav,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: const [Color(0xFF0C0704), Color(0xFF1E1409)],
        ).createShader(cav),
    );

    // 已发出的牌，牌背朝上
    final usedH = cav.height * 0.90 * (1 - fill);
    if (usedH > 2) {
      final used = Rect.fromLTWH(
        cav.left + 0.6,
        cav.bottom - usedH,
        cav.width - 1.2,
        usedH,
      );
      canvas.drawRect(
        used,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: const [Color(0xFFA83030), Color(0xFF4E1010)],
          ).createShader(used),
      );
      final seam = Paint()
        ..strokeWidth = 0.5
        ..color = Colors.black.withValues(alpha: 0.26);
      for (var y = used.top + 1.6; y < used.bottom; y += 2.1) {
        canvas.drawLine(Offset(used.left, y), Offset(used.right, y), seam);
      }
    }

    // 口沿高光
    canvas.drawLine(
      Offset(cav.left - 1.2, cav.top - 0.9),
      Offset(cav.right + 1.2, cav.top - 0.9),
      Paint()
        ..strokeWidth = 1.1
        ..color = Colors.white.withValues(alpha: 0.20),
    );
    canvas.drawRRect(
      boxR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..color = Colors.black.withValues(alpha: 0.55),
    );
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = DealerArea.rigHeight;

    // ——— 荷官区那条弧 ———
    // 圆心在区域下方很远处：半径越大弧越平。h*7 这个值让筹码盘两端比
    // 中间低约 7px、牌靴/弃牌盒比中间低约 14px —— 看得出是弧，又不会
    // 把两侧的盒子顶出区域外。
    final arcR = h * 7.0;
    final apexY = h * 0.46; // 弧顶（筹码盘中线）
    final c = Offset(w / 2, apexY + arcR);

    /// 弧上某点：[s] 是沿弧的横向偏移（像素），返回落点和切线角。
    (Offset, double) onArc(double s) {
      final t = s / arcR;
      return (Offset(c.dx + arcR * math.sin(t), c.dy - arcR * math.cos(t)), t);
    }

    // ——— 筹码盘：一段扇环 ———
    final trayW = w * 0.46, trayH = h * 0.46;
    final halfA = (trayW / 2) / arcR;
    final rIn = arcR - trayH / 2; // 靠圆心一侧 = 屏幕上的下边
    final rOut = arcR + trayH / 2; // 远离圆心 = 上边
    final trayPath = _sector(c, rIn, rOut, -halfA, halfA);
    final trayBox = trayPath.getBounds();

    _shadow(
      canvas,
      RRect.fromRectAndRadius(trayBox.deflate(1), const Radius.circular(8)),
    );

    // 外壳：金属，上亮下暗
    canvas.drawPath(
      trayPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: const [
            Color(0xFF6B5E4F),
            Color(0xFF2A231C),
            Color(0xFF17120E),
          ],
          stops: const [0, 0.45, 1],
        ).createShader(trayBox),
    );
    // 内凹：槽底比外壳更暗
    canvas.drawPath(
      _sector(
        c,
        rIn + 2.6,
        rOut - 2.6,
        -halfA + 2.6 / arcR,
        halfA - 2.6 / arcR,
      ),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: const [Color(0xFF100C09), Color(0xFF241D17)],
        ).createShader(trayBox),
    );
    // 顶缘高光
    canvas.drawPath(
      trayPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..color = AppColors.gold.withValues(alpha: 0.46),
    );

    // 六摞筹码，沿弧排开，每摞跟着切线转
    final n = _slots.length;
    final slotW = trayW / (n + 0.45);
    final rx = slotW * 0.40;
    for (var i = 0; i < n; i++) {
      final (p, t) = onArc(-trayW / 2 + slotW * (0.72 + i));
      canvas.save();
      canvas.translate(p.dx, p.dy);
      canvas.rotate(t);
      _stack(canvas, Offset(0, trayH * 0.30), rx, _slots[i], 6);
      canvas.restore();
    }

    // ——— 牌靴（右）与弃牌盒（左）：各自沉在弧上，跟着切线转 ———
    final (pShoe, tShoe) = onArc(w * 0.345);
    _shoe(canvas, pShoe, tShoe, w * 0.15, h * 0.50);

    final (pDrop, tDrop) = onArc(-w * 0.345);
    _discard(canvas, pDrop, tDrop, w * 0.13, h * 0.42);

    // ——— 荷官位：一条同心短弧 + DEALER ———
    // 弧和码盘共用圆心，贴在码盘上沿外侧，自然跟着那条弧走；标字压在弧顶
    // 正上方。两者都压得很淡 —— 它是个位置标记，不是要抢眼的元素。
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: rOut + 5),
      -math.pi / 2 - halfA * 1.55,
      halfA * 3.1,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..color = AppColors.gold.withValues(alpha: 0.20),
    );

    final tp = TextPainter(
      text: TextSpan(
        text: 'DEALER',
        style: TextStyle(
          fontSize: 8.5,
          height: 1,
          letterSpacing: 3.2,
          fontWeight: FontWeight.w700,
          color: AppColors.gold.withValues(alpha: 0.40),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(w / 2 - tp.width / 2, apexY - trayH / 2 - 17));
  }

  @override
  bool shouldRepaint(_DealerPainter old) => (old.fill - fill).abs() > 0.015;
}
