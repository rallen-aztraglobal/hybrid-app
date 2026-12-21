import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../logic/baccarat.dart' as bac;
import '../theme/app_colors.dart';

/// 一张会翻面的扑克牌。
///
/// 动画按**人翻牌**的节奏分四段，而不是一个匀速的 Y 轴旋转 ——
/// 匀速转起来像电子看板，不像有人在发牌：
///
/// | 段 | 时间 | 发生什么 |
/// | --- | --- | --- |
/// | 滑入 | 0 → .16 | 牌背朝上从牌靴方向滑到位，末尾有一点点过冲再回弹 |
/// | **停顿** | .16 → .30 | 什么都不做。这一停是关键 —— 牌落定到伸手去翻之间，总有一拍 |
/// | 掀起 | .30 → .52 | 牌被捏起来：轻微放大、抬起、阴影变深，还没转多少 |
/// | 翻转 | .52 → 1 | 转过去落定，带一点 Z 轴摆动，不是绕死轴转 |
///
/// 每张牌有自己的 [delay]，四张牌按 闲庄闲庄 依次落下。
const Map<bac.Suit, String> kSuitGlyph = {
  bac.Suit.spades: '♠',
  bac.Suit.hearts: '♥',
  bac.Suit.diamonds: '♦',
  bac.Suit.clubs: '♣',
};

class PlayingCard extends StatefulWidget {
  const PlayingCard({
    super.key,
    required this.card,
    required this.delay,
    this.width = 48,
  });

  /// null 表示这个位置还没发牌，画成空位。
  final bac.Card? card;

  /// 入场延迟，用来做依次发牌。
  final Duration delay;

  final double width;

  /// 单张牌从滑入到落定的总时长。
  static const Duration duration = Duration(milliseconds: 1180);

  @override
  State<PlayingCard> createState() => _PlayingCardState();
}

class _PlayingCardState extends State<PlayingCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: PlayingCard.duration,
  );

  @override
  void initState() {
    super.initState();
    if (widget.card != null) _start();
  }

  @override
  void didUpdateWidget(PlayingCard old) {
    super.didUpdateWidget(old);
    if (widget.card != null && old.card != widget.card) {
      _c.value = 0;
      _start();
    } else if (widget.card == null) {
      _c.value = 0;
    }
  }

  void _start() {
    Future<void>.delayed(widget.delay, () {
      if (mounted) _c.forward(from: 0);
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// 把 [t] 从 [a,b] 区间映射到 0–1，区间外截断。
  double _seg(double t, double a, double b) =>
      ((t - a) / (b - a)).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final h = widget.width * 1.45;
    if (widget.card == null) {
      return _Slot(width: widget.width, height: h);
    }

    return AnimatedBuilder(
      animation: _c,
      builder: (_, _) {
        final t = _c.value;

        // ① 滑入：从右上方（牌靴）过来，末尾一点回弹
        final slideRaw = _seg(t, 0, 0.16);
        final slide = Curves.easeOutBack.transform(slideRaw);
        final appear = Curves.easeOut.transform(_seg(t, 0, 0.10));

        // ② 停顿段落在 .16–.30，这里不需要算任何东西 —— 它的存在就是全部意义

        // ③ 掀起：捏起牌的那一下，放大 + 抬高 + 阴影变重
        final liftRaw = _seg(t, 0.30, 0.52);
        final lift = Curves.easeOutSine.transform(liftRaw);

        // ④ 翻转：慢起、中段快、尾部缓收
        final flipRaw = _seg(t, 0.52, 1.0);
        final flip = Curves.easeInOutCubic.transform(flipRaw);

        // 落定时把放大收回去
        final settle = Curves.easeOutCubic.transform(_seg(t, 0.78, 1.0));
        final scale = 1 + 0.085 * lift * (1 - settle);
        final rise = -7.0 * lift * (1 - settle);

        // Z 轴摆动：翻的过程中略歪一点再正回来，去掉机械感
        final wobble = math.sin(flip * math.pi) * 0.055 * (1 - settle * 0.6);

        final angle = (1 - flip) * math.pi; // π → 0
        final showFace = angle < math.pi / 2;

        return Opacity(
          opacity: appear,
          child: Transform.translate(
            offset: Offset((1 - slide) * 30, (1 - slide) * -16 + rise),
            child: Transform.rotate(
              angle: wobble,
              child: Transform.scale(
                scale: scale,
                child: Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, 0.0014) // 透视，否则翻转是平的
                    ..rotateY(angle),
                  child: showFace
                      ? _Face(
                          card: widget.card!,
                          width: widget.width,
                          height: h,
                          elevation: lift * (1 - settle),
                        )
                      : Transform(
                          alignment: Alignment.center,
                          transform: Matrix4.identity()..rotateY(math.pi),
                          child: _Back(
                            width: widget.width,
                            height: h,
                            elevation: lift * (1 - settle),
                          ),
                        ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// 牌被抬起时阴影变大变散 —— 这是「离开桌面」最直接的视觉线索。
List<BoxShadow> _shadow(double elevation) => [
  BoxShadow(
    color: Colors.black.withValues(alpha: 0.40 + 0.22 * elevation),
    blurRadius: 5 + 11 * elevation,
    offset: Offset(0, 2 + 6 * elevation),
  ),
];

class _Slot extends StatelessWidget {
  const _Slot({required this.width, required this.height});
  final double width;
  final double height;

  @override
  // 空位要**退到背景里**。原来是一块实底 + 描边的方格，三个并排时
  // 整个牌区看着像没填数据的线框图。现在只留一道极淡的内凹感：
  // 有牌时才有东西，没牌时只是桌面上一块略深的印子。
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: Colors.white.withValues(alpha: 0.045)),
    ),
  );
}

/// 牌背：深红底 + 细网格，赌场牌背的常见样式。
class _Back extends StatelessWidget {
  const _Back({
    required this.width,
    required this.height,
    required this.elevation,
  });
  final double width;
  final double height;
  final double elevation;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(6),
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF8E2222), Color(0xFF5E1414)],
      ),
      border: Border.all(color: AppColors.gold.withValues(alpha: 0.5)),
      boxShadow: _shadow(elevation),
    ),
    // 网格纹理是故意画到牌面之外的（这样四角也铺满），所以必须裁剪，
    // 否则斜线会跑到牌外面去。
    clipBehavior: Clip.antiAlias,
    child: CustomPaint(painter: _BackPattern()),
  );
}

class _BackPattern extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = Colors.white.withValues(alpha: 0.10)
      ..strokeWidth = 0.7;
    const step = 6.0;
    for (var x = -size.height; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x + size.height, size.height), p);
      canvas.drawLine(Offset(x + size.height, 0), Offset(x, size.height), p);
    }
  }

  @override
  bool shouldRepaint(_BackPattern old) => false;
}

/// 牌面。
///
/// **为什么不画标准点位**：真牌的点位版式是给扑克尺寸设计的。这里一张牌
/// 只有 48 逻辑像素宽（手牌区每侧约 177px，要放三张），7 个点位加两个角标
/// 塞进去会糊成一团，角标还会压在点位上。试过，难看。
///
/// 所以按这个尺寸该有的样子设计：**左上角标读点数，中央一个大花色认花色**。
/// 质感靠纸面渐变、内缘高光和投影，不靠堆元素。
class _Face extends StatelessWidget {
  const _Face({
    required this.card,
    required this.width,
    required this.height,
    required this.elevation,
  });

  final bac.Card card;
  final double width;
  final double height;
  final double elevation;

  @override
  Widget build(BuildContext context) {
    final red = card.suit == bac.Suit.hearts || card.suit == bac.Suit.diamonds;
    final ink = red ? AppColors.cardRed : AppColors.cardBlack;
    final glyph = kSuitGlyph[card.suit]!;

    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        // 纸不是纯色 —— 一点斜向渐变就能让它脱离「色块」
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFFDF7), AppColors.cardFace, Color(0xFFEDE8DA)],
          stops: [0.0, 0.55, 1.0],
        ),
        boxShadow: _shadow(elevation),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          // 内缘高光，做出纸张厚度
          Positioned.fill(
            child: Container(
              margin: const EdgeInsets.all(0.6),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(5.4),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.78),
                  width: 0.7,
                ),
              ),
            ),
          ),
          // 中央花色：**整个放在牌内**。之前设成 0.72 倍宽又往右下偏出边界，
          // 被圆角裁掉一块，看起来像半截色块。
          Align(
            alignment: const Alignment(0.12, 0.42),
            child: Text(
              glyph,
              style: TextStyle(fontSize: width * 0.46, height: 1, color: ink),
            ),
          ),
          // 左上角标：点数 + 小花色
          Positioned(
            left: width * 0.08,
            top: height * 0.045,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  card.label,
                  style: TextStyle(
                    fontSize: width * 0.36,
                    height: 0.92,
                    fontWeight: FontWeight.w800,
                    color: ink,
                  ),
                ),
                Text(
                  glyph,
                  style: TextStyle(
                    fontSize: width * 0.22,
                    height: 1,
                    color: ink,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
