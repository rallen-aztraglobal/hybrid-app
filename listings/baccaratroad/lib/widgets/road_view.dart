import 'package:flutter/material.dart';

import '../logic/baccarat.dart' show Outcome;
import '../logic/roadmap.dart';
import '../theme/app_colors.dart';

/// 路单视图：左边珠盘路，右边大路。可横向滚动。
///
/// 画法沿用赌场惯例，不自创：
/// - 珠盘路是**实心圆**，庄红闲蓝和绿
/// - 大路是**空心圈**，庄红闲蓝；和局在格子上划一道绿斜线，
///   同一格多次和局就在斜线旁标数字
class RoadView extends StatelessWidget {
  const RoadView({super.key, required this.results});

  final List<Outcome> results;

  @override
  Widget build(BuildContext context) {
    const cell = 21.0;

    // 外壳带标题条 —— 没有标题的时候，开局那片空网格看着像个没加载出来的
    // 占位框。标题条一加，它立刻变成「这是记录区，还没有记录」。
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(11),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.black.withValues(alpha: 0.30),
            Colors.black.withValues(alpha: 0.48),
          ],
        ),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.22)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.30),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _header(results.length),
          SizedBox(height: cell * kRoadRows + 1, child: _grids(cell)),
        ],
      ),
    );
  }

  /// 标题条：左边两个路单的名字，右边这靴打了多少局。
  Widget _header(int hands) => Container(
    height: 22,
    padding: const EdgeInsets.symmetric(horizontal: 9),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: 0.34),
      border: Border(
        bottom: BorderSide(color: AppColors.gold.withValues(alpha: 0.20)),
      ),
    ),
    child: Row(
      children: [
        Text(
          'BEAD PLATE',
          style: TextStyle(
            fontSize: 8.5,
            letterSpacing: 1.3,
            fontWeight: FontWeight.w700,
            color: AppColors.gold.withValues(alpha: 0.62),
          ),
        ),
        const Spacer(),
        Text(
          'BIG ROAD',
          style: TextStyle(
            fontSize: 8.5,
            letterSpacing: 1.3,
            fontWeight: FontWeight.w700,
            color: AppColors.gold.withValues(alpha: 0.62),
          ),
        ),
        const Spacer(),
        Text(
          '$hands ${hands == 1 ? "HAND" : "HANDS"}',
          style: TextStyle(
            fontSize: 8.5,
            letterSpacing: 1.0,
            fontWeight: FontWeight.w700,
            color: AppColors.mutedText.withValues(alpha: 0.85),
          ),
        ),
      ],
    ),
  );

  Widget _grids(double cell) {
    final road = BigRoad();
    for (final o in results) {
      road.add(o);
    }
    final bead = beadPlate(results);

    return LayoutBuilder(
      builder: (context, box) {
        // 珠盘路固定占左侧 1/3，大路占其余 —— 和赌场显示屏的比例接近。
        final beadW = (box.maxWidth * 0.32).floorToDouble();
        final roadW = box.maxWidth - beadW - 1;

        // 至少铺满可见宽度：不足就补空格子，空网格也要有格线，
        // 否则开局只有一两个点时会是一根悬空的黑条。
        // 用 floor 而不是 ceil：reverse 的滚动视图会把超出可视宽度的部分
        // 从**左边**裁掉，ceil 多出来的那一点正好切掉第 0 列半个圈。
        // 只有真实结果超过可视列数时才让它溢出（那时靠滚动看，裁左边是对的）。
        final beadCols = ((beadW / cell).floor()).clamp(1, 99);
        final roadCols = ((roadW / cell).floor()).clamp(1, 99);
        final beadUsed = bead.isEmpty ? 0 : bead.last.col + 1;
        final roadUsed = road.columnCount;

        return Row(
          children: [
            SizedBox(
              width: beadW,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                reverse: true,
                child: CustomPaint(
                  size: Size(
                    (beadUsed > beadCols ? beadUsed : beadCols) * cell,
                    cell * kRoadRows,
                  ),
                  painter: _BeadPainter(bead, cell),
                ),
              ),
            ),
            Container(width: 1, color: AppColors.gold.withValues(alpha: 0.18)),
            SizedBox(
              width: roadW,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                reverse: true,
                child: CustomPaint(
                  size: Size(
                    (roadUsed > roadCols ? roadUsed : roadCols) * cell,
                    cell * kRoadRows,
                  ),
                  painter: _BigRoadPainter(road, cell),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

Color _colorOf(Outcome o) => switch (o) {
  Outcome.player => AppColors.player,
  Outcome.banker => AppColors.banker,
  Outcome.tie => AppColors.tie,
};

/// 珠盘路：实心圆。
class _BeadPainter extends CustomPainter {
  _BeadPainter(this.cells, this.cell);
  final List<BeadCell> cells;
  final double cell;

  @override
  void paint(Canvas canvas, Size size) {
    _grid(canvas, size, cell);
    final p = Paint()..style = PaintingStyle.fill;
    for (final c in cells) {
      p.color = _colorOf(c.outcome);
      canvas.drawCircle(
        Offset(c.col * cell + cell / 2, c.row * cell + cell / 2),
        cell * 0.33,
        p,
      );
    }
  }

  @override
  bool shouldRepaint(_BeadPainter old) => old.cells.length != cells.length;
}

/// 大路：空心圈 + 和局斜线。
class _BigRoadPainter extends CustomPainter {
  _BigRoadPainter(this.road, this.cell);
  final BigRoad road;
  final double cell;

  @override
  void paint(Canvas canvas, Size size) {
    _grid(canvas, size, cell);
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final slash = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = AppColors.tie
      ..strokeCap = StrokeCap.round;

    for (final c in road.cells) {
      final cx = c.col * cell + cell / 2;
      final cy = c.row * cell + cell / 2;
      ring.color = _colorOf(c.outcome);
      canvas.drawCircle(Offset(cx, cy), cell * 0.30, ring);

      if (c.ties > 0) {
        // 和局：格子上一道绿斜线（左下 → 右上），这是赌场的画法。
        final r = cell * 0.34;
        canvas.drawLine(Offset(cx - r, cy + r), Offset(cx + r, cy - r), slash);

        // 同一格多次和局，标个数字。
        if (c.ties > 1) {
          final tp = TextPainter(
            text: TextSpan(
              text: '${c.ties}',
              style: const TextStyle(
                fontSize: 8,
                height: 1,
                fontWeight: FontWeight.w700,
                color: AppColors.tie,
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          tp.paint(canvas, Offset(cx + cell * 0.10, cy - cell * 0.46));
        }
      }
    }
  }

  @override
  bool shouldRepaint(_BigRoadPainter old) =>
      old.road.cells.length != road.cells.length ||
      (old.road.cells.isNotEmpty &&
          road.cells.isNotEmpty &&
          old.road.cells.last.ties != road.cells.last.ties);
}

/// 画底层格线。空网格也要有线 —— 赌场显示屏就是一张永远在的格子，
/// 结果只是往上面落点。没有线的话开局会是一片空黑。
void _grid(Canvas canvas, Size size, double cell) {
  final p = Paint()
    ..color = AppColors.gold.withValues(alpha: 0.07)
    ..strokeWidth = 0.7;
  for (var x = cell; x < size.width; x += cell) {
    canvas.drawLine(Offset(x, 0), Offset(x, size.height), p);
  }
  for (var y = cell; y < size.height; y += cell) {
    canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
  }
}
