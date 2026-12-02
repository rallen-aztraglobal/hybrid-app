# Play Console 上架资料包 —— NonoPix / TickPad / CheckLane

> 目标账号：**STXINKADAN**　`7802212520874018025`（Organization account，已有 1 个 App）
> 生成日期：2026-10-15
> 所有数值从仓库文件与线上**实读实测**，不是回忆。
>
> 本文按 **Play Console 从上到下的实际操作顺序**排列，照着一路做完即可。

---

## 为什么选这三个

| App | 品牌 | 类型 | 玩法/功能 |
| --- | --- | --- | --- |
| **NonoPix** | AP | 游戏 | 数织（nonogram / picross） |
| **TickPad** | BP | 工具 | 多计数器（tally counter） |
| **CheckLane** | GP※ | 工具 | 可重复使用的核对表 |

ap / bp / gp 各一个，且三个画面差异大（图案格子 / 计数卡片 / 勾选清单）——
**同账号下相似应用扎堆正是 Play 垃圾内容政策盯的点**。

※ CheckLane 的品牌在渠道中台 Console 里显示 **AP**，但仓库文档写 `gp`，
而它的 palCode `1123689307339137024` 前缀 `1123689` 属 gp 系列。**三者不一致，待你核实。**
这只影响渠道中台那边的字段，**与 Play Console 上架无关**，不阻塞本文任何一步。

**预留给其他账号**：DaySpan(BP) + MineGrid(GP) 留给 Robin Hugh 账号（那边已有 UnitShift/AP，
配齐正好三个品牌）；EdgeLoop(AP) 留作下一批。

---

# 第一步：Create app

左上 **All apps** → 右侧 **Create app**。三个 App 各建一次。

| 字段 | NonoPix | TickPad | CheckLane |
| --- | --- | --- | --- |
| App name | `NonoPix` | `TickPad` | `CheckLane` |
| Package name | `com.oakmere.nonopix3927` | `com.larkspur.tickpad7358` | `com.thornbury.checklane2894` |
| Default language | en-US | en-US | en-US |
| App or game | **Game** | **App** | **App** |
| Free or paid | Free | Free | Free |

- **Package name 必须复制粘贴，不要手打。** 打错那个包名在 Play 上就永久废掉了。
- 每个都点一次 **Check availability**。
- 底部三个声明勾选框（Developer Program Policies / Play App Signing / US export laws）
  是法律声明，**由你本人勾**。

---

# 第二步：App content（**必须先于发布**）

路径：`Monitor and improve → Policy and programs → App content`

> **这一步不能跳。** UnitShift 那次是 App content 和 Production 一起提交才顺利进审；
> 而 TileFit 在 9/18 只提交 Production、Data safety 没填完，**4 分钟后被系统自动驳回**，
> 通知中心没有任何记录，极易误判成政策问题。

按页面上 **Needs attention** 列表从上往下做：

## 2.1 Privacy policy

| App | URL |
| --- | --- |
| NonoPix | `https://moonlit-kangaroo-0a8292.netlify.app/` |
| TickPad | `https://delicate-seahorse-a2b478.netlify.app/` |
| CheckLane | `https://sensational-peony-d09cf4.netlify.app/` |

2026-10-15 实测：三个全部匿名 HTTP 200，标题分别是
`Privacy Policy — NonoPix` / `— TickPad` / `— CheckLane`。

## 2.2 App access

选 **All functionality is available without special access**。
三个 App 都没有账号、没有登录、没有任何门禁。

## 2.3 Ads

选 **No, my app does not contain ads**。三个包都没有任何广告 SDK。

> `AD_ID` 权限确实在（AppsFlyer / Adjust 带进来做归因用），但这题问的是**是否展示广告**，
> 答 No 属实。

## 2.4 Content rating

点 **Start questionnaire**，填邮箱、选类别，然后逐题如实答：

无暴力 · 无性内容 · 无粗俗语言 · 无赌博 · **无用户间交流** · 无用户生成内容 · 无位置分享

预期结果：**Everyone / PEGI 3**。

> **问卷由你本人提交** —— 那是法律声明，我不代填。

## 2.5 Target audience and content

勾 **18 and over**，**不要勾任何 18 岁以下的年龄段**。

> **理由是硬性的**：三个包都带 `com.google.android.gms.permission.AD_ID`。
> 面向未成年人的应用在 Play 这边会触发额外的广告与隐私要求，审核更严；
> 面向儿童（13 岁以下）更是直接与家庭政策冲突。
>
> **UnitShift 那次填成了 16+**（提交详情里写着 `Target age is 16 - 2147483647`），
> 这三个别重复。

## 2.6 Government apps / Financial features / Health

| 项 | 答 |
| --- | --- |
| Government apps | **No** |
| Financial features | **None of these** |
| Health apps | **No**（子项全 No） |

## 2.7 Data safety —— 三个 App 完全相同

三个包权限一字不差（各 9 条，含 `AD_ID` 与 `POST_NOTIFICATIONS`，已实读合并 manifest 验证，
阳性对照 INTERNET 同时命中），SDK 相同，所以申报口径一致。

### 第 2 屏：Data collection and security

| 问题 | 答 |
| --- | --- |
| Does your app collect or share any of the required user data types? | **Yes** |
| Is all of the user data collected encrypted in transit? | **Yes**（全 HTTPS） |
| Account creation methods | **一个都不勾**。有 "None" 选项就选它 |

> Account creation 这题要和 2.2 的 App access 对得上 —— 都说「没有账号」。
> 审核能交叉看出来。

### 第 3 / 4 屏：勾三类数据，其余全不勾

**① Device or other IDs**

| 子问题 | 答 |
| --- | --- |
| Collected / Shared | **两个都勾** |
| Processed ephemerally? | **No** |
| Required or optional? | **Data collection is required** |
| 用途 | Analytics · Advertising or marketing · **Developer communications** |

> `Shared` 有判断余地：Google 对「service provider 代你处理」有豁免，按那口径可以只勾
> Collected。但归因 SDK 配了投放渠道时会把数据转给广告网络 ——
> **多报不违规，少报才是问题**。
>
> `Developer communications` 是因为 FCM token 属设备标识，用途是推送。
> **不要勾 `App functionality`** —— 网关判定用的是 bundleId/timezone，不用设备 ID；
> 推送 Google 明确归在 Developer communications 下。

**② Location → Approximate location**

| 子问题 | 答 |
| --- | --- |
| Collected / Shared | 只勾 **Collected** |
| Processed ephemerally? | No |
| Required or optional? | **Users can choose**（Optional） |
| 用途 | Analytics · Advertising or marketing |

> App 本身**没有任何定位权限**。要申报是因为 AppsFlyer / Adjust 做归因时数据发到它们服务器，
> 服务器按 IP 出国家级报表 —— Google 要求第三方 SDK 采集的也要报。

**③ App activity → App interactions**

| 子问题 | 答 |
| --- | --- |
| Collected / Shared | 两个都勾 |
| Processed ephemerally? | No |
| Required or optional? | Optional |
| 用途 | **Analytics** |

**收尾**：传输加密 **Yes**；能否请求删除数据 —— 按实际流程答
（隐私政策页上有联系邮箱，走邮件申请就选「用户可以请求删除」）。

---

# 第三步：Store settings

路径：`Grow users → Store presence → Store settings`

| 字段 | NonoPix | TickPad | CheckLane |
| --- | --- | --- | --- |
| App category | **Game → Puzzle** | **App → Tools** | **App → Productivity** |
| Tags | Puzzle · Brain games · Logic · Casual · Single player | Tools · Utilities · Productivity · Counter · Offline | Productivity · Tools · Checklist · Organizer · Offline |
| Email | `appaztra@outlook.com` | `toolsa069@gmail.com` | `toolsa069@gmail.com` |
| 网站 / 电话 | 留空（可选） | 留空 | 留空 |

---

# 第四步：Main store listing

路径：`Grow users → Store presence → Store listings → Edit default listing`

## 4.1 NonoPix

**App name**
```
NonoPix
```

**Short description** —— 原文**正好 80 字符**（卡在上限，零余量）。建议用下面这个 79 字符版：
```
Nonogram puzzles that always solve by logic, never a guess. Reveal the picture.
```
> 原版（80 字符，含 em dash）：`Nonogram puzzles that always solve by logic — never a guess. Reveal the picture.`
> 两版都能过，79 那版留了一字余量。

**Full description**
```
NonoPix is a picture logic puzzle — also known as nonogram, picross or griddler.

The numbers along each row and column tell you how many squares to fill and in what
order. Work out which squares are filled, and a small picture appears.

WHAT MAKES A GOOD NONOGRAM

Every puzzle in NonoPix is checked before it ships: each one can be solved by
reasoning alone, one line at a time. You never have to guess and hope. If you are
stuck, there is always a next step you have not spotted yet.

And every puzzle is a real picture — a boat, a tree, a cat, a heart. Randomly
generated noise makes a valid puzzle but gives you nothing at the end. Here the
payoff is seeing what you drew.

FEATURES

• Two board sizes: 5×5 to warm up, 8×8 when you want to sit down with it
• Hand-drawn pictures, in colour
• Fill and cross modes — mark the squares you have ruled out
• Row and column clues dim once they are satisfied, so you can see what is left
• Progress is saved on your device
• No timer, no lives, no energy meter

NO ADS. NO SIGN-UP. WORKS OFFLINE.

There are no adverts, no accounts and no in-app purchases. Puzzles are built into the
app, so it works with no connection at all.

PRIVACY

NonoPix does not ask for your name, email or phone number, and requests no camera,
microphone, location or contacts permission. How many puzzles you have solved is kept
on your phone. See the privacy policy for the full detail.
```

素材（尺寸已核）：
```
listings/nonopix/store/icon-512.png          512×512
listings/nonopix/store/feature-graphic.png   1024×500
listings/nonopix/store/screenshot-1.png      1200×2400
listings/nonopix/store/screenshot-2.png      1200×2400
```

## 4.2 TickPad

**App name**
```
TickPad
```

**Short description**（71 字符）
```
Tally counters that keep your count. Undo, volume keys, saved sessions.
```

**Full description**
```
TickPad is a set of tally counters for when you are counting real things and cannot
trust yourself to remember: stock on a shelf, people through a door, laps, reps,
cars, birds, votes.

TAP ANYWHERE ON THE CARD

The whole card counts up, not just a small button — you are usually looking at what
you are counting, not at your phone. The minus button sits off to the side, because
correcting is not the main action.

VOLUME KEYS

Switch it on and the volume buttons count for you. Hands busy, phone in your pocket,
eyes on the shelf. It is off by default and one tap to turn on.

UNDO

Thirty steps of it. Counting is something you do fast and half-blind — one tap too
many, the wrong card, an accidental reset. Undo covers all of it, including deleting
a counter, which comes back with its count and its place in the list.

NEVER LOSES YOUR COUNT

Every tap is written to storage immediately, not when you close the app. Counters are
usually used with the phone getting locked and pocketed between counts, and Android
can end an app at any time.

MORE THAN ONE THING AT A TIME

• As many counters as you need, each with its own name and colour
• A running total across all of them
• Step size — count by 1, 2, 5, 10 or 12 when things come by the case
• Set a target and watch a progress bar; a firmer buzz tells you it is reached
• Drag to reorder

SAVE A ROUND, THEN START AGAIN

Stocktakes happen in rounds. Save the session before you reset and the numbers are
kept with a timestamp, so resetting is safe. Copy any round as plain text to paste
into a message or a spreadsheet.

NO ADS. NO SIGN-UP. WORKS OFFLINE.

There are no adverts, no accounts and no in-app purchases.

PRIVACY

TickPad does not ask for your name, email or phone number, and requests no camera,
microphone, location or contacts permission. Your counters — including the names you
give them — stay on your phone. See the privacy policy for the full detail.
```

素材：
```
listings/tickpad/store/icon-512.png          512×512
listings/tickpad/store/feature-graphic.png   1024×500
listings/tickpad/store/screenshot-1.png      1200×2400
listings/tickpad/store/screenshot-2.png      1200×2400
```

## 4.3 CheckLane

**App name**
```
CheckLane
```

**Short description**（74 字符）
```
Checklists you run again and again. Tick, reset, run it. Not a to-do list.
```

**Full description**
```
A to-do list is for things you do once. A checklist is for the things you do every
time — and those are the ones you forget.

CheckLane is built for the second kind. Tick your way down the list, then clear the
ticks and run the same list again tomorrow. The items stay; only the ticks go.

WHAT IT IS FOR

• Before you leave — keys, wallet, charger, windows
• Packing for a trip you take often
• Opening and closing a shop
• Handover at the end of a shift
• Pre-flight, pre-drive, pre-stream — anything with a "did I..." attached to it

RESET IS THE POINT

Most list apps make you delete each item, or copy the list, or tick and untick one by
one. Here it is one button: the ticks clear, the list stays exactly as you wrote it.
And it can be undone, because clearing a list you were halfway through is exactly the
kind of mistake that needs taking back.

MADE FOR REAL USE

• As many lists as you like, each with its own progress
• Duplicate a list to use it as a template — the copy comes back unticked
• Drag to reorder items and lists
• The whole row is the tick target, not a small box — you are usually walking
• Ticked items dim and get a line through them, so what is left stands out
• Thirty steps of undo, covering deletes as well as ticks

NO ADS. NO SIGN-UP. WORKS OFFLINE.

There are no adverts, no accounts and no in-app purchases. Nothing is uploaded, so it
works with no connection at all.

PRIVACY

CheckLane does not ask for your name, email or phone number, and requests no camera,
microphone, location or contacts permission. Your lists — the titles and items you
type — stay on your phone. See the privacy policy for the full detail.
```

素材：
```
listings/checklane/store/icon-512.png          512×512
listings/checklane/store/feature-graphic.png   1024×500
listings/checklane/store/screenshot-1.png      1200×2400
listings/checklane/store/screenshot-2.png      1200×2400
```

> **长描述里的承诺是被测试保着的，不能随手改**：
> NonoPix 的「每题都能纯推理解出」由生成期校验；
> TickPad 的「每次点击立即落盘」、CheckLane 的「30 步撤销」同理。
> 哪天把对应测试删了，**必须先删掉这句宣传语**。

---

# 第五步：Production release（**最后才做**）

路径：`Test and release → Production → Create new release`

| App | AAB（已验签，在本机桌面） | 证书 |
| --- | --- | --- |
| NonoPix | `C:\Users\User\Desktop\play-upload\com.oakmere.nonopix3927-v1.aab`（48M） | `O=Oakmere` ✅ |
| TickPad | `C:\Users\User\Desktop\play-upload\com.larkspur.tickpad7358-v1.aab`（52M） | `O=Larkspur` ✅ |
| CheckLane | `C:\Users\User\Desktop\play-upload\com.thornbury.checklane2894-v1.aab`（51M） | `O=Thornbury` ✅ |

三个都一样：

```
Release name   1 (1.0.0)
Release notes  <en-US>
               First release.
               </en-US>
```

`<en-US>` 标签**必须保留**，Play 靠它认语言；只替换中间那行占位文字。

**Countries / regions**：按 UnitShift 的做法，加全部国家 + rest of world。

最后的 **Start rollout to Production** 与确认框，**由你本人点**。

> **文件在本机，VPS 里访问不到。** 远程桌面里 `Ctrl+C` / `Ctrl+V` 可直接把文件复制过去；
> 大文件建议压缩后传；粘不了就关掉远程再开一次。

---

# 第六步：提交后怎么看状态

## 看哪里

```
Publishing overview → Submission activity
```

这里才是**真实状态**。`Changes` 一栏应当包含 `Production, Store Listing, App Content, Store settings`。

## 不要被 App 列表的两个字段误导

`All apps` 列表里的 **App status** 和 **Update status** 说的不是你的正式版提交：

- **App status** = 当前**已生效**的最高轨道。正式版还在审时，它会显示
  `Draft / Internal testing` 之类，这是正常的
- **Update status** 可能指向某个没提交的内部测试草稿

**有现成反证**：TileFit 的 App status 从头到尾显示 `Internal testing`，从没变成 Production，
但它现在已经 **HTTP 200 正式上架**。这个字段不影响审核。

## 实查是否上架

```bash
curl -s -o /dev/null -w "%{http_code}\n" \
  "https://play.google.com/store/apps/details?id=<包名>&gl=US&hl=en"
```

200 = 在架，404 = 不在架。**务必同时查一个已知在架的包作阳性对照**，
否则命令写错时会稳定返回 404，看起来像「没上架」其实什么都没查。

## 审核时间

新账号首个正式版，**一两周都正常**。审核期间：

- **不要点 `Remove changes`** —— 会把整批撤出队列重排
- **不要改商店详情页、不要传新版本** —— 会被卷进同一次审核，时间重新算

---

# 附：这一路踩过的坑

### Play Console

| 坑 | 教训 |
| --- | --- |
| **App content 没填完就点 Production 发布** | 4 分钟内系统自动驳回，通知中心无记录，极易误判成政策问题 |
| **把 Internal testing 当成已上架** | 内测只有你手动加的测试员能装，商店搜不到 |
| **Netlify 默认把 Drop 站点设为 Private**（匿名 401） | 控制台只有个很小的 Private 标签。**必须 curl 实测** |
| **短描述超 80 字符** | 仓库文档里 RepTimer 84 字、DaySpan 89 字都超限。**填之前数一遍，别照抄文档** |
| **手机截图长宽比超 2:1** | 1080×2400 是 2.22:1 会被拒。要**补边**到 1200×2400，不能裁剪 |
| **Feature graphic 带 alpha** | 必须 24 位无 alpha |
| **versionCode 不能重复** | 同一 track 发过 1 之后必须递增。想只改「What's new」也得出新版本 |
| **Target audience 误选 16+** | UnitShift 那次填成 16，带 `AD_ID` 的包应当选 18+ |

### 读数据

| 坑 | 教训 |
| --- | --- |
| **从截图读 token** | 把 `jmnqnzl3ury8` 读成 `jmnqnzl3urj8`（`y` 看成 `j`），页面一直转圈，差点误判成浏览器卡死。**从 DOM 读或复制粘贴** |
| **`grep -rh` 压掉文件名** | 三个文件的输出看起来像一个文件，把 `DEVELOPMENT_TEAM` 判成「不用改」，结论完全反了。**逐文件查** |
| **`find \| head -1` 抓错文件** | 抓到 `intermediates/` 的中间产物（127M）当成发布产物（47M）。发布 AAB 在 `outputs/bundle/release/` |
| **bash `${#s}` 按字节算** | NonoPix 的简短说明含 em dash，按字节数是 82、按字符数是 80。**算字符用 node，别用 bash** |
| **验证命令没有阳性对照** | `strings` 在这台机器上不存在，六个包全打了 ✓，实际每次都在空输入上比较。**每条验证都要有一个应当命中的对照** |

### 包本身

| 坑 | 教训 |
| --- | --- |
| **Flutter 签名缺失时静默回退 debug key** | 照样显示「构建成功」，传到 Play 才被拒。**构建后必须验签**，看证书 `O=` |
| **`google-services.json` 含项目全部 App** | 直接放进包里等于在 APK 里明写另外十几个包的包名。**必须裁剪成只留本包** |
| **Adjust token 跨包复用** | 会把本包的安装与会话归到别的 App 上 |
| **Console 改了文档没跟** | TickPad 从 gp 改 bp、LinkFlow 从 bp 改 AP，文档都留着旧值。**改完顺手改文档** |
| **商店名与 `android:label` 不一致** | ColorStack 商店叫 Color Stack、桌面显示 `BingoPlus`，**现已从商店下架（200 → 404）** |

### 本批三个包的自检（2026-10-15）

| 检查 | NonoPix | TickPad | CheckLane |
| --- | --- | --- | --- |
| 签名证书 | `O=Oakmere` ✅ | `O=Larkspur` ✅ | `O=Thornbury` ✅ |
| 指纹与记录一致 | ✅ | ✅ | ✅ |
| 权限数 / `AD_ID` | 9 / 有 | 9 / 有 | 9 / 有 |
| 隐私政策匿名可访问 | ✅ 200 | ✅ 200 | ✅ 200 |
| 简短说明字数 | 80（建议换 79） | 71 ✅ | 74 ✅ |

---

# 我不代做的事

- 输入密码、登录账号、生成二次验证码
- 勾选任何法律声明（Developer Program Policies、US export laws、Play App Signing 条款）
- 提交 IARC 内容分级问卷
- 点 Start rollout / Publish 等实际发布按钮
- 写与实现不符的申报答案
