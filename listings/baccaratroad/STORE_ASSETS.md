# Store assets — Baccarat Road

## 现成的文件

全部在 `store/` 下，可以直接传 Play Console：

| 文件 | 尺寸 | 用途 |
| --- | --- | --- |
| `store/icon-512.png` | 512×512 | 商店图标（Hi-res icon） |
| `store/feature-graphic.png` | 1024×500，24 位无 alpha | 特色图（Feature graphic） |
| `store/screenshot-1.png` | 1200×2400 | 手机截图 —— 一局结算：手牌、BANKER WINS 铭牌、路单 |
| `store/screenshot-2.png` | 1200×2400 | 手机截图 —— 规则页，首屏是「Play money only」 |
| `store/privacy-policy.html` | — | 隐私政策页，**部署用**（不是传 Console 的素材） |
| `store/adjust-events.csv` | — | 7 个 Adjust 事件 token，供渠道中台 Console 上传 |

`store/raw/` 是补边之前的原始实机截图，**不要传那些**（1080 宽，比例不合规）。

## 重新生成

```bash
cd listings/baccaratroad
# 图标不在这里生成了，见下面「图案说明」。只有改了三张源图才需要跑这句：
dart run flutter_launcher_icons            # 渲染成 Android 各档 mipmap 资源
dart run tool/generate_store_assets.dart store/raw/shot-1.png store/raw/shot-2.png
```

`generate_store_assets.dart` 是纯几何绘制，不依赖字体，在任何机器上跑出来完全一致。

## 三条硬规矩（脚本里已处理，改脚本时别破坏）

1. **截图必须补边到 1200 宽。** 实机是 1080×2400（9:20），比 Play 允许的最长边
   比例 **2:1** 还要瘦，直接传会被拒。
   **补边色不写死，从截图自身左右两列像素逐行取。** 这个 App 两侧是棕色桌沿且带
   渐变，写死任何一个值都会在接缝处露出一条边；逐行取色则每一行严丝合缝。
   **不要改成裁剪** —— 裁掉的是桌沿，那破坏了「一张完整牌桌」的观感。
2. **特色图不能带 alpha 通道。** 带透明的 Play 直接拒收。画布按 4 通道建
   （超采样需要），落盘前 `convert(numChannels: 3)` 转成 24 位。
3. **特色图里不放文字。** Play 会在上面叠自己的应用名与安装按钮，图里再写一遍标题
   只会打架；而且 `package:image` 只有位图字体，1024 宽下排出来的字又糊又不对齐。

## 图案说明

- **图标**（2026-12-23 换过）：用运营给的成品图 —— 金框、扑克牌、筹码、牌桌，
  中间一个彩色旋涡。三张源图都从它来：

  | 文件 | 怎么来的 |
  | --- | --- |
  | `icon.png` | 原图缩到 1024，整张。老设备的 legacy 图标 |
  | `icon_background.png` | 1024 画布补黑，整张图缩到中心 **683px（66.7%）** 居中 |
  | `icon_foreground.png` | 全透明 |
  | `store/icon-512.png` | 原图缩到 512，不带 alpha（Play 自己加圆角遮罩） |

  **683 这个数不能随便改。** 自适应图标的 108dp 画布只有中心 72dp 会被遮罩留下，
  也就是 66.7%。这张图是按「一整块圆角方形图标」画的，信息全在外围（牌在上、
  筹码在左右下角、牌桌在底部），直接铺满背景层的话，圆形启动器裁完**只剩中间
  那个旋涡**，赌场元素一个不剩。缩进安全区再补黑边才能整张留下 —— 原图四角本来
  就是黑的，接缝看不出来。

  前景层留空是因为这张图拆不出干净的两层：主体和背景光效是融在一起的，硬拆会让
  旋涡出现两次。代价是没有视差效果，不影响正确性。

  原来那套圆圈图（大路路单）的生成脚本还在 `tool/generate_icons.dart`，已加
  `--force` 守卫，顶部写了换图的来龙去脉。
- **特色图**：左边三摞筹码（白 / 红 / 黑，和游戏里的面额配色一致），右边一张大路。
  画的就是这个 App 的全部内容 —— 下注，然后把结果记到路单上。App 名字里的
  「Road」指的就是右边那张图，所以它是主角。
  路单上的点**不是随机撒的**：按真实大路的长法排的（一列一列往下长，换边才换列），
  两条长龙夹着几段单跳，第三列第一行有一道绿斜线表示和局。懂行的人一眼看得出
  这是真的记录方式。

色值全部取自 `lib/theme/app_colors.dart`。

## 重新截图

```bash
adb shell monkey -p com.havenbrook.baccaratroad5271 -c android.intent.category.LAUNCHER 1
# 打几局让路单有内容，摆到想要的状态
adb exec-out screencap -p > store/raw/shot-1.png
```

> 用 `adb exec-out screencap -p > 文件`，**不要** `adb shell screencap -p /sdcard/x.png`
> —— 后者在这个环境里会打印用法错误。

截图里要有内容：**路单至少打到四五局**，空网格看起来像没加载出来。
手牌区最好是刚结算完的状态（有牌、有铭牌、有盈亏数字），一眼能看懂这是什么游戏。

第二张特意选规则页：**第一屏就写着筹码没有现实价值**，审核员翻截图时就能看到，
不用等他去读隐私政策。这对赌场题材的包是有用的，别换掉。
