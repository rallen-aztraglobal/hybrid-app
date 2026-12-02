# 上架包广告位

## 范围

只有这 5 个包接广告位，**其余 10 个保持原样、一行不动**：

| 包 | 广告类型 | AdMob SDK |
| --- | --- | --- |
| calcpad | 待接 AdMob | 还没加 |
| unitshift | 待接 AdMob | 还没加 |
| dayspan | 待接 AdMob | 还没加 |
| minegrid | 待接 AdMob | 还没加 |
| baccaratroad | **只做自有广告** | **永不加**（赌场题材，接 AdMob 风险高） |

## 为什么隔离必须在「包」这一层

AdMob 审核看的是 **APK 里有没有它的 SDK、以及这个应用的实际行为**，运行时开关对它
没有意义。所以「自有博彩素材」与「AdMob」不能靠分支判断共存于一个包里 ——
必须是：接 AdMob 的包里**根本没有**自有素材的渲染代码，反之亦然。

> 这个拆法只解决素材同包的问题。**如果带 AdMob 的包仍然开着 AB 面网关、照样把用户
> 送到博彩站，那等于没拆** —— AdMob 真去看这个应用时，看到的还是一个通向博彩的入口。
> 要让隔离真正成立，AdMob 那批包得是干净的（网关关掉，或服务端对它们恒定判 A）。
> 这是产品决策，不是技术问题。

## 客户端（已完成）

5 个包各两个文件，内容完全一致：

- `lib/ads/ads.dart` —— `AdPlacement` 枚举、`AdCreative` 模型、`AdRules` 节奏参数、
  运行时配置单例
- `lib/ads/ad_slot.dart` —— 横幅控件。**当前是自有广告版本**

baccaratroad 另有两个（**不铺到其他包** —— 里面用了本包的配色）：

- `lib/ads/ad_interstitial.dart` —— 全屏插屏
- `lib/ads/ad_rewarded.dart` —— 「看广告换筹码」

接入点：

- `lib/gate/gate_service.dart` 的 `_parse()` 里取响应的 `ads` 段喂给 `Ads.instance`
- 主界面 `Scaffold` 的 `bottomNavigationBar: const AdSlot(AdPlacement.bannerBottom)`
- （仅 baccaratroad）`_restore()` 末尾排启动插屏；每局结算后 `_afterHandAds()`

挂在 `bottomNavigationBar` 而不是插进 `body`：不动现有布局，**没素材时渲染成零高度，
界面与接广告前完全一致**（已在模拟器上实测确认）。

### 当前广告位

| 枚举值 | 位置 | 哪些包 |
| --- | --- | --- |
| `bannerBottom` | 主界面底部常驻横幅 | 5 个包 |
| `interstitialLaunch` | 启动后弹一次的全屏插屏 | 仅 baccaratroad |
| `interstitialPeriodic` | 玩一段时间后的全屏插屏 | 仅 baccaratroad |
| `rewardedChips` | 筹码不够最小注时「看广告换筹码」 | 仅 baccaratroad |

加新位置：在 `AdPlacement` 里加枚举值，服务端用**同名字符串**下发，再在要显示的地方
放一个 `AdSlot(AdPlacement.xxx)`。客户端不需要别的改动。

### 两条实现红线（改代码时别破坏）

1. **关闭按钮从第一帧起就在、够大、真的能关。** 「关闭极小 / 延迟出现 / 点关闭反而
   跳落地页」是 Play《干扰性广告》逐条点名的做法，踩中直接下架。点遮罩也能关。
2. **激励位文案只能写「点了就给」，不能写「看完才给」。** 自有广告位走的是打开
   落地页，客户端**无法确认用户真看完了**（那需要广告 SDK 回调）。承诺做不到的事
   会被投诉。

另外：启动插屏的延迟**客户端硬性下限 2 秒**，服务端就算下发 0 也不会在牌桌画出来
之前盖一张全屏图；插屏和激励位不会在同一局连着弹。

### 一个踩过的坑：const widget 不重建

`AdSlot` 在调用处是 `const`，Flutter 对**同一个 const 实例跳过重建**。配置如果比
首次构建晚到，横幅就永远不显示。所以 `Ads` 继承了 `ChangeNotifier`，`AdSlot` 用
`ListenableBuilder` 监听。

生产环境下配置在网关阶段就到了、碰巧能工作，但时序一变就哑火 —— 实测踩过，别改回去。

横幅还要包 `SafeArea(top: false)`，否则会被手势条压住。

## 服务端契约（**已实现**）

广告配置**挂在现有的网关响应上**，不加新接口 —— 启动时本来就有这一次请求。

`POST /api/app/listing/gate` 的响应加一个可选的 `ads` 对象：

```json
{
  "mode": "A",
  "ads": {
    "bannerBottom": {
      "imageUrl": "https://cdn.example.com/banner/x.png",
      "clickUrl": "https://example.com/landing",
      "height": 56
    },
    "interstitialLaunch":   {"imageUrl": "https://…", "clickUrl": "https://…"},
    "interstitialPeriodic": {"imageUrl": "https://…", "clickUrl": "https://…"},
    "rewardedChips":        {"imageUrl": "https://…", "clickUrl": "https://…"},
    "rules": {
      "launchDelaySeconds": 3,
      "periodicIntervalSeconds": 300,
      "periodicMinHands": 3,
      "rewardChips": 500,
      "rewardCooldownSeconds": 120,
      "rewardSessionCap": 5
    }
  }
}
```

- **A 面 B 面都要下发。** A 面用户同样看广告，那正是接广告的意义。
- 键名必须与 `AdPlacement` 的枚举名一致。
- `imageUrl` / `clickUrl` **必须是 https**；客户端会拒掉 http（否则要为整个 App
  开 cleartext，那是给所有流量开的口子）。
- `height` 只有 `bannerBottom` 需要，单位是逻辑像素，客户端只接受 24–320；
  全屏位不要带这个字段。
- 字段缺失或非法 → 客户端当作没有这个广告位。不猜、不兜底。
- `rules` 每一项客户端都有上下限和默认值，越界的值会被忽略并退回默认。
  **节奏参数做成服务端下发就是为了能随时收紧**，别把它们硬编码回客户端。

### 实现落点

| 层 | 文件 |
| --- | --- |
| 迁移 | `server/migrations/000010_listing_ads.{up,down}.sql`（`listing_app.ads_config TEXT`） |
| 模型 | `server/internal/model/listing.go` → `ListingApp.AdsConfig` |
| 业务 | `server/internal/service/listing_ads.go`（结构体、默认值、校验、读写、`adsForGate`） |
| 下发 | `server/internal/service/listing.go` → `GateResponse.Ads` / `.Popup` |
| 接口 | `GET/PUT /api/listings/:id/ads`（viewer 读 / operator 写） |
| 测试 | `server/internal/service/listing_ads_test.go` |

**`ads_config` 为空 ⇒ 网关响应与加这个功能之前逐字节相同**（`TestAdsForGateEmptyConfig`
守着这一条）。所以这套东西上线不会改变任何现有包的行为，不用挨个回归。

坏掉的 JSON 退回默认（= 无素材），不让网关判定失败。

### 运营怎么换广告

**Console → 上架包 → 点开某个包 → 第 5 节「广告」。** 不是新站点，同一套登录与权限。

每个广告位一行：缩略图 + 「上传」+ 落地地址。改完点右上角「保存广告」，用户**下次打开
App** 就是新素材，不用重新打包、不用过商店审核。

几条要知道的：

- **整条留空 = 这个位不投放。** 没有单独的开关，少一个状态要理解。
- **图片地址和落地地址必须成对。** 只填一个的话客户端会把整条素材丢掉（见
  `AdCreative.parse`）—— 配了等于没配，还不报错。所以前端和服务端都拦这一种。
- 「节奏参数」默认折叠。换图用不到，收紧投放频率时才打开。
- 「判 B 时的跳转卡片」和广告位不是一回事：只有判 B 的用户看得到，倒计时结束自动跳
  B 面，**没有关闭键**（原因见 `b_popup.dart` 顶部注释，别加）。
- 上传复用推送那边的 `POST /api/push/upload-image`，同样是「传张图拿个 URL」。

### 要加的一列：`listing_app.ad_mode`

枚举 `none` / `admob` / `house`。下发广告配置时**硬编码只给 `ad_mode='house'` 的包
发自有素材** —— 写法对齐 `repo/push.go` 里 `ActiveListingTokensBMode` 那种：
查询条件写死在 repo 层，不接受调用方传过滤器。

这样即使哪天某个包编译错了（带着 AdMob 又带着自有渲染代码），服务端也不会把博彩素材
喂给它。客户端编译期隔离 + 服务端下发隔离，两道。

## 把某个包改成接 AdMob

1. `flutter pub add google_mobile_ads`
2. 清单里加 `com.google.android.gms.ads.APPLICATION_ID` meta-data（值从 AdMob 后台取）
3. 把 `lib/ads/ad_slot.dart` 换成 AdMob 版本 —— **接口不变，调用方一行都不用改**
4. 改三处申报（见下）
5. 服务端把该包的 `ad_mode` 改成 `admob`

换文件时**不要保留自有素材的渲染路径**，否则隔离就没了。

### 三处申报必须同时改

| 位置 | 现在 | 接广告后 |
| --- | --- | --- |
| Console「内含广告」 | 否 | **是** |
| 隐私政策正文 | `the app shows no advertisements` | 删掉并改写 |
| Data safety | 广告 ID 用途不含展示广告 | 加上 Advertising |

**声明和实际不符是 Play 的高危项** —— 用户装上看到广告、商店页写着无广告，很容易被
举报下架。这三处和重新打包上传是一套动作，不要分开做。

> baccaratroad 即使不接 AdMob，**只要自有广告位真的开始下发素材，这三处一样要改** ——
> 「内含广告」问的是 App 里有没有广告，不是用的哪家广告平台。

### 验证（别省，要带阳性对照）

```bash
# 自有广告包：AdMob SDK 必须为 0
#
# 注意匹配串要用 MobileAds 这类**AdMob 独有**的类名。只写 com.google.android.gms.ads
# 会误报 —— Adjust / AppsFlyer 会引入 com.google.android.gms.ads.identifier.*（取广告 ID
# 用的），那是另一个库，每个包里都有。
unzip -p build/app/outputs/flutter-apk/app-release.apk | grep -ac 'com.google.android.gms.ads.MobileAds'

# 阳性对照 —— 同样的命令对 AdMob 包跑，必须 > 0
```

没有阳性对照的话，命令写错时会稳定返回 0，看起来「干净」其实什么都没查。
（runbook 里记过这个坑：`strings` 在这台机器上不存在，六个包全打了勾，
实际每次都在空输入上比较。）

## app-ads.txt

只有接 AdMob 的包需要。内容：

```
google.com, pub-2442543413181085, DIRECT, f08c47fec0942fa0
```

必须放在**商店页「网站」字段填的那个域名的根路径**下（`https://域名/app-ads.txt`），
AdMob 按商店页上写的域名去爬。

**现在所有包的「网站」字段都是空的**（各包 `PLAY_STORE_LISTING.md` 统一写「可留空」），
得先补。两条路，是运营决策：

1. 所有包填同一个域名 —— 一份文件搞定，但等于在商店页**公开声明这些 App 同属一家**
2. 每个包填各自的域名 —— 隔离保住，但要每个域名各放一份（现有的 Netlify 隐私政策站
   直接加个文件即可）

另外 `pub-2442543413181085` 是**一个 AdMob 账号**，多个包共用等于在 AdMob 那边也把
它们绑在一起了。
