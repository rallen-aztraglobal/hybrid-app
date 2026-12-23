# Play Console 上架资料包 —— MineGrid / DaySpan

> 目标账号：`6139724649009575115`，开发者名 **Robin Hugh**
> （**不是** LO AND CO LLC `7263958457495522903`，也不是 STXINKADAN）
> 核对日期：2026-10-29。下面每个数值都是从仓库文件和线上**实读**的，不是回忆。
>
> 文案部分与 [12-play-submission-pack.md](12-play-submission-pack.md) 一致，
> 这份只保留 MineGrid / DaySpan 两个，并补上 10-21 之后变化的部分。

---

## 0. 提交前必须先做的一件事（**现在是红的**）

**两份隐私政策线上还是旧的发布者名，必须先重新部署。**

| App | 线上 URL | 线上现在写的 | 应该是 |
| --- | --- | --- | --- |
| MineGrid | `https://benevolent-moxie-f5b881.netlify.app/` | published by **Aztra Global** | published on Google Play by **Robin Hugh** |
| DaySpan | `https://stellular-gumption-304771.netlify.app/` | published by **Aztra Global** | published on Google Play by **Robin Hugh** |

2026-10-29 实测两个 URL 都是 HTTP 200，但返回的都是旧文本。

**为什么卡死**：Play 要求隐私政策里写明的发布者，必须和 Play 上那个开发者名一致。
这条**从 2026-10-21 起已开始执行**（LinkFlow 就是栽在这上面被拒的，拒信里明写了执行日期）。
今天已经是 10-29，带着旧文本提交 = 等着被拒。

**怎么做**：改好的文件已经在桌面备好了，直接拖到 Netlify 对应站点的 Deploys 页面：

```
C:\Users\User\Desktop\netlify-redeploy\benevolent-moxie-f5b881\index.html   → MineGrid 那个站
C:\Users\User\Desktop\netlify-redeploy\stellular-gumption-304771\index.html → DaySpan 那个站
```

两份文件我都核过了，发布者名已经是 `Robin Hugh`。部署完刷新 URL 确认文本变了再提交。

> 顺带：同一批还有 6 个站没重新部署（LinkFlow 最急，它已经被拒了）。
> 这两个不急着一起弄，但别忘了。

---

## 1. 顺序 —— 第二重要

TileFit 在 9/18 吃过一次**系统自动驳回**：提交 4:20、驳回 4:24，只隔 4 分钟，
通知中心一条记录都没有。原因是**只提交了 Production 发布，Data safety 问卷没填完**。

所以一律按这个顺序，不要跳：

```
①  Create app（建条目）
②  App content —— 全部项填完
③  Store listing —— 文案与素材
④  最后才 Production → Create release
```

---

## 2. Create app

| 字段 | MineGrid | DaySpan |
| --- | --- | --- |
| App name | `MineGrid` | `DaySpan` |
| Package name | `com.pinehollow.minegrid5083` | `com.haymoor.dayspan3306` |
| App or game | **Game** | **App** |
| Default language | en-US | en-US |
| Free or paid | Free | Free |

**Package name 一定复制粘贴，不要手打。** 后面那串数字打错，Play 上那个包名就永久废掉，
正确的包名再也建不了条目。每个都点一次 `Check availability`。

底部三个声明勾选框（Developer Program Policies / Play App Signing / US export laws）全勾。

---

## 3. App content

### 两个 App 完全相同的部分

| 项 | 答案 |
| --- | --- |
| Privacy policy | 见第 0 节的 URL（**部署完再填**） |
| App access | All functionality is available without special access |
| Ads | **No**（两个包都没有任何广告 SDK） |
| Content rating | 无暴力 / 性内容 / 粗俗语言 / 赌博 / 用户间交流 / UGC → 预期 Everyone · PEGI 3 |
| Target audience | **18 and over** —— 见下，不能勾低龄段 |
| Government apps | No |
| Financial features | None of these |
| Health | No（三项全 No） |

> **Target audience 为什么必须排除儿童**：两个包都带
> `com.google.android.gms.permission.AD_ID`（归因 SDK 带进来的）。
> Play 的家庭政策**禁止**面向儿童的应用收集广告 ID，勾了低龄段会直接冲突。
>
> 2026-10-29 我重新读了两个包构建后的合并 manifest，`AD_ID` 都在
> （阳性对照 `INTERNET` 与 `POST_NOTIFICATIONS` 同时命中，确认读的是对的文件）：
> `listings/<包>/build/app/intermediates/merged_manifest/release/outputReleaseAppLinkSettings/AndroidManifest.xml`

> **Content rating 问卷必须你本人提交** —— 那是法律声明，我不代填。

---

## 4. Data safety —— 两个 App 完全相同

两个包的权限一字不差，SDK 也相同，所以申报口径一致。

### 第 2 步 Data collection and security

| 问题 | 答 |
| --- | --- |
| Does your app collect or share any of the required user data types? | **Yes** |
| Is all of the user data collected encrypted in transit? | **Yes**（全 HTTPS） |
| Account creation methods | **一个都不勾**（无账号、无登录）。有 "None" 选项就选它 |

### 第 3 / 4 步 Data types 与用途

勾这三类，其余全部不勾。

**① Device or other IDs**

| 子问题 | 答 |
| --- | --- |
| Collected / Shared | **两个都勾** |
| Processed ephemerally? | No, not processed ephemerally |
| Required or optional? | **Data collection is required** |
| 用途 | Analytics · Advertising or marketing · **Developer communications** |

> `Shared` 这里有判断余地：Google 对「service provider 代你处理」有豁免，
> 按那个口径可以只勾 Collected。但归因 SDK 配了投放渠道时会把数据转给广告网络，
> **多报不违规，少报才是问题**。建议两个都勾。
>
> `Developer communications` 是因为 FCM token 属于设备标识，用途是推送通知。
> 不要勾 `App functionality` —— 推送 Google 明确归在 Developer communications 下。

**② Location → Approximate location**

| 子问题 | 答 |
| --- | --- |
| Collected / Shared | 只勾 **Collected** |
| Processed ephemerally? | No |
| Required or optional? | **Users can choose**（Optional） |
| 用途 | Analytics · Advertising or marketing |

> App 本身**没有任何定位权限**。要申报是因为归因 SDK 把数据发到它们服务器后，
> 服务器据 IP 出国家级报表 —— Google 要求第三方 SDK 采集的也要报。

**③ App activity → App interactions**

| 子问题 | 答 |
| --- | --- |
| Collected / Shared | 两个都勾 |
| Processed ephemerally? | No |
| Required or optional? | Optional |
| 用途 | **Analytics** |

**其余项**：传输加密 Yes；能否请求删除数据 —— 隐私政策页上有联系邮箱，
走邮件申请，所以选「用户可以请求删除」。

---

## 5. Store listing

### 5.1 MineGrid

**App name**
```
MineGrid
```

**Short description**（79 字符，上限 80）
```
Minesweeper you never have to guess at. Every board is solvable by logic alone.
```

**Full description**
```
MineGrid is minesweeper — with the guessing taken out.

Tap a square to uncover it. The number tells you how many mines touch that square.
Work out where they are, flag them, and clear the rest of the board.

NO 50/50s. EVER.

The worst thing about minesweeper is getting to the end of a careful board, finding
two squares and no way to tell which one hides the mine, and losing a coin flip. That
loss has nothing to do with how well you played.

MineGrid deals a board, then checks it with a solver before handing it to you. If the
board cannot be finished by reasoning alone, it is thrown away and another is dealt.
Every board you get can be cleared without a single guess. When you lose, you got
something wrong — and there was something there to get right.

FOUR SIZES

• Normal — 8×10, 10 mines
• Hard — 9×12, 20 mines
• Expert — 10×14, 30 mines
• Master — 11×16, 42 mines, denser than the classic expert board

BUILT FOR A THUMB

• The whole board is one drawing surface, so it stays smooth even when a large area
  opens at once
• Dig / flag switch at the bottom, and a long press always does the other one
• Chording: tap a number whose mines are all flagged and the rest opens at once
• Flags you placed wrongly are crossed out when a board ends, so you can see where
  your reasoning went off
• Fastest time per size is kept on your device

NO ADS. NO SIGN-UP. WORKS OFFLINE.

There are no adverts, no accounts and no in-app purchases. Boards are generated on
your phone, so it works with no connection at all.

PRIVACY

MineGrid does not ask for your name, email or phone number, and requests no camera,
microphone, location or contacts permission. Your record is kept on your phone. See
the privacy policy for the full detail.
```

| 字段 | 值 |
| --- | --- |
| App type / Category | **Game** / **Puzzle** |
| Tags | Puzzle · Brain games · Logic · Classic · Single player |
| Contact email | `appaztra@outlook.com` |

素材（2026-10-29 实测尺寸全部合规）：
```
listings/minegrid/store/icon-512.png          512×512     RGBA
listings/minegrid/store/feature-graphic.png   1024×500    24 位无 alpha ✓
listings/minegrid/store/screenshot-1.png      1200×2400   2:1 ✓
listings/minegrid/store/screenshot-2.png      1200×2400   2:1 ✓
```

### 5.2 DaySpan

**App name**
```
DaySpan
```

**Short description**（75 字符）—— **用这一版**
```
Days between two dates, add or subtract days, count business days. Offline.
```

> 仓库早期文档里那版是 89 字符，**超 Play 的 80 上限**，别用。

**Full description**
```
Three things, done properly: how far apart two dates are, what date falls N days from a given
one, and how many working days a range contains.

CORRECT ON THE AWKWARD DATES

Leap years, month ends and daylight saving are where date tools quietly go wrong. Adding one day
to the date a clock change falls on can land you on the wrong day; 31 January plus one month is
28 or 29 February, not 3 March. Those cases are covered by tests, not by hope.

WHAT YOU GET

• Days between two dates — with or without counting both end dates
• Add or subtract days from any date, optionally skipping weekends
• Count business days across any range
• See the same span as weeks, business days and weekend days at once
• Any date from 1900 to 2200

NO ADS. NO SIGN-UP. WORKS OFFLINE.

There are no adverts, no accounts and no in-app purchases.

PRIVACY

DaySpan does not ask for your name, email or phone number, and requests no camera,
microphone, location or contacts permission. See the privacy policy for the full detail.
```

| 字段 | 值 |
| --- | --- |
| App type / Category | App / **Tools** |
| Tags | Tools · Productivity · Calendar · Offline · No ads |
| Contact email | `toolsa069@gmail.com` |

素材（2026-10-29 实测尺寸全部合规）：
```
listings/dayspan/store/icon-512.png          512×512     RGBA
listings/dayspan/store/feature-graphic.png   1024×500    24 位无 alpha ✓
listings/dayspan/store/screenshot-1.png      1200×2400   2:1 ✓
listings/dayspan/store/screenshot-2.png      1200×2400   2:1 ✓
```

> **长描述里的承诺是被测试保着的**，不能随手改：
> MineGrid 的「每局都能纯推理解出」由生成器里的 solver 校验；
> DaySpan 的「闰年 / 月末 / 夏令时都对」由 `date_math_test.dart` 覆盖。
> 哪天把那些测试删了，**必须先把对应的宣传语删掉**。

---

## 6. Production release（最后才做）

Play **只收 AAB，不收 APK**。两个包的 AAB 已构建并签名，2026-10-29 用
`jarsigner -verify` 实查过，都是 `jar verified`：

```
listings/minegrid/build/app/outputs/bundle/release/app-release.aab   49,318,517 B
listings/dayspan/build/app/outputs/bundle/release/app-release.aab    53,578,510 B
```

两个都是 `versionCode 1` / `versionName 1.0.0`（`pubspec.yaml` 里 `version: 1.0.0+1`）。

> **别拿错文件。** `build/app/intermediates/` 下面也有一个叫
> `intermediary-bundle.aab` 的，体积大得多（一百多 MB），那个**不是**要传的东西。
> 认准 `outputs/bundle/release/app-release.aab`。

Release notes（两个通用）：
```
First release.
```

Countries：按你的投放计划选。Rollout：100%。

---

## 7. 提交后怎么看状态

**不要信 App 列表里那两个字段。** 列表上长期显示 "Internal testing" 之类的字样，
那说的是**轨道**，不是审核状态。真正的状态在 `Publishing overview`。

实查是否真的上架，用商店页返回码，别靠后台文字：

```bash
curl -s -o /dev/null -w "%{http_code}\n" "https://play.google.com/store/apps/details?id=com.pinehollow.minegrid5083"
```

`404` = 还没上架，`200` = 已上架。（TileFit 当初就是靠这个确认的：404 → 200。）

审核一般几小时到 7 天，新账号偏慢。

---

## 8. 我不代做的事

- **Content rating 问卷**：法律声明，必须你本人提交。
- **Netlify 部署**：第 0 节那两个文件得你拖上去（我没有那个账号的登录态）。
- **选择投放国家**：商业决定。
