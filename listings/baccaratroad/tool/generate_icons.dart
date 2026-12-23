// 【已停用 —— 2026-12-23】
//
// 从这天起，本包的图标改用运营给的成品图（扑克牌 + 筹码 + 牌桌的那张），
// 不再由这个脚本画。**跑它会把现在的图标覆盖回下面那套圆圈图**，
// 所以加了 --force 守卫。
//
// 留着它不删，是因为下面那段「为什么不画扑克牌」的推理仍然值得看一眼：
// 换图标这个决定是运营拍的，不是因为原来的理由不成立了。真要换回来，
// 跑 `dart run tool/generate_icons.dart --force`，再跑 flutter_launcher_icons。
//
// 成品图的处理方式见 STORE_ASSETS.md「图案说明」。
//
// ────────────────────────────────────────────────────────
//
// 生成 Baccarat Road 的三张图标源图：
//
//   dart run tool/generate_icons.dart --force
//   dart run flutter_launcher_icons
//
// 图案是**一小段大路**：左边一列蓝圈、右边一列红圈，正是路单上
// 「闲家连赢两局，换庄家连赢三局」的样子。
//
// 为什么不画扑克牌、不画「9」、不画筹码：那些是整个赌场品类的通用符号，
// Play 上一抓一大把，而且说不出这个包做了什么。路单是百家乐独有的东西，
// 认得它的人一眼就知道这是什么游戏 —— 也正是这个包真正下了功夫的地方。
//
// 配色用语义三色里的庄红闲蓝，与 app_colors.dart 一致。
//
// 抗锯齿：圆环边缘靠 4 倍超采样后均值缩回来做。
import 'dart:io';
import 'dart:math' as math;

import 'package:image/image.dart';

const int kOutputSize = 1024;
const int kSupersample = 4;
const int kCanvas = kOutputSize * kSupersample;

// 与 lib/theme/app_colors.dart 一一对应。
final ColorRgba8 kFelt = ColorRgba8(0x0E, 0x3B, 0x2E, 0xFF); // 桌布深绿
final ColorRgba8 kPlayer = ColorRgba8(0x2F, 0x7F, 0xD4, 0xFF); // 闲家蓝
final ColorRgba8 kBanker = ColorRgba8(0xD2, 0x3B, 0x3B, 0xFF); // 庄家红

/// 一小段大路：(列, 行, 是否庄家)。
const List<(int, int, bool)> kMarks = [
  (0, 0, false), // 闲
  (0, 1, false), // 闲
  (1, 0, true), // 庄
  (1, 1, true), // 庄
  (1, 2, true), // 庄
];

void main(List<String> args) {
  if (!args.contains('--force')) {
    stderr.writeln(
      '这个脚本已停用：本包图标自 2026-12-23 起改用运营给的成品图。\n'
      '跑它会覆盖掉现在的图标。确实要回到圆圈图标就加 --force。',
    );
    exit(1);
  }
  _write('icon_foreground.png', _art(transparent: true, artRatio: 0.56));
  _write('icon_background.png', _solid(kFelt));
  _write('icon.png', _art(transparent: false, artRatio: 0.64));
  stdout.writeln('✓ icon.png / icon_foreground.png / icon_background.png');
}

Image _solid(ColorRgba8 c) {
  final im = Image(width: kOutputSize, height: kOutputSize, numChannels: 4);
  for (var y = 0; y < kOutputSize; y++) {
    for (var x = 0; x < kOutputSize; x++) {
      im.setPixel(x, y, c);
    }
  }
  return im;
}

/// 画那几个圆环。
///
/// [artRatio] 是图案区域占画布的比例 —— 前景层要小些，因为各家启动器
/// 会按自己的形状裁切，图形必须收在中心安全区内。
Image _art({required bool transparent, required double artRatio}) {
  final big = Image(width: kCanvas, height: kCanvas, numChannels: 4);
  final bg = transparent ? ColorRgba8(0, 0, 0, 0) : kFelt;
  for (var y = 0; y < kCanvas; y++) {
    for (var x = 0; x < kCanvas; x++) {
      big.setPixel(x, y, bg);
    }
  }

  // 2 列 × 3 行的格子。格子是正方形，整体居中。
  const cols = 2, rows = 3;
  final span = kCanvas * artRatio;
  final cellSize = span / rows; // 以行数定格子大小，保证不溢出
  final gridW = cellSize * cols;
  final gridH = cellSize * rows;
  final originX = (kCanvas - gridW) / 2;
  final originY = (kCanvas - gridH) / 2;

  final radius = cellSize * 0.34;
  final thickness = cellSize * 0.115;

  for (final (col, row, isBanker) in kMarks) {
    final cx = originX + cellSize * (col + 0.5);
    final cy = originY + cellSize * (row + 0.5);
    _ring(big, cx, cy, radius, thickness, isBanker ? kBanker : kPlayer);
  }

  return _downscale(big);
}

/// 画一个圆环。逐像素判距离，边缘交给超采样去平滑。
void _ring(Image im, double cx, double cy, double r, double w, ColorRgba8 c) {
  final outer = r + w / 2, inner = r - w / 2;
  final x0 = (cx - outer).floor().clamp(0, kCanvas - 1);
  final x1 = (cx + outer).ceil().clamp(0, kCanvas - 1);
  final y0 = (cy - outer).floor().clamp(0, kCanvas - 1);
  final y1 = (cy + outer).ceil().clamp(0, kCanvas - 1);
  for (var y = y0; y <= y1; y++) {
    final dy = y - cy;
    for (var x = x0; x <= x1; x++) {
      final dx = x - cx;
      final d = math.sqrt(dx * dx + dy * dy);
      if (d <= outer && d >= inner) im.setPixel(x, y, c);
    }
  }
}

/// 4 倍画布均值缩回输出尺寸，每个输出像素恰好是 4×4 块的算术平均。
Image _downscale(Image big) {
  final out = Image(width: kOutputSize, height: kOutputSize, numChannels: 4);
  const n = kSupersample;
  for (var y = 0; y < kOutputSize; y++) {
    for (var x = 0; x < kOutputSize; x++) {
      var r = 0, g = 0, b = 0, a = 0;
      for (var j = 0; j < n; j++) {
        for (var i = 0; i < n; i++) {
          final p = big.getPixel(x * n + i, y * n + j);
          r += p.r.toInt();
          g += p.g.toInt();
          b += p.b.toInt();
          a += p.a.toInt();
        }
      }
      const total = n * n;
      out.setPixel(x, y, ColorRgba8(r ~/ total, g ~/ total, b ~/ total, a ~/ total));
    }
  }
  return out;
}

void _write(String name, Image image) {
  File(name).writeAsBytesSync(encodePng(image));
}
