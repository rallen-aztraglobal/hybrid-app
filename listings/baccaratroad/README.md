# Baccarat Road

单机百家乐。下注 → 发牌 → 结算，每一局的结果记到珠盘路和大路上。
**筹码是play money，没有任何现实价值**（不能购买、兑换、提现，无内购）。

| | |
| --- | --- |
| 包名 | `com.havenbrook.baccaratroad5271` |
| 商店名 | Baccarat Road |
| 类别 | Games › **Casino** |
| 目标年龄 | **18 and over**（模拟赌博 + 带 AD_ID，只能这一档） |
| 联系邮箱 | `appaztra@outlook.com` |
| 版本 | 见 `pubspec.yaml` |

## 这个包的特殊之处

其余上架包是拼图和工具，**只有这一个是赌场题材**。所以有三项申报必须和它们不同，
照抄会违规：

| 项 | 其余包 | 本包 |
| --- | --- | --- |
| 类别 | Tools / Puzzle | **Casino** |
| 内容分级里的「赌博（含模拟赌博）」 | 否 | **是（模拟赌博，无真钱）** |
| 目标年龄段 | 13-15 / 16-17 / 18+ | **仅 18+** |

详见 [`PLAY_CONSOLE_FORM_ANSWERS.md`](PLAY_CONSOLE_FORM_ANSWERS.md)。

## 目录

```
lib/
  ads/        广告位（自有素材版本，本包不接 AdMob —— 赌场题材风险高）
  gate/       AB 面网关：启动判定、A 面进游戏 / B 面开 web
  logic/      百家乐规则、发牌、路单推导
  push/       FCM 推送（注册 + 前台弹窗 + 点击跳转）
  screens/    主界面、规则页
  storage/    本地存档（筹码 / 牌路 / 佣金开关）
  theme/      配色
  tracking/   AppsFlyer + Adjust 归因
  widgets/    牌桌、荷官区、筹码、牌、路单、结算铭牌
tool/         图标与商店素材生成脚本（纯几何绘制，不依赖字体）
store/        可直接上传 Play Console 的素材 + 隐私政策页
```

游戏本体（`logic` / `screens` / `widgets`）对网关、推送、归因**零感知**。

## 配置状态

| 项 | 状态 |
| --- | --- |
| Adjust App Token | ✅ `p39vhlrmc2kg` |
| Adjust `OpenBLanding` | ✅ `3zd4wy` |
| `google-services.json` | ✅ 已放入 `android/app/`，已裁剪成只留本包 |
| keystore | ✅ `android/baccaratroad5271.jks`（不进 git） |
| 隐私政策线上地址 | ✅ `https://velvet-marzipan-384786.netlify.app/` |
| AdMob | 不接（见 [`docs/admin/16-ad-slots.md`](../../docs/admin/16-ad-slots.md)） |

## 常用命令

```bash
flutter analyze
flutter build apk --release            # 本地安装用
flutter build appbundle --release      # 上架用

dart run tool/generate_icons.dart      # 重新生成图标
dart run flutter_launcher_icons        # 渲染成各档 mipmap
dart run tool/generate_store_assets.dart store/raw/shot-1.png store/raw/shot-2.png
```
