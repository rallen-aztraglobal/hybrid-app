# 上架包广告位

## 范围

只有这 5 个包接广告位，**其余 10 个保持原样、一行不动**：

| 包 | 类型 | 广告来源 | AdMob SDK | 能配的位 |
| --- | --- | --- | --- | --- |
| unitshift | 工具 | AdMob + 自有素材 | **已加** | 3 个（模板本体） |
| calcpad | 工具 | AdMob + 自有素材 | **已加** | 3 个 |
| dayspan | 工具 | AdMob + 自有素材 | **已加** | 3 个 |
| minegrid | **游戏** | AdMob + 自有素材 | **已加** | 4 个 |
| baccaratroad | **游戏** | **只做自有素材** | **永不加**（赌场题材，接 AdMob 风险高） | 4 个 |

五个包**都已经在用这套模板**（2026-12-18 迁完）。

baccaratroad 的每个位都固定是「自有素材」（`source: custom`）：它的 `lib/ads/`
里没有 `admob_provider.dart`，`pubspec.yaml` 里没有 `google_mobile_ads`，
AndroidManifest 里没有 AdMob 的 `APPLICATION_ID`，GateScreen 注入的是
`NoAdsProvider()`。统一的是配置形状和位置 id，不是「每个包都接 AdMob」。

### 每个包的触发点接在哪

| 包 | 一次「动作」是什么 | 激励位换什么 |
| --- | --- | --- |
| unitshift | 一次换算（防抖之后，连按 1-0-0 算一次） | — |
| calcpad | 按一次 `=` | — |
| dayspan | 选定一个日期（三个页签共用 `_pick`） | — |
| minegrid | 一局分出胜负 | 开一局新的（`_newGame`） |
| baccaratroad | 一局分出胜负 | 筹码耗尽时补筹码 / 重置筹码（`_reset`） |

三个通用位（横幅 / 周期插屏 / 退出插屏）**五个包接法完全一样**，照搬
`converter_screen.dart` 里的 `_HomeBanner` + `_armPeriodicAd` + `_exitWithAd`。

**周期插屏一律用可取消的 `Timer` 而不是裸 `Future.delayed`**：界面销毁后还在
倒计时、回来拿一个失效的 context 去 push 全屏页，是个真实的 bug（calcpad 的
widget 测试当场报 pending timer 抓到的）。`dispose()` 里记得 `cancel()`。

**激励位拿不到广告时绝不能卡住玩家。** minegrid 的「开新局」和 baccaratroad
的「重置筹码」都不看 `showRewarded` 的返回值 —— 开不了新局、重置不了筹码，
游戏就彻底玩不下去了，那是 Play 说的「广告让用户付出代价」。只有
baccaratroad「补筹码」那一处看返回值（真看完才给），因为那条路走不通时
玩家仍然可以用 Reset 兜底。

## 为什么隔离必须在「包」这一层

AdMob 审核看的是 **APK 里有没有它的 SDK、以及这个应用的实际行为**，运行时开关对它
没有意义。所以「自有博彩素材」与「AdMob」不能靠分支判断共存于一个包里 ——
必须是：接 AdMob 的包里**根本没有**自有素材的渲染代码，反之亦然。

> 这个拆法只解决素材同包的问题。**如果带 AdMob 的包仍然开着 AB 面网关、照样把用户
> 送到博彩站，那等于没拆** —— AdMob 真去看这个应用时，看到的还是一个通向博彩的入口。
> 要让隔离真正成立，AdMob 那批包得是干净的（网关关掉，或服务端对它们恒定判 A）。
> 这是产品决策，不是技术问题。

## 一套广告位，所有包照搬

2026-12-18 起**只有一套广告配置**。以前并存两套（老的 `ads.*` 贴图位 + 新的
`placements[]`），同一个底部横幅有两个入口、两份频控、两条渲染路径，运营不知道
该填哪个。老的那套已整体删除，理由见本文末「2026-12-18 为什么删掉旧的那套」。

### 四个位，固定写死

对应 goldenjoker 的点位，名字取通用词（见下面「为什么不照抄命名」）。

| id | 格式 | 触发点 | 哪些包 | goldenjoker 对应 |
| --- | --- | --- | --- | --- |
| `home_banner` | banner | 主界面底部常驻 | 全部 | `home_banner` |
| `interstitial_periodic` | interstitial | 每 N 次「一个动作」后 | 全部 | `interstitial_after_spins` |
| `interstitial_exit` | interstitial | 按返回退出 App 时 | 全部 | `interstitial_game_exit` |
| `rewarded_continue` | rewarded | 看广告换一次「继续」（复活 / 开新局 / 补一次机会） | **仅游戏类** | `rewarded_rescue` |

goldenjoker 的第五个点 `rewarded_wheel_double`（转盘翻倍）**没有搬过来**：
那是它转盘玩法专属的，我们的包里没有可翻倍的东西。**每一个位都必须有包真的
会触发它** —— 留一个没人触发的位，就等于给运营留一个「配了但线上永远不出」的坑。

**不要往这份清单里加位。** 固定几个、所有包长一样，是这套东西能「照搬不出 bug」
的全部理由。每加一个位，就多一处「某些包接了、某些包没接」的不一致。真要加，
前提是**所有该有它的包都同时接上触发点**。

**激励位为什么只给游戏**：激励广告的前提是「看完给点什么」——金币、复活、翻倍。
一个单位换算器没有这种东西，配了之后用户看完 30 秒视频什么都不会发生。那种
「配了但不生效」的位是最难查的一类线上问题，所以在三道都拦住：Console 不显示、
服务端保存时拒绝、下发时再滤一遍（包从 game 改回 tool 时库里可能还留着）。

包的类型存在 `ads_config.appKind`（`tool` / `game`），**空值按 tool 处理** ——
认错成 tool 只是少两个位可配，认错成 game 会让一个发不出奖励的包配出激励位。

### 为什么不照抄 goldenjoker 的命名

`interstitial_game_exit` / `rewarded_rescue` / `everyNSpins` 是老虎机词汇。
那些词出现在一个单位换算器的流量里，抓包的人一眼就能看出这包不是它表面的样子。

### 客户端：`lib/ads/` 整个目录就是模板

**新包接广告只做两件事**：

1. 把 `listings/unitshift/lib/ads/` 整个拷过去（7 个文件，一个字不用改）；
2. 在自己的界面上接三个触发点。

| 位 | 接在哪 | unitshift 的落点 |
| --- | --- | --- |
| `home_banner` | `Scaffold` 的 `bottomNavigationBar` | `converter_screen.dart` → `_HomeBanner` |
| `interstitial_periodic` | 一次「动作」完成之后调 `countAction()`，再 `showInterstitial()` | `converter_screen.dart` 换算完成处 |
| `interstitial_exit` | **根路由**的 `PopScope`，`canPop: false` | `converter_screen.dart` → `_exitWithAd()` |

位置 id 一个字都不要改 —— 后台认的就是 `AdPlacements` 里那几个串。

挂在 `bottomNavigationBar` 而不是插进 `body`：不动现有布局，**没素材时渲染成零高度，
界面与接广告前完全一致**。

`lib/ads/` 各文件：

| 文件 | 干什么 |
| --- | --- |
| `ad_placement.dart` | 位置 id 常量 + 配置解析（`AdPlacement` / `AdCustomCreative`） |
| `ad_service.dart` | 总开关、频控、决定什么时候能投；自有素材横幅也在这里 |
| `ad_provider.dart` | AdMob 封装 + `resolveUnit`（debug/release 分流） |
| `custom_ad_screen.dart` | 自有素材的全屏卡片（角标 + 倒计时 + CTA） |
| `ad_waiting.dart` | 激励广告现拉时的等待遮罩 |

### 退出插屏接在哪一层（容易接错）

接**根路由**那一层的 `PopScope`，不是某个二级页。二级页返回只是回到上一屏，
不是退出 App，在那里弹插屏等于用户每次返回都被打断一次。

```dart
PopScope(
  canPop: false,
  onPopInvokedWithResult: (didPop, _) {
    if (didPop) return;
    unawaited(_exitWithAd());  // 拿不到广告就立刻 SystemNavigator.pop()，不拦人
  },
  child: Scaffold(...),
)
```

**拿不到广告一定要立刻退出。** 为了放广告把退出键变得不灵，是 Play《干扰性广告》
点名的做法。还要挡住连按两下返回放两次广告（`_exiting` 标志）。

### debug 用测试 id，release 用配的值

`resolveUnit(format:, configured:, release: kReleaseMode)`：

- **debug / profile 构建一律用 Google 的公开测试 id**，忽略 Console 配的值 ——
  用真 id 跑测试会被 AdMob 判为无效流量，严重的会封号；
- **release 用 Console 配的值，没配就返回 null、该位不投** —— 拿测试 id 去服务
  真实用户等于白占一个位、一分钱不赚。

所以 **Console 里填的真 unit id，只有 release 包能验证到**。debug 包上看到广告
只证明管线通了，不证明 id 填对了。

### 两条实现红线（改代码时别破坏）

1. **关闭按钮从第一帧起就在、够大、真的能关。** 「关闭极小 / 延迟出现 / 点关闭反而
   跳落地页」是 Play《干扰性广告》逐条点名的做法，踩中直接下架。
2. **自有素材的激励位，文案只能写「点了就给」，不能写「看完才给」。** 自有素材走的是
   打开落地页，客户端**无法确认用户真看完了**（那需要广告 SDK 回调）。

### 一个踩过的坑：const widget 不重建

横幅控件在调用处是 `const`，Flutter 对**同一个 const 实例跳过重建**。配置如果比
首次构建晚到（网关响应、AdMob 同意书跑完），横幅就永远不显示。所以 `AdService`
继承了 `ChangeNotifier`，横幅用 `ListenableBuilder` 监听。

生产环境下配置在网关阶段就到了、碰巧能工作，但时序一变就哑火 —— 实测踩过，别改回去。

横幅还要包 `SafeArea(top: false)`，否则会被手势条压住。

## 弹窗：对齐 goldenjoker（2026-12-15，unitshift 已落地）

运营要求把 goldenjoker 那套弹窗机制搬到上架包。六条逐项对齐：

| goldenjoker | 上架包 | 落点 |
| --- | --- | --- |
| `app_open` / `home` / `after_win` / `free_spins_end` 四个点位 | `app_open` / `home` / `after_convert` / `resume` | `lib/popups/popup_config.dart` |
| `popups[]` 数组，每条独立 `enabled` 开关 | 同 | 网关响应 `popups[]` |
| `maxPerDay` + `minSecondsBetween`，落盘 `popup_counters.json` | 同（原子写） | `lib/popups/atomic_json_store.dart` |
| 能关，点遮罩就关 | 同（右上角真的 X + `barrierDismissible`） | `lib/popups/popup_modal.dart` |
| 应用内 WebView，必须过域名白名单 | 同，白名单**服务端下发**、客户端零内置 | `lib/popups/url_policy.dart` |
| `popup_shown` / `popup_click` | 同（AppsFlyer 事件） | `TrackingService.logPopup` |

点位没有照抄 `after_win` / `free_spins_end` 这两个名字：一个单位换算器的网关响应里
出现老虎机字段，抓包的人一眼就看出它不是自称的那个 App。机制一样，名字按本包的实际说。
`after_convert` 挂在**复制结果**上，不是每次按键 —— 按一个数字就算一次换算的话，
这个点位一秒能触发五次，频次上限再怎么配都挡不住骚扰感。

### 判 B 弹窗换了做法（重要）

1.0.0+2 的判 B 弹窗**没有关闭键**，倒计时数完自动外开落地页。当时的理由是：
Play《干扰性广告》点名的违规项是「关闭按钮导向广告主页面」，与其给一个假叉，不如不给。

**那个推理只对了一半。** 被禁的是**假的关闭键**，不是关闭键本身。一个真能关的叉
加一个单独标注的 CTA 按钮，恰恰是 Play 认可的形状。所以 1.0.0+4 改成了这个样子，
**合规上是变好，不是变差**。

代价是真实的：**弹出即跳转变成了要用户主动点一下，B 面到达率会降**。这是运营
2026-12-15 明确选的取舍。要再快一点，只能在 Console 里把文案和配图做得更有吸引力，
不能把叉去掉。

判 B 那张卡片是**客户端合成**的，地址是网关这次下发的 B 面 URL（已补过 AppsFlyer
归因参数），之后走和公告弹窗完全相同的频次 / 关闭 / 上报 / 打开路径。

**挂四个点位，四条独立的 id**（对齐 goldenjoker 的 `b_gate` / `b_gate_home` /
`b_gate_win` / `b_gate_fs`）。只挂冷启动的话，用户开着 App 不动就再也看不到入口：

| id | 点位 | 节流下限 | 什么时候 |
| --- | --- | --- | --- |
| `b_side` | `app_open` | **0（运营配多少就是多少）** | 每次冷启动 |
| `b_side_home` | `home` | 180 秒 | 回到工具首页：启动时首页画出来之后，以及**内开的落地页返回时** |
| `b_side_convert` | `after_convert` | 300 秒 | 完成一次换算 |
| `b_side_resume` | `resume` | 300 秒 | 从后台切回前台 |

三条约束，改这段代码时守住：

1. **四条必须用四个不同的 id。** 计数按 popup id 记，共用 id 会互相挤掉 ——
   冷启动弹过一次，当天别的点位全被算成已弹。
2. **`app_open` 的节流下限必须是 0。** 任何时间阈值都分不清「同一次启动重复弹」
   和「用户划掉 App 再打开」，后者是正常使用，挡掉就是白白丢一次曝光。
3. **四条都要进 `PopupService.bSideIds`。** 漏一条的后果是那个点位的转化在
   AppsFlyer 里不存在（`OpenBLanding` 不发），而且不报错，只会让数字悄悄少一块。

后三个点位的节流取「运营在 Console 配的值」与「上表下限」的**较大者**：运营调紧时
跟着紧，但永远不会比下限更松 —— 运营配 0（不限）不该让用户每换算一次就挨一下。

`maxPerDay` 是**按点位计**的（计数按 id 记）：配 1 = 每个点位每天最多一次，四个点位
合计最多四次。**默认 0 = 不限**，即维持改版前「每次启动都弹」。

`app_open` 和 `home` 前后脚跑，**弹了一个就不弹另一个**：一次启动只打扰一次。

### 四条共享一个冷却（别拆掉）

节流下限是从「**上一次有任何一张 B 卡片出现**」算起的，不是「这一条上次出现」。

理由：四条用的是同一份文案配图，**换 id 不换脸**，用户看到的是同一张卡片。
不共享的话，内开时用户从落地页按返回就会触发 `home` 点位，而 `b_side_home`
自己的计数是空的 —— 他刚关掉网页回到 App 就被同一张卡片原地再堵一次。
那不是「多一个入口」，那是故障。

`app_open` 的下限默认 0，所以共享冷却对它是空操作，「每次冷启动必弹」不受影响。
运营把下限调大时它才一起进入冷却，那正是运营的本意。

冷却**只作用于这四条**，服务端配的公告类弹窗不被连坐。

### `home` 点位什么时候真的会发

两处：

1. 启动路径（`_bootstrap()`）—— 但只在 `app_open` 没弹的时候才轮到它，所以
   `app_open` 不限频时这一处永远走不到。
2. **内开的落地页按返回时**（`PopupService._open` 里 push 的那个 `WebScreen`）。
   这是本包唯一真实存在的「回到首页」时刻，对齐 goldenjoker 的「从游戏退回首页」。
   **外开走不到这一处** —— 系统浏览器返回不经过本包的导航栈，那条路只能靠
   `resume` 点位。

所以 `openMode` 配 `internal` 时 `b_side_home` 才有实际价值；配 `external` 时它
基本是备用的。

### 白名单为什么必须服务端下发

ADR-0014 的核心性质是「客户端零内置 B 面地址」—— 反编译 APK 找不到任何落地页域名。
把白名单写死在客户端等于把地址焊回包里，那条性质就没了。所以 `webviewAllowlist`
走网关响应。判 B 那条是唯一例外：它的地址就是本次响应里的 `url`，客户端把那个
主机名并进白名单，两者同源同一次响应，再要求运营额外列一遍只是多一个配错掉收入的机会。

`UrlPolicy` 默认拒绝：只认 https、主机名要精确匹配（**子域名不自动放行，要逐条列**）、
`https://good.com@evil.com` 这种把真主机藏在 userInfo 后面的写法直接拒。
过不了白名单的 CTA **根本不画按钮** —— 画一个点了没反应的按钮比没有按钮更糟。

### 打开方式由服务端决定

`openMode` 这个字段在 +2/+3 期间是死的（判 B 一律外开），1.0.0+4 起重新生效：
`internal`（默认）= 应用内 WebView，`external` = 外部浏览器。运营在 Console 里
改一处即生效，**不用发版**。

内开时 `OpenBLanding` 归因事件照常补发，口径不变：真的打开了才发。

### 一个修掉的隐患

`TrackingService.onEnterBSide()` 里的 `await logEvent(...)` 原本**没有超时上限**，
是判 B → 弹窗这条路径上唯一没有上限的 await。AppsFlyer 域名被某地运营商挡掉时，
它会一直悬着，弹窗永远不出现，而且日志里不会有任何报错 —— B 面收入静默归零。
2026-12-15 在模拟器上复现过一次（DNS 挡掉 AF 时 14 秒没弹窗）。现在所有上报都带
2 秒超时，`logPopup` 更是整个 fire-and-forget，调用方不等它。

`WebScreen` 原先 `PopScope(canPop: false)` 且只做 `goBack`，退无可退时什么都不做 ——
它当时是整屏 B 面、底下没有别的路由，那是对的。现在它可以被弹窗推上来，少了
「站内退到头就 pop 掉本页」这一条，用户会卡在 WebView 里只能杀进程。已补。

## 服务端契约（**已实现**）

广告配置**挂在现有的网关响应上**，不加新接口 —— 启动时本来就有这一次请求。

`POST /api/app/listing/gate` 的响应加三个可选字段：`adsEnabled` / `placements` /
`webviewAllowlist`。

```json
{
  "mode": "A",
  "adsEnabled": true,
  "webviewAllowlist": ["www.waveplay.games"],
  "placements": [
    {
      "id": "home_banner",
      "format": "banner",
      "source": "provider",
      "unitIdAndroid": "ca-app-pub-1234567890123456/1234567890"
    },
    {
      "id": "interstitial_periodic",
      "format": "interstitial",
      "source": "custom",
      "everyNActions": 3,
      "minSecondsBetween": 120,
      "maxPerDay": 8,
      "custom": {
        "title": "Try Wave Play",
        "body": "Daily bonus inside",
        "imageUrl": "https://cdn.example.com/ad.png",
        "ctaLabel": "Play now",
        "ctaUrl": "https://www.waveplay.games/?palcode=1",
        "skipAfterSeconds": 5
      }
    }
  ]
}
```

- **A 面 B 面都下发**（B 面只给 `source: custom`，见下一节）。A 面用户同样看广告，
  那正是接广告的意义。
- `adsEnabled` 是总开关。**关掉时服务端一条 placement 都不下发**，客户端
  `AdService` 第一行也会查它 —— 两道都做是刻意的，开关漏传时客户端仍然不投。
- **关掉的位、以及这类包不该有的位，整条不下发。** 客户端看到 `enabled: false`
  和看不到这一条处理一样，少传一截能让抓包里一眼看出线上实际在投哪几个位。
- `format` 由**服务端按 id 回填**，Console 不填也改不了 —— 省得每个包各自维护一份
  id→素材类型的映射、各自写错一次。
- `unitIdAndroid` / `unitIdIos` **留空是合法的**：debug 构建一律用测试 id，
  真 id 拿到后在 Console 填进来即生效，不用重新发版（App ID 例外，那个烧在清单里）。
- `custom` 的 `imageUrl` / `ctaUrl` **必须是 https**；客户端会拒掉 http（否则要为
  整个 App 开 cleartext，那是给所有流量开的口子）。
- 横幅位的 `custom` 只用 `imageUrl` 和 `ctaUrl`，另有 `bannerHeight`（24–320，
  缺省 50）；标题正文在一条 50dp 高的横幅上画不下，服务端也不要求填。
- 字段缺失或非法 → 客户端丢掉**这一条**，不是整份配置。一个位配错不该把其它位
  一起带下水。
- 频控（`everyNActions` / `minSecondsBetween` / `maxPerDay`）**对横幅不生效**：
  横幅是常驻的，没有「展示完」那一刻。两种来源（AdMob 与自有素材）都一样。

### 判 B 时只下发自有素材（`placements[]`）

**规则：判 B 的响应里，`source: "provider"`（AdMob）的广告位一条都不下发，
`source: "custom"`（自有素材）的保留。** 剔完一条不剩时 `adsEnabled` 一并置 `false`。

落点：`server/internal/service/listing_placements.go` → `placementsForBSide`，
由 `gateAds.bSide()` 在 `listing.go` 的 B 分支调用。

为什么：A 面和 B 面的变现路径互斥。A 面用户留在 App 里，靠 AdMob 变现；B 面用户
要被引去 web，变现在那边发生。两者同屏时 AdMob 横幅是在跟自己的跳转弹窗抢点击，
而判 B 的用户本来就是要走的，给他看广告网络的素材没有收益，只有干扰。

保留 `custom` 是因为它恰好是 B 面想要的东西：后台传一张图、配一个跳 WP/BP 的地址，
等于多一个入口。**所以过滤的是来源，不是广告本身。**

> 兄弟包 goldenjoker 没有这条逻辑 —— 它判 A 判 B 都把 `featureFlags.ads` 写死
> `false`（`gate_config_repository.dart`），一条广告位都不下发。那是「不接」，
> 不是「按判定区分」，不能照搬。本包是第一个真的同时跑 AdMob 与 AB 面网关的包。

**差异只在服务端，客户端照单全收**（`gate_service.dart` 不按 `mode` 做任何广告判断）。
这样规则改了不用重新发版；也别在客户端再加一层按 mode 的判断 —— 两处规则早晚不一致。

### 实现落点

| 层 | 文件 |
| --- | --- |
| 迁移 | `server/migrations/000010_listing_ads.{up,down}.sql`（`listing_app.ads_config TEXT`） |
| 模型 | `server/internal/model/listing.go` → `ListingApp.AdsConfig` |
| 业务 | `server/internal/service/listing_ads.go`（弹窗、白名单、读写、`adsForGate`） |
| 业务（广告位） | `server/internal/service/listing_placements.go`（位置清单、校验、A/B 过滤） |
| 客户端弹窗 | `listings/unitshift/lib/popups/`（4 个文件）+ `test/popups/popup_service_test.dart` |
| 客户端广告 | `listings/unitshift/lib/ads/`（**模板，新包整份拷贝**）+ `test/ads/ad_service_test.dart` |
| Console（公告弹窗） | `web/src/components/ListingAdsSection.tsx` → `PopupsBlock` |
| Console（广告位） | 同上 → `PlacementsBlock`；本地校验拆在 `web/src/lib/adPlacementCheck.ts` |
| 下发 | `server/internal/service/listing.go` → `GateResponse.AdsEnabled` / `.Placements` / `.Popup` / `.Popups` / `.WebviewAllowlist` |
| 接口 | `GET/PUT /api/listings/:id/ads`（viewer 读 / operator 写） |
| 测试 | `server/internal/service/listing_ads_test.go` · `listing_placements_test.go` |

**`ads_config` 为空 ⇒ 网关响应与加这个功能之前逐字节相同**（`TestAdsForGateEmptyConfig`
守着这一条）。所以这套东西上线不会改变任何现有包的行为，不用挨个回归。

坏掉的 JSON 退回默认（= 无素材），不让网关判定失败。

### 运营怎么配广告

**Console → 上架包 → 点开某个包 → 第 5 节「广告」。** 不是新站点，同一套登录与权限。

从上到下：**包的类型 → 总开关 → 每个位一张卡片**。改完点右上角「保存广告」，用户
**下次打开 App** 就是新配置 —— 网关只在启动时拉一次，已经开着 App 的用户要等他
下次冷启动。不用重新打包、不用过商店审核。

- **包的类型（工具 / 游戏）决定看得到几个位。** 选工具 = 3 个位，选游戏 = 5 个
  （多两个激励位）。从游戏改回工具时，已经配的激励位会**当场清掉** —— 不清的话
  它留在库里、界面上看不见，保存时服务端报一条运营看不懂的错。
- **总开关在上面。** 关掉 = 一条都不投（不是切成自有素材，是全停）。关着的时候
  下面整块变灰，并明说「配了也不会下发」。
- **位置固定写死，不能加也不能删。** 位置 id 是客户端认的常量，后台多造一个客户端
  也不认识，服务端保存时直接报错。所以没有「+ 加一个位」。
- **每个位选 AdMob 或自有素材。** 选 AdMob 填两个 unit id（留空 = 开发期用测试 id）；
  选自有素材就传图、填文案和落地地址。横幅位的自有素材只有图 + 高度，没有标题正文。
- **两个位不能填同一个 AdMob unit id。** 客户端按 unit id 缓存预加载，共用会互相抢：
  一个位放出来，另一个就说「没备好」。前端和服务端都拦。
  （同一个位的 Android 和 iOS 填同值不算冲突。）
- **自有素材的落地地址要过白名单**，和公告弹窗同口径：域名不在「应用内 WebView
  白名单」里，客户端根本不画按钮。前端在保存前就拦，不等服务端报错。
- **「判 B 时的跳转卡片」不是广告位**：只有判 B 的用户看得到，有关闭键，用户点
  按钮才去 B 面。和「公告弹窗」一起放在广告位下面，用分隔线隔开。
- 上传复用推送那边的 `POST /api/push/upload-image`，同样是「传张图拿个 URL」。

本地校验（`web/src/lib/adPlacementCheck.ts`）和服务端 `validatePlacements` 是同一套
规则、同样的话。两边都写是因为这几种错的共同点是**保存成功、App 里却没反应**，
等服务端报错时运营已经点了保存、以为配好了。改规则时两边一起改，
`web/src/lib/adPlacementCheck.test.ts` 守着。

### 2026-12-18 为什么删掉旧的那套

删掉的是：`AdSlots`（`bannerBottom` / `interstitialLaunch` / `interstitialPeriodic`
/ `rewardedChips`）+ `AdRules`（8 个节奏字段）+ 客户端的 `lib/ads/ads.dart`
与 `lib/ads/ad_slot.dart`。

**为什么删**：它和 placements 功能重叠 —— 同一个底部横幅两个配置入口、两份频控、
两条渲染路径。运营不知道该填哪个，客户端要同时维护两套解析。界面上默认展开过五块，
其中两块重复。

**删它安全吗**：删之前逐个探测了线上 10 个已上架包的网关响应，**全部返回裸的
`{"mode":"A"}`** —— 没有 `ads`、没有 `popups`、没有 `placements`。也就是说
**线上一个包都没配过贴图位**，删掉不改变任何已上架用户看到的东西。

**删之前补的缺口**：旧的那套能做、新的做不了的有两件，都处理掉了。

| 缺口 | 怎么处理 |
| --- | --- |
| 自有素材的横幅 | 补上了。`AdService.banner()` 现在两种来源都画，自有素材走 `_CustomBanner` |
| 启动插屏（`interstitialLaunch`） | **砍掉，不补**。goldenjoker 没有这个点；启动那一刻已经被判 B 弹窗占了，再叠一个插屏，用户开 App 连点两次关闭 |

**另外四个包当天也迁完了**：`calcpad` / `dayspan` / `minegrid` / `baccaratroad`
原来读的是 `ads.*`，服务端不再下发那个字段。迁法就是上面说的「`lib/ads/`
整个目录拷过去 + 接三个（游戏四个）触发点」，各包的落点见前面那张表。
通用那部分（拷文件、补依赖、补清单、接 gate 层、给 TrackingService 加 `logAd`）
各包完全一样，照着 unitshift 对拷即可。

顺带砍掉的：`rewarded_double`（见上面「四个位，固定写死」）、两个包的启动插屏、
`ad_interstitial.dart` / `ad_slot.dart` / `ads.dart` 三个老文件。

### 要加的一列：`listing_app.ad_mode`

枚举 `none` / `admob` / `house`。下发广告配置时**硬编码只给 `ad_mode='house'` 的包
发自有素材** —— 写法对齐 `repo/push.go` 里 `ActiveListingTokensBMode` 那种：
查询条件写死在 repo 层，不接受调用方传过滤器。

这样即使哪天某个包编译错了（带着 AdMob 又带着自有渲染代码），服务端也不会把博彩素材
喂给它。客户端编译期隔离 + 服务端下发隔离，两道。

## 把某个包改成接 AdMob

1. `flutter pub add google_mobile_ads`
2. 清单里加 `com.google.android.gms.ads.APPLICATION_ID` meta-data（值从 AdMob 后台取）。
   **App ID 是编译期的，改它要重新发版**；unit id 不是，后台填了就生效
3. 把 `listings/unitshift/lib/ads/` 整个目录拷过来，接三个触发点（见上面的模板一节）
4. 改三处申报（见下）
5. Console 里把每个位的来源选成 AdMob，填上 unit id

**一个包里不要同时留 AdMob 和自有博彩素材。** 同一个 `lib/ads/` 两种来源都能画，
隔离靠的是**在 Console 里只给这个包配一种来源** —— 赌场题材的包（baccaratroad）
每个位都固定选自有素材，并且不装 `google_mobile_ads`。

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
