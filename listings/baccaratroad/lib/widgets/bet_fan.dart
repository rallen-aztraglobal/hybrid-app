import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../logic/baccarat.dart' show Bet;
import '../theme/app_colors.dart';
import 'casino_chip.dart';

/// 扇形下注区。
///
/// 看过真实百家乐 App 才改的：它们的下注区**不是三个并排方块**，而是从
/// 牌桌中心辐射出来的三个楔形 —— PLAYER 在左、TIE 居中、BANKER 在右，
/// 楔块上印着赔率。这个形状本身就是「这是百家乐桌」最强的视觉信号，
/// 比任何渐变和阴影都管用。
///
/// 命中判定用 [Path.contains]，所以点击范围和看到的楔形**完全一致** ——
/// 用矩形去近似会出现「明明点在 TIE 上却下到 BANKER」。
class BetFan extends StatelessWidget {
  const BetFan({
    super.key,
    required this.selected,
    required this.stake,
    required this.commission,
    required this.onPick,
  });

  final Bet? selected;
  final int stake;
  final bool commission;
  final void Function(Bet) onPick;

  /// 张角（度）。0°=右，90°=正下。总共 60°，中间 TIE 占 17°。
  static const double _from = 60, _to = 120;
  static const double _tieHalf = 8.5;

  /// **半径按控件高度算，不是宽度。** 用宽度算的话，一个 158px 高、
  /// 365px 宽的控件会得到 400 多像素的半径，楔块直接撑出屏幕。
  ///
  /// 圆心抬到控件上方约 1.3 倍高处 —— 比原来近了一截，所以外弧的下垂
  /// 更明显、楔块的收敛更像真牌桌上那块印刷区；圆心太近会成尖角，
  /// 太远就退化成矩形。外半径乘 sin(30°) 正好吃满可用宽度，再大就要被
  /// clipRect 切掉楔块外角。
  static const double _cyRatio = -1.28;
  static const double _rInner = 1.33;
  static const double _rOuter = 2.28;

  static ({Offset c, double ri, double ro}) _geo(Size s) => (
    c: Offset(s.width / 2, s.height * _cyRatio),
    ri: s.height * _rInner,
    ro: s.height * _rOuter,
  );

  /// 某个下注区对应的角度范围。角度以度为单位，0°=右，90°=下。
  static (double, double) _span(Bet b) => switch (b) {
    // PLAYER 在左 → 大角度那一侧
    Bet.player => (90 + _tieHalf, _to),
    Bet.tie => (90 - _tieHalf, 90 + _tieHalf),
    Bet.banker => (_from, 90 - _tieHalf),
  };

  static Path wedgePath(Size s, Bet b) {
    final g = _geo(s);
    final (a0, a1) = _span(b);
    const k = math.pi / 180;
    return Path()
      ..moveTo(
        g.c.dx + math.cos(a0 * k) * g.ri,
        g.c.dy + math.sin(a0 * k) * g.ri,
      )
      ..arcTo(
        Rect.fromCircle(center: g.c, radius: g.ri),
        a0 * k,
        (a1 - a0) * k,
        false,
      )
      ..lineTo(
        g.c.dx + math.cos(a1 * k) * g.ro,
        g.c.dy + math.sin(a1 * k) * g.ro,
      )
      ..arcTo(
        Rect.fromCircle(center: g.c, radius: g.ro),
        a1 * k,
        (a0 - a1) * k,
        false,
      )
      ..close();
  }

  /// 楔块的中心点，用来摆文字和筹码。
  static Offset wedgeCenter(Size s, Bet b, {double t = 0.52}) {
    final g = _geo(s);
    final (a0, a1) = _span(b);
    final a = (a0 + a1) / 2 * math.pi / 180;
    final r = g.ri + (g.ro - g.ri) * t;
    return Offset(g.c.dx + math.cos(a) * r, g.c.dy + math.sin(a) * r);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final size = Size(box.maxWidth, box.maxHeight);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) {
            for (final b in [Bet.tie, Bet.player, Bet.banker]) {
              if (wedgePath(size, b).contains(d.localPosition)) {
                onPick(b);
                return;
              }
            }
          },
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _FanPainter(
                    selected: selected,
                    commission: commission,
                  ),
                ),
              ),
              // 已下的筹码摞，摆在选中楔块的中心
              if (selected != null && stake > 0)
                Builder(
                  builder: (_) {
                    final p = wedgeCenter(size, selected!, t: 0.86);
                    return Positioned(
                      left: p.dx - 16,
                      top: p.dy - 20,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ChipStack(amount: stake, chipSize: 26),
                          const SizedBox(height: 2),
                          Text(
                            '$stake',
                            style: const TextStyle(
                              fontSize: 12,
                              height: 1,
                              fontWeight: FontWeight.w800,
                              color: AppColors.gold,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
            ],
          ),
        );
      },
    );
  }
}

class _FanPainter extends CustomPainter {
  _FanPainter({required this.selected, required this.commission});

  final Bet? selected;
  final bool commission;

  static Color _colorOf(Bet b) => switch (b) {
    Bet.player => AppColors.player,
    Bet.tie => AppColors.tie,
    Bet.banker => AppColors.banker,
  };

  static String _labelOf(Bet b) => switch (b) {
    Bet.player => 'PLAYER',
    Bet.tie => 'TIE',
    Bet.banker => 'BANKER',
  };

  String _oddsOf(Bet b) => switch (b) {
    Bet.player => 'x1',
    Bet.tie => 'x8',
    Bet.banker => commission ? 'x0.95' : 'x1',
  };

  void _text(
    Canvas c,
    String s,
    Offset at,
    double size,
    Color color, {
    FontWeight w = FontWeight.w800,
    double letter = 1.4,
    double a = 1,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(
          fontSize: size,
          height: 1,
          letterSpacing: letter,
          fontWeight: w,
          color: color.withValues(alpha: a),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, at - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    for (final b in [Bet.player, Bet.tie, Bet.banker]) {
      final path = BetFan.wedgePath(size, b);
      final col = _colorOf(b);
      final on = selected == b;

      // 楔块底：选中时上色，平时是深色毡面上的一块印刷区
      canvas.drawPath(
        path,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: on
                ? [col.withValues(alpha: 0.52), col.withValues(alpha: 0.22)]
                : [col.withValues(alpha: 0.16), col.withValues(alpha: 0.06)],
          ).createShader(Offset.zero & size),
      );

      // 轮廓
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = on ? 2.4 : 1.2
          ..color = on ? col : col.withValues(alpha: 0.55),
      );

      // 选中时的外发光
      if (on) {
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 7
            ..color = col.withValues(alpha: 0.30)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
        );
      }

      // 文字：名字在上、赔率在下，都沿楔块中线
      final cName = BetFan.wedgeCenter(size, b, t: 0.34);
      final cOdds = BetFan.wedgeCenter(size, b, t: 0.62);
      final big = b == Bet.tie ? 15.0 : 17.0;
      _text(canvas, _labelOf(b), cName, big, on ? Colors.white : col);
      _text(
        canvas,
        _oddsOf(b),
        cOdds,
        12.5,
        on ? Colors.white : AppColors.gold,
        w: FontWeight.w700,
        letter: 0.6,
        a: on ? 0.95 : 0.72,
      );
    }
  }

  @override
  bool shouldRepaint(_FanPainter old) =>
      old.selected != selected || old.commission != commission;
}
