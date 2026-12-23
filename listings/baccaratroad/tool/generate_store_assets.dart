// 生成 Play Console 需要的商店素材，全部写到 store/ 下：
//
//   dart run tool/generate_store_assets.dart <截图1.png> <截图2.png> ...
//
//   store/icon-512.png         512×512，商店图标（由 icon.png 缩放而来）
//   store/feature-graphic.png  1024×500，特色图
//   store/screenshot-N.png     1200×2400，实机截图补边而成
//
// 为什么截图要补边：实机是 1080×2400（9:20），比 Play 允许的最长边比例 2:1 还要瘦，
// 直接传会被拒。**不要改成裁剪** —— 这个 App 两侧是桌沿，裁掉就破坏了「一张牌桌」
// 的完整感。补边的颜色不写死，而是从截图自身的边缘像素取 —— 桌沿是棕色渐变，
// 写死任何一个值都会在接缝处露出一条边。

import 'dart:io';

import 'package:image/image.dart';

// 与 lib/theme/app_colors.dart 一一对应。
final ColorRgba8 kFelt = ColorRgba8(0x14, 0x70, 0x4F, 0xFF);
final ColorRgba8 kFeltDeep = ColorRgba8(0x0C, 0x50, 0x38, 0xFF);
final ColorRgba8 kSurface = ColorRgba8(0x14, 0x21, 0x1C, 0xFF);
final ColorRgba8 kBorder = ColorRgba8(0x2A, 0x46, 0x3C, 0xFF);
final ColorRgba8 kBanker = ColorRgba8(0xD2, 0x3B, 0x3B, 0xFF);
final ColorRgba8 kPlayer = ColorRgba8(0x2F, 0x7F, 0xD4, 0xFF);
final ColorRgba8 kTie = ColorRgba8(0x2F, 0xA8, 0x66, 0xFF);
final ColorRgba8 kGold = ColorRgba8(0xD9, 0xA4, 0x41, 0xFF);
final ColorRgba8 kChipWhite = ColorRgba8(0xE8, 0xE4, 0xDA, 0xFF);
final ColorRgba8 kChipDark = ColorRgba8(0x23, 0x28, 0x2B, 0xFF);

const int kStoreWidth = 1200;

void main(List<String> args) {
  Directory('store').createSync(recursive: true);
  _icon512();
  _featureGraphic();
  if (args.isEmpty) {
    stdout.writeln('没有传截图路径，只生成了图标与特色图。');
    return;
  }
  for (var i = 0; i < args.length; i++) {
    _padScreenshot(args[i], i + 1);
  }
}

void _icon512() {
  final src = decodePng(File('icon.png').readAsBytesSync());
  if (src == null) {
    stderr.writeln('读不到 icon.png，先跑 tool/generate_icons.dart');
    exitCode = 1;
    return;
  }
  File('store/icon-512.png').writeAsBytesSync(
    encodePng(
      copyResize(
        src,
        width: 512,
        height: 512,
        interpolation: Interpolation.average,
      ),
    ),
  );
  stdout.writeln('  wrote store/icon-512.png');
}

/// 特色图：左边一摞筹码，右边一张路单。
///
/// 画的就是这个 App 的全部内容 —— 下注，然后把结果记到路单上。App 名字里的
/// 「Road」指的就是右边那张图，所以它必须是主角。
///
/// **不放文字**：Play 会在特色图上叠自己的应用名与安装按钮，图里再写一遍标题
/// 只会打架；而且 package:image 只有位图字体，1024 宽下排出来的字又糊又不对齐。
///
/// 全部是圆和矩形，不依赖字体，所以在任何机器上跑出来完全一致。
void _featureGraphic() {
  const w = 1024;
  const h = 500;
  const supersample = 3;
  const cw = w * supersample;
  const ch = h * supersample;

  final image = Image(width: cw, height: ch, numChannels: 4);

  // —— 背景：绒布的竖向渐变，上浅下深 ——
  for (var y = 0; y < ch; y++) {
    final t = y / (ch - 1);
    final c = ColorRgba8(
      (kFelt.r + (kFeltDeep.r - kFelt.r) * t).round(),
      (kFelt.g + (kFeltDeep.g - kFelt.g) * t).round(),
      (kFelt.b + (kFeltDeep.b - kFelt.b) * t).round(),
      0xFF,
    );
    drawLine(image, x1: 0, y1: y, x2: cw - 1, y2: y, color: c);
  }

  // —— 左边：三摞筹码 ——
  // 一摞 = 自下而上叠的椭圆，每片下缘压一道暗缝。和 App 里 DealerArea 的画法同构。
  final stacks = <List<Object>>[
    [cw * 0.105, ch * 0.70, kChipWhite, 7],
    [cw * 0.190, ch * 0.78, kBanker, 5],
    [cw * 0.272, ch * 0.66, kChipDark, 9],
  ];
  for (final s in stacks) {
    final cx = s[0] as double;
    final baseY = s[1] as double;
    final face = s[2] as ColorRgba8;
    final count = s[3] as int;
    final rx = cw * 0.052;
    final ry = rx * 0.34;
    final step = ry * 0.78;
    for (var i = 0; i < count; i++) {
      final cy = baseY - i * step;
      // 片与片之间的暗缝：先画一个略深的同心椭圆，再盖上本片
      fillCircle(
        image,
        x: cx.round(),
        y: (cy + step * 0.45).round(),
        radius: rx.round(),
        color: ColorRgba8(
          (face.r * 0.55).round(),
          (face.g * 0.55).round(),
          (face.b * 0.55).round(),
          0xFF,
        ),
      );
      fillCircle(
        image,
        x: cx.round(),
        y: cy.round(),
        radius: rx.round(),
        color: face,
      );
    }
    // 顶片中心一个凹进去的小圆，筹码才像筹码而不是一摞糖豆
    fillCircle(
      image,
      x: cx.round(),
      y: (baseY - (count - 1) * step).round(),
      radius: (rx * 0.42).round(),
      color: ColorRgba8(
        (face.r * 0.80).round(),
        (face.g * 0.80).round(),
        (face.b * 0.80).round(),
        0xFF,
      ),
    );
  }

  // —— 右边：路单面板 ——
  final panelL = cw * 0.40;
  final panelT = ch * 0.14;
  final panelR = cw * 0.955;
  final panelB = ch * 0.86;
  fillRect(
    image,
    x1: panelL.round(),
    y1: panelT.round(),
    x2: panelR.round(),
    y2: panelB.round(),
    radius: (ch * 0.045).round(),
    color: kSurface,
  );

  // 格线
  const cols = 11;
  const rows = 6;
  final cellW = (panelR - panelL) / cols;
  final cellH = (panelB - panelT) / rows;
  for (var c = 1; c < cols; c++) {
    final x = panelL + c * cellW;
    drawLine(
      image,
      x1: x.round(),
      y1: panelT.round(),
      x2: x.round(),
      y2: panelB.round(),
      color: kBorder,
      thickness: supersample.toDouble(),
    );
  }
  for (var r = 1; r < rows; r++) {
    final y = panelT + r * cellH;
    drawLine(
      image,
      x1: panelL.round(),
      y1: y.round(),
      x2: panelR.round(),
      y2: y.round(),
      color: kBorder,
      thickness: supersample.toDouble(),
    );
  }

  // 大路：一列一列往下长，换边才换列。这是真实的记录方式，不是随机撒点。
  // 下面这串是一靴里很典型的走势：两条长龙夹着几段单跳。
  const runs = <List<int>>[
    [0, 4], [1, 1], [0, 1], [1, 3], [0, 2],
    [1, 1], [0, 1], [1, 1], [0, 5], [1, 2],
  ];
  final dotR = (cellW * 0.30).round();
  var col = 0;
  for (final run in runs) {
    final side = run[0];
    final len = run[1];
    for (var i = 0; i < len && i < rows; i++) {
      final cx = panelL + col * cellW + cellW / 2;
      final cy = panelT + i * cellH + cellH / 2;
      drawCircle(
        image,
        x: cx.round(),
        y: cy.round(),
        radius: dotR,
        color: side == 0 ? kPlayer : kBanker,
      );
      // 空心圈画粗一点，缩到 1024 宽之后才看得见
      drawCircle(
        image,
        x: cx.round(),
        y: cy.round(),
        radius: dotR - supersample,
        color: side == 0 ? kPlayer : kBanker,
      );
    }
    col++;
    if (col >= cols) break;
  }

  // 一处和局：在第 3 列第 1 行划一道绿斜线，这是赌场画法
  final tx = panelL + 2 * cellW + cellW / 2;
  final ty = panelT + cellH / 2;
  drawLine(
    image,
    x1: (tx - dotR).round(),
    y1: (ty + dotR).round(),
    x2: (tx + dotR).round(),
    y2: (ty - dotR).round(),
    color: kTie,
    thickness: supersample * 1.6,
  );

  // —— 一圈很淡的金线，把整张图收住 ——
  final inset = (ch * 0.028).round();
  drawRect(
    image,
    x1: inset,
    y1: inset,
    x2: cw - inset,
    y2: ch - inset,
    radius: (ch * 0.05).round(),
    color: ColorRgba8(kGold.r.toInt(), kGold.g.toInt(), kGold.b.toInt(), 0x66),
    thickness: supersample * 1.2,
  );

  final out = copyResize(
    image,
    width: w,
    height: h,
    interpolation: Interpolation.average,
  );
  // 特色图不能带 alpha 通道，带透明的 Play 直接拒收。超采样需要 4 通道作画，
  // 落盘前转成 24 位。
  File('store/feature-graphic.png')
      .writeAsBytesSync(encodePng(out.convert(numChannels: 3)));
  stdout.writeln("  wrote store/feature-graphic.png  ($w×$h, 24-bit)");
}

/// 把 1080 宽的实机截图补成 1200 宽。
///
/// 补边色不写死：从截图左右两列像素取平均。这个 App 的边缘是棕色桌沿且带渐变，
/// 写死任何一个值都会在接缝处露出一条边；按行取色则每一行都严丝合缝。
void _padScreenshot(String path, int index) {
  final src = decodePng(File(path).readAsBytesSync());
  if (src == null) {
    stderr.writeln('读不到 $path，跳过');
    exitCode = 1;
    return;
  }
  if (src.width >= kStoreWidth) {
    stderr.writeln('$path 宽 ${src.width} ≥ $kStoreWidth，无需补边，跳过');
    return;
  }
  final pad = (kStoreWidth - src.width) ~/ 2;
  final out = Image(width: kStoreWidth, height: src.height, numChannels: 4);

  for (var y = 0; y < src.height; y++) {
    final left = src.getPixel(0, y);
    final right = src.getPixel(src.width - 1, y);
    drawLine(
      out,
      x1: 0,
      y1: y,
      x2: pad,
      y2: y,
      color: ColorRgba8(
          left.r.toInt(), left.g.toInt(), left.b.toInt(), 0xFF),
    );
    drawLine(
      out,
      x1: pad + src.width - 1,
      y1: y,
      x2: kStoreWidth - 1,
      y2: y,
      color: ColorRgba8(
          right.r.toInt(), right.g.toInt(), right.b.toInt(), 0xFF),
    );
  }
  compositeImage(out, src, dstX: pad, dstY: 0);

  final name = 'store/screenshot-$index.png';
  File(name).writeAsBytesSync(encodePng(out.convert(numChannels: 3)));
  stdout.writeln('  wrote $name  (${out.width}×${out.height})');
}
