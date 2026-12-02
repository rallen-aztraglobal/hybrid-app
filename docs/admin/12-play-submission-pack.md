# Play Console 上架资料包 —— UnitShift / DaySpan / MineGrid

> 目标账号：`6139724649009575115`（新账号，**不是** LO AND CO LLC `7263958457495522903`）
> 生成日期：2026-10-14
> 所有数值从仓库文件与各后台**实读**，不是回忆。

---

## 0. 顺序 —— 这一条最重要

TileFit 在 9/18 吃过一次**系统自动驳回**（提交 4:20、驳回 4:24，只隔 4 分钟，
通知中心无任何记录）。原因是：**只提交了 Production 发布，但 Data safety 问卷没填完。**

所以三个 App 一律按这个顺序：

```
①  Create app（建条目）
②  App content —— 全部项填完
③  Store listing —— 文案与素材
④  最后才 Production → Create release
```

**顺序反了就会吃那个 4 分钟驳回。**

---

## 1. Create app

| 字段 | UnitShift | DaySpan | MineGrid |
| --- | --- | --- | --- |
| App name | `UnitShift` | `DaySpan` | `MineGrid` |
| Package name | `com.mossgate.unitshift4610` | `com.haymoor.dayspan3306` | `com.pinehollow.minegrid5083` |
| App or game | **App** | **App** | **Game** |
| Default language | en-US | en-US | en-US |
| Free or paid | Free | Free | Free |

**Package name 一定复制粘贴，不要手打。** 后面那串数字打错，Play 上那个包名就永久废掉，
再也不能用正确的包名建条目。每个都点一次 `Check availability`。

底部三个声明勾选框（Developer Program Policies / Play App Signing / US export laws）
是法律声明，**由你本人勾**。

---

## 2. App content

### 三个 App 完全相同的部分

| 项 | 答案 |
| --- | --- |
| App access | All functionality is available without special access |
| Ads | **No**（三个包都没有任何广告 SDK） |
| Target audience | **18 and over** —— 见下方说明，不能勾低龄段 |
| Government apps | No |
| Financial features | None of these |
| Health | No（三项全 No） |
| Content rating | 无暴力 / 性内容 / 粗俗语言 / 赌博 / 用户间交流 / UGC → 预期 Everyone · PEGI 3 |

> **Target audience 为什么必须排除儿童**：三个包都带
> `com.google.android.gms.permission.AD_ID`（AppsFlyer / Adjust 带进来的）。
> Play 的家庭政策**禁止**面向儿童的应用收集广告 ID，勾了低龄段会直接冲突。
> 我实读了三个包构建后的合并 manifest，`AD_ID` 都在（阳性对照 INTERNET 同时命中，
> 确认读的是对的文件）。

> **Content rating 问卷必须你本人提交** —— 那是法律声明。

### 隐私政策 URL（2026-10-14 实测全部 HTTP 200）

| App | URL |
| --- | --- |
| UnitShift | `https://thriving-banoffee-396732.netlify.app/` |
| DaySpan | `https://stellular-gumption-304771.netlify.app/` |
| MineGrid | `https://benevolent-moxie-f5b881.netlify.app/` |

---

## 3. Data safety —— 三个 App 完全相同

三个包的权限一字不差（各 9 条，含 `AD_ID` 与 `POST_NOTIFICATIONS`），
SDK 也相同，所以申报口径一致。

### 第 2 步 Data collection and security

| 问题 | 答 |
| --- | --- |
| Does your app collect or share any of the required user data types? | **Yes** |
| Is all of the user data collected encrypted in transit? | **Yes**（全 HTTPS） |
| Account creation methods | **一个都不勾**（无账号、无登录）。有 "None" 选项就选它 |

### 第 3 / 4 步 Data types 与用途

勾这三类，其余全部不勾：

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
> 不要勾 `App functionality` —— 网关判定用的是 bundleId/timezone，不用设备 ID；
> 推送 Google 明确归在 Developer communications 下。

**② Location → Approximate location**

| 子问题 | 答 |
| --- | --- |
| Collected / Shared | 只勾 **Collected** |
| Processed ephemerally? | No |
| Required or optional? | **Users can choose**（Optional） |
| 用途 | Analytics · Advertising or marketing |

> App 本身**没有任何定位权限**。要申报是因为 AppsFlyer / Adjust 做归因时，
> 数据发到它们服务器，服务器据 IP 出国家级报表 —— Google 要求第三方 SDK 采集的也要报。

**③ App activity → App interactions**

| 子问题 | 答 |
| --- | --- |
| Collected / Shared | 两个都勾 |
| Processed ephemerally? | No |
| Required or optional? | Optional |
| 用途 | **Analytics** |

**其余项**：传输加密 Yes；能否请求删除数据 —— 按你们实际流程答（隐私政策页上有联系邮箱，
走邮件申请就选「用户可以请求删除」）。

---

## 4. Store listing

### UnitShift

**App name**
```
UnitShift
```

**Short description**（77 字符）
```
Type a number once and every unit updates at the same time. No target picker.
```

**Full description**
```
Most converters make you pick a unit to convert from, then pick a unit to convert to,
then read one number. Change your mind about the target and that is two more taps.

UnitShift lists the whole category at once. Type 5 and you see it in metres, feet,
inches, miles and everything else in that category, all at the same time. There is no
target to pick.

Tap any row to make it the source. The number you were looking at stays put — 5000 g
becomes 5000 g, not 5 kg — so you can chain conversions without losing your place.
Long-press a row to copy that value.

TEN CATEGORIES

Length · Mass · Temperature · Area · Volume · Speed · Time · Data · Pressure · Energy

THE NUMBERS ARE RIGHT

Conversion factors are the exact defined values, written out in full: 1 in = 0.0254 m,
1 lb = 0.45359237 kg, 1 mile = 1609.344 m. Rounded-off factors drift on long
conversions.

Temperature is handled separately because it has an offset, not just a factor —
0°C is 32°F, not 0°F. That is the classic converter bug and it is covered by a test
here.

US and imperial units are listed separately where they differ, because they really do
differ: a US gallon is 3.785 L and a UK gallon is 4.546 L, about 20% apart. Data has
both the binary prefixes (KiB, MiB, GiB) and the decimal ones (KB, MB, GB), since
drive makers and operating systems do not use the same one.

BUILT-IN KEYPAD

The number pad is part of the app, not the system keyboard — so the layout never jumps
around, the keys are large, and nothing but digits can get in.

NO ADS. NO SIGN-UP. WORKS OFFLINE.

There are no adverts, no accounts and no in-app purchases. Everything is computed on
your phone, so it works with no connection at all.

PRIVACY

UnitShift does not ask for your name, email or phone number, and requests no camera,
microphone, location or contacts permission. The numbers you type are never saved.
See the privacy policy for the full detail.
```

| 字段 | 值 |
| --- | --- |
| App type / Category | App / **Tools** |
| Tags | Tools · Utilities · Productivity · Calculator · Offline |
| Email | `toolsa069@gmail.com` |

素材：
```
listings/unitshift/store/icon-512.png          512×512
listings/unitshift/store/feature-graphic.png   1024×500
listings/unitshift/store/screenshot-1.png      1200×2400
listings/unitshift/store/screenshot-2.png      1200×2400
```

---

### DaySpan

**App name**
```
DaySpan
```

**Short description** —— **用这个 75 字符版，不要用仓库文档里的**
（文档里那版 89 字符，**超 Play 上限 80**）：
```
Days between two dates, add or subtract days, count business days. Offline.
```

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
| Email | `toolsa069@gmail.com` |

素材：
```
listings/dayspan/store/icon-512.png          512×512
listings/dayspan/store/feature-graphic.png   1024×500
listings/dayspan/store/screenshot-1.png      1200×2400
listings/dayspan/store/screenshot-2.png      1200×2400
```

---

### MineGrid

**App name**
```
MineGrid
```

**Short description**（79 字符）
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
| Email | `appaztra@outlook.com` |

素材：
```
listings/minegrid/store/icon-512.png          512×512
listings/minegrid/store/feature-graphic.png   1024×500
listings/minegrid/store/screenshot-1.png      1200×2400
listings/minegrid/store/screenshot-2.png      1200×2400
```

> **长描述里的承诺是被测试保着的**，不能随便改：
> MineGrid 的「每局都能纯推理解出」由生成器里的 solver 校验；
> DaySpan 的「闰年/月末/夏令时都对」由 `date_math_test.dart` 覆盖。
> 如果哪天把那些测试删了，**必须先把对应的宣传语删掉**。

---

## 5. Production release

| App | AAB（已验签，放在桌面） |
| --- | --- |
| UnitShift | `C:\Users\User\Desktop\play-upload\com.mossgate.unitshift4610-v1.aab`（48M，`O=Mossgate`） |
| DaySpan | `C:\Users\User\Desktop\play-upload\com.haymoor.dayspan3306-v1.aab`（52M，`O=Haymoor`） |
| MineGrid | `C:\Users\User\Desktop\play-upload\com.pinehollow.minegrid5083-v1.aab`（48M，`O=Pinehollow`） |

三个都一样：

```
Release name   1 (1.0.0)
Release notes  <en-US>
               First release.
               </en-US>
```

`<en-US>` 标签**必须保留**，Play 靠它认语言；只替换中间那行占位文字。

> **文件在你本地，VPS 里访问不到。** 远程桌面里 `Ctrl+C` / `Ctrl+V` 可以直接把文件复制过去。
> 大文件建议压缩后传。粘不了就关掉远程再开一次。

最后一步 **Start rollout to Production** 和确认框，**由你本人点**。

---

## 6. 过往踩过的坑（都是真发生过的）

### 关于 Play Console

| 坑 | 教训 |
| --- | --- |
| **App content 没填完就点 Production 发布** | 4 分钟内被系统自动驳回，通知中心没有任何记录，很容易误判成政策问题。按本文第 0 节的顺序做 |
| **把 Internal testing 当成已上架** | Dashboard 的 `App status` 显示的是「已生效的最高轨道」。发了内测不等于上架，商店里搜不到 |
| **Netlify 默认把 Drop 上传的站点设为 Private**（匿名访问 401） | 控制台里只有一个很小的 Private 标签，极易漏看。**必须用 curl 实测**，别信控制台显示 |
| **审核期间改东西** | 会把改动拖进同一次审核，时间重新算。`Remove changes` 会把整批撤出队列重排 |
| **短描述超 80 字符** | 仓库文档里 RepTimer 写了 84 字、DaySpan 写了 89 字，都超限。**填之前数一遍**，别照抄文档 |
| **手机截图长宽比超 2:1** | 1080×2400 是 2.22:1，会被拒。要**补边**到 1200×2400，不能裁剪（裁了切掉 UI） |
| **Feature graphic 带 alpha 通道** | 必须 24 位无 alpha |
| **versionCode 不能重复** | 同一 track 发过 versionCode 1 之后，再发必须递增。想只改「What's new」也得出新版本 |

### 关于读数据

| 坑 | 教训 |
| --- | --- |
| **从截图读 token** | 把 `jmnqnzl3ury8` 读成 `jmnqnzl3urj8`（`y` 看成 `j`），之后页面一直转圈，差点误判成浏览器卡死。**从 DOM 读或直接复制粘贴** |
| **`grep -rh` 压掉文件名** | 三个文件的输出看起来像一个文件的内容，导致把 `DEVELOPMENT_TEAM` 判成「误判、不用改」，结论完全反了。**逐文件查** |
| **`find \| head -1` 抓错文件** | 抓到 `intermediates/` 下的中间产物（127M）当成发布产物（47M）。发布 AAB 在 `outputs/bundle/release/` |
| **验证命令没有阳性对照** | `strings` 命令在这台机器上不存在，六个包全打了 ✓，实际每次都在空输入上比较。**每条验证都要有一个应当命中的对照** |

### 关于包本身

| 坑 | 教训 |
| --- | --- |
| **Flutter 签名配置缺失时会静默回退到 debug key** | 照样输出「构建成功」，传到 Play 才被拒。**构建后必须验签**，看证书 `O=` 对不对 |
| **`google-services.json` 下载下来含项目全部 App** | 直接放进包里等于在 APK 里明写另外十几个包的包名。**必须裁剪成只留本包一条 client** |
| **Adjust token 跨包复用** | 会把这个包的安装与会话归到别的 App 上。全仓库查一遍确保唯一 |
| **Console 改了文档没跟着改** | TickPad 从 gp 改挂 bp 后，两份文档留着旧值；LinkFlow 从 bp 改 AP 后文档也没跟。**改完 Console 顺手改文档** |
| **商店名与 `android:label` 不一致** | ColorStack 商店叫 Color Stack，装到手机上桌面名是 `BingoPlus`。同一批里刚有 App 因 Impersonation 被移除 |

### 这三个包的自检结果（2026-10-14）

| 检查 | UnitShift | DaySpan | MineGrid |
| --- | --- | --- | --- |
| 签名证书 | `O=Mossgate` ✅ | `O=Haymoor` ✅ | `O=Pinehollow` ✅ |
| 证书指纹与记录一致 | ✅ | ✅ | ✅ |
| `android:label` 与商店名一致 | ✅ | ✅ | ✅ |
| 包内无品牌字样 | ✅ | ✅ | ✅ |
| `google-services.json` 单 client | ✅ | ✅ | ✅ |
| 隐私政策站点匿名可访问 | ✅ 200 | ✅ 200 | ✅ 200 |
| 权限数 | 9 | 9 | 9 |

---

## 7. 我不代做的事

- 输入密码、登录账号、生成二次验证码
- 勾选任何法律声明（Developer Program Policies、US export laws、Play App Signing 条款）
- 提交 IARC 内容分级问卷
- 点 Start rollout / Publish 等实际发布按钮
- 写与实现不符的申报答案
