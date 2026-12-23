import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// 结算铭牌。
///
/// 之前是一条占满屏宽的方框，不管有没有结果都杵在那，结果出来就「啪」地
/// 换一行字 —— 又生硬又占地方。
///
/// 现在：
/// - **空闲和发牌时不画框**，只有一行很淡的提示字，桌面是连续的
/// - **出结果才弹出铭牌**，宽度贴着文字而不是占满一行
/// - 弹出带回弹缩放，同时一道**扫光**从左掠到右
/// - 赢家色做渐变底 + 金色双描边 + 外发光，收尾时发光缓缓退掉
class ResultPlaque extends StatefulWidget {
  const ResultPlaque({
    super.key,
    required this.text,
    required this.color,
    required this.isResult,
  });

  /// 要显示的文字。
  final String text;

  /// 赢家色；空闲态传静音色。
  final Color color;

  /// true = 结算结果（画铭牌），false = 空闲/发牌（只画淡字）。
  final bool isResult;

  @override
  State<ResultPlaque> createState() => _ResultPlaqueState();
}

class _ResultPlaqueState extends State<ResultPlaque>
    with TickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1150),
  );

  /// 空闲态的呼吸。没有它，等玩家下注的那段时间整个屏幕是**完全静止**的 ——
  /// 一张不动的图比一张简陋的图更像没加载完。让提示字缓慢明暗，画面就「活着」。
  late final AnimationController _idle = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat(reverse: true);

  @override
  void initState() {
    super.initState();
    if (widget.isResult) _c.forward(from: 0);
  }

  @override
  void didUpdateWidget(ResultPlaque old) {
    super.didUpdateWidget(old);
    // 文字变了且是结果态 → 重新弹一次
    if (widget.isResult && (old.text != widget.text || !old.isResult)) {
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    _idle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 高度固定，避免结果出现/消失时整页跳动
    return SizedBox(
      height: 44,
      child: Center(child: widget.isResult ? _plaque() : _idleText()),
    );
  }

  Widget _idleText() => AnimatedBuilder(
    animation: _idle,
    builder: (_, _) {
      final t = Curves.easeInOut.transform(_idle.value);
      return Text(
        widget.text,
        style: TextStyle(
          fontSize: 12.5,
          letterSpacing: 2.6,
          fontWeight: FontWeight.w700,
          color: Color.lerp(
            AppColors.mutedText,
            AppColors.gold,
            0.45,
          )!.withValues(alpha: 0.46 + 0.42 * t),
          shadows: [
            Shadow(
              color: AppColors.gold.withValues(alpha: 0.26 * t),
              blurRadius: 9,
            ),
          ],
        ),
      );
    },
  );

  Widget _plaque() => AnimatedBuilder(
    animation: _c,
    builder: (_, _) {
      final t = _c.value;
      // 弹出：0 → 0.34
      final pop = Curves.easeOutBack.transform((t / 0.34).clamp(0.0, 1.0));
      // 扫光：0.22 → 0.72 掠过
      final sweep = ((t - 0.22) / 0.50).clamp(0.0, 1.0);
      // 发光：弹出时最强，之后缓缓退到一个底值
      final glow =
          pop *
          (1 -
              Curves.easeOut.transform(((t - 0.34) / 0.66).clamp(0.0, 1.0)) *
                  0.62);

      return Transform.scale(
        scale: 0.72 + 0.28 * pop,
        child: Opacity(
          opacity: (t / 0.18).clamp(0.0, 1.0),
          child: _body(sweep, glow),
        ),
      );
    },
  );

  Widget _body(double sweep, double glow) {
    final c = widget.color;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Colors.black.withValues(alpha: 0.72),
            Color.lerp(Colors.black, c, 0.34)!,
            Colors.black.withValues(alpha: 0.72),
          ],
          stops: const [0.0, 0.5, 1.0],
        ),
        border: Border.all(
          color: AppColors.gold.withValues(alpha: 0.85),
          width: 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: c.withValues(alpha: 0.42 * glow),
            blurRadius: 22 * glow + 4,
            spreadRadius: 1.5 * glow,
          ),
        ],
      ),
      child: Stack(
        children: [
          // 内侧第二道金线 —— 双描边是赌场铭牌的常见做法
          Positioned.fill(
            child: Container(
              margin: const EdgeInsets.all(2.2),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(19),
                border: Border.all(
                  color: AppColors.gold.withValues(alpha: 0.30),
                  width: 0.8,
                ),
              ),
            ),
          ),
          Text(
            widget.text,
            style: TextStyle(
              fontSize: 13.5,
              letterSpacing: 1.8,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              shadows: [
                Shadow(
                  color: c.withValues(alpha: 0.9),
                  blurRadius: 10 * glow + 2,
                ),
              ],
            ),
          ),
          // 扫光：一条倾斜的亮带掠过
          if (sweep > 0 && sweep < 1)
            Positioned.fill(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: CustomPaint(painter: _SweepPainter(sweep)),
              ),
            ),
        ],
      ),
    );
  }
}

class _SweepPainter extends CustomPainter {
  _SweepPainter(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    // 亮带宽度约为铭牌的三分之一，从左侧画外扫到右侧画外
    final bandW = size.width * 0.34;
    final x = -bandW + (size.width + bandW * 2) * t;
    final rect = Rect.fromLTWH(x, -size.height, bandW, size.height * 3);

    canvas.save();
    // 倾斜，直上直下的光带像扫描线
    canvas.translate(x + bandW / 2, size.height / 2);
    canvas.transform(Matrix4.skewX(-0.42).storage);
    canvas.translate(-(x + bandW / 2), -size.height / 2);

    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          colors: [
            Colors.white.withValues(alpha: 0),
            Colors.white.withValues(alpha: 0.26),
            Colors.white.withValues(alpha: 0),
          ],
          stops: const [0, 0.5, 1],
        ).createShader(rect),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SweepPainter old) => old.t != t;
}
