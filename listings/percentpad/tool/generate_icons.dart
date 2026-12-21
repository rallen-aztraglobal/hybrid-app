// 生成 PercentPad 的三张图标源图：
//
//   dart run tool/generate_icons.dart
//   dart run flutter_launcher_icons
//
// 图案是**一块扇形被切出来的圆盘** —— 整个圆是「全部」，着色的那一块是
// 「其中的百分之多少」。这正是这个 App 的全部内容。
//
// 为什么不直接画一个「%」符号：那是这一类工具的通用符号，Play 上一搜一大把，
// 而且它只说「和百分比有关」，说不出「一部分占整体多少」。扇形一眼就把
// 「部分 / 整体」这个关系画出来了，48dp 下也认得出。
//
// 切出来的比例刻意不是 50%（用 65%），否则会被看成「一半」而不是「某个百分比」。
//
// 抗锯齿：圆和扇形的边缘靠 4 倍超采样后均值缩回来做，package:image 自己不给这个。
import 'dart:io';
import 'dart:math' as math;

import 'package:image/image.dart';

const int kOutputSize = 1024;
const int kSupersample = 4;
const int kCanvas = kOutputSize * kSupersample;

/// 着色的那一块占整圆的比例。不要改成 0.5。
const double kFilledFraction = 0.65;

// 与 lib/theme/app_colors.dart 一一对应。
final ColorRgba8 kBackground = ColorRgba8(0xF5, 0xF4, 0xF8, 0xFF);
final ColorRgba8 kAccent = ColorRgba8(0x7C, 0x3A, 0xED, 0xFF); // 靛紫：算出来的那部分
final ColorRgba8 kIdle = ColorRgba8(0xDD, 0xD9, 0xE6, 0xFF); // 浅灰：剩下的部分

void main() {
  _write('icon_foreground.png', _art(transparent: true, artRatio: 0.58));
  _write('icon_background.png', _solid(kBackground));
  _write('icon.png', _art(transparent: false, artRatio: 0.66));
  stdout.writeln('✓ icon.png / icon_foreground.png / icon_background.png');
}

/// 纯色图，用作自适应图标的背景层。
Image _solid(ColorRgba8 c) {
  final im = Image(width: kOutputSize, height: kOutputSize, numChannels: 4);
  for (var y = 0; y < kOutputSize; y++) {
    for (var x = 0; x < kOutputSize; x++) {
      im.setPixel(x, y, c);
    }
  }
  return im;
}

/// 画圆盘与扇形。
///
/// [transparent] 为真时不铺底色（自适应图标的前景层要透明）。
/// [artRatio] 是圆盘直径占画布边长的比例 —— 前景层要小一些，因为各家启动器
/// 会按自己的形状裁切，图形必须收在中心安全区内。
Image _art({required bool transparent, required double artRatio}) {
  // 先在 4 倍画布上画硬边，再均值缩回去，边缘就有抗锯齿了。
  final big = Image(width: kCanvas, height: kCanvas, numChannels: 4);

  final bg = transparent ? ColorRgba8(0, 0, 0, 0) : kBackground;
  for (var y = 0; y < kCanvas; y++) {
    for (var x = 0; x < kCanvas; x++) {
      big.setPixel(x, y, bg);
    }
  }

  final cx = kCanvas / 2.0;
  final cy = kCanvas / 2.0;
  final radius = kCanvas * artRatio / 2.0;

  // 扇形的起止角。从 12 点开始顺时针扫 kFilledFraction 圈。
  // 屏幕坐标 y 向下，所以 12 点方向是 -π/2。
  const start = -math.pi / 2;
  final sweep = 2 * math.pi * kFilledFraction;

  for (var y = 0; y < kCanvas; y++) {
    final dy = y - cy;
    for (var x = 0; x < kCanvas; x++) {
      final dx = x - cx;
      final dist = math.sqrt(dx * dx + dy * dy);
      if (dist > radius) continue;

      // 该点相对圆心的角度，归一化到 [start, start + 2π)。
      var a = math.atan2(dy, dx);
      var rel = a - start;
      while (rel < 0) {
        rel += 2 * math.pi;
      }
      while (rel >= 2 * math.pi) {
        rel -= 2 * math.pi;
      }

      big.setPixel(x, y, rel < sweep ? kAccent : kIdle);
    }
  }

  return _downscale(big);
}

/// 4 倍画布均值缩回输出尺寸。自己写而不用 copyResize，是为了保证
/// 每个输出像素恰好是 4×4 块的算术平均 —— 这是抗锯齿效果可预期的前提。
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
