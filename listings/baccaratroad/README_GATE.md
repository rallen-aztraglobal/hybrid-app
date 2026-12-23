# Baccarat Road — AB 面网关

## 它做什么

启动时请求服务端判定，决定这台设备看 A 面还是 B 面：

- **A 面** = 游戏本体（`GameScreen` 那条路径，本包是 `HomeScreen`）
- **B 面** = 服务端下发的 web 地址，内开（App 内 WebView）或外开（系统浏览器）

判定全在服务端（按请求真实 IP 查国家 + 时区规则）。客户端只上报
`platform` / `bundleId` / `timezone`，**从不上报 IP，也从不内置任何 B 面地址**。

## 安全不变量（改代码时别破坏）

1. **任何异常一律落 A 面** —— 超时、网络错误、非 200、解析失败、url 畸形，全部判 A。
   判错成 A 只是少放一个用户，判错成 B 可能把审核员放进去。
2. **客户端零内置 B 面地址**（ADR-0002）。地址只能来自服务端响应。
3. **CN / US 硬编码强制 A 面**，在服务端（ADR-0014）。
4. 判定期间显示与游戏同底色的加载页，不白屏。

代码位置：[`lib/gate/`](lib/gate/)，入口 `GateScreen`。

## 编译期配置

[`lib/gate/gate_config.dart`](lib/gate/gate_config.dart)：

| 字段 | 值 |
| --- | --- |
| `bundleId` | `com.havenbrook.baccaratroad5271` |
| `apiBases` | `https://api.fortunegems-jackpot.online`（可再加候选抗封） |
| `gatePath` | `/api/app/listing/gate` |
| `registerTokenPath` | `/api/app/listing/register-token` |
| `requestTimeout` | 6 秒 |
| `appsFlyerDevKey` | `fXoKsKQwxPCRdhD8CD8q6F` |
| `adjustAppToken` | **`p39vhlrmc2kg`** |
| `adjustOpenBLandingToken` | **`3zd4wy`** |
| `adjustEnvironment` | `production` |

> 两个 Adjust token 必须**都**是真值。任一保持 `TODO_` 前缀，`TrackingService`
> 就跳过 Adjust 初始化，整条链路 no-op（不崩，只是不上报）。

## Firebase

| | |
| --- | --- |
| 项目 | `hybrid-listings-51660`（project_number `609439342540`） |
| `google-services.json` | ✅ 已放入 `android/app/` |
| `mobilesdk_app_id` | `1:609439342540:android:a1edd2703804f6f7a98769` |
| SHA 指纹 | **没加**（与其余包一致，加了反而不一致） |

那份 json **已裁剪成只留本包一条 client**。Firebase 下载的原始文件含项目里全部
应用（目前 14 个 Android 条目），直接放进包里等于在 APK 里明写另外十几个上架包的
包名 —— 任何人解压就能看出这些包同属一家，而各包使用互不相关的厂商命名空间正是
为了避免这件事。

重新下载后务必重新裁剪，并验证：

```bash
grep -o '"package_name": "[^"]*"' android/app/google-services.json | sort -u
# 只应出现 com.havenbrook.baccaratroad5271 一行
```

## 推送

`lib/push/push_service.dart`：注册 token（带本次 AB 面判定结果上报，后端只推
`last_gate_mode='B'` 的设备），并负责收消息 —— 前台弹窗、后台点击、冷启点击三条路径。

点推送的落地地址 = **服务端下发的 B 面基址 + 推送里的相对路径**拼出来的。
判 A 的设备基址为 null，点了什么也不会发生。

状态栏小图标 `res/drawable/ic_stat_notify.xml`，通知渠道 `updates`
（IMPORTANCE_HIGH，在 `MainActivity.onCreate` 里建）。

## 广告位

`lib/ads/`，**自有素材版本**。本包不接 AdMob —— 赌场题材接 AdMob 风险高，
而且会和自有博彩素材同包。详见 [`docs/admin/16-ad-slots.md`](../../docs/admin/16-ad-slots.md)。

没有素材时广告位渲染成零高度，界面与接广告前完全一致。

## 验证清单

```bash
flutter analyze                       # 必须 No issues
flutter build apk --release

# google-services 插件生效，且是本包自己的 app_id
grep -o 'name="google_app_id"[^<]*<' \
  build/app/generated/res/processReleaseGoogleServices/values/values.xml

# Adjust token 在产物里（阳性对照：本包包名，必须也 > 0）
unzip -p build/app/outputs/flutter-apk/app-release.apk | grep -ac 'p39vhlrmc2kg'
unzip -p build/app/outputs/flutter-apk/app-release.apk | grep -ac 'com.havenbrook.baccaratroad5271'

# 没夹带其他上架包的包名（应为 0）
unzip -p build/app/outputs/flutter-apk/app-release.apk \
  | grep -acE 'com\.northglade\.calcpad5170|com\.vividnest\.colorstack5821'
```

**阳性对照不能省。** 少了它，命令写错时会稳定返回 0，看起来「干净」其实什么都没查。
