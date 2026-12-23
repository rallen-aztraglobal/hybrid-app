# Play Console — 各表单答案（Baccarat Road）

逐项照填即可。Data safety 另见 `DATA_SAFETY.md`；内部讨论与待定口径见
`SUBMISSION_NOTES.md`（**那份不要粘进 Console**）。

> **本包与其余上架包有三项必须不同**，不要照抄 UnitShift / MineGrid 那几份：
> 类别（Casino）、内容分级里的模拟赌博一问（是）、目标年龄段（只能 18+）。
> 其余各项仍与它们保持一致。

## 应用类型

| 字段 | 值 |
| --- | --- |
| 这是应用还是游戏 | **游戏** |
| 类别 | **Casino** |
| 免费或付费 | 免费 |
| 内含广告 | 否 |
| 应用内购买 | **否** |

> 「应用内购买 = 否」是本包的核心合规事实：筹码不能购买、不能兑换、没有真钱奖品。
> 一旦将来加了筹码内购，本文件、隐私政策、Data safety 三处都要同步改，
> 而且会触发 Play 对赌博类应用的另一套审查。

## 内容分级问卷（IARC）

分类选 **游戏 → 赌博 / Casino**。

| 问题 | 答案 |
| --- | --- |
| 暴力（写实 / 卡通 / 幻想） | 否 |
| 性内容、裸露 | 否 |
| 粗俗语言 | 否 |
| 毒品、酒精、烟草 | 否 |
| **赌博（含模拟赌博）** | **是 —— 模拟赌博，不涉及真实金钱** |
| 是否可用真实货币投注或赢取真实奖品 | **否** |
| 恐怖 / 惊吓元素 | 否 |
| 用户之间可以互动或交流 | 否 |
| 分享用户位置 | 否 |
| 允许购买数字商品 | 否 |
| 内含用户生成内容 | 否 |

**不要预设分级结果。** 模拟赌博在各评级机构口径不同（ESRB 通常给 Teen 并带
Simulated Gambling 描述符，PEGI 可能到 18），最终以问卷返回为准。
其余上架包预期的 Everyone / 3+ 在本包不适用。

## 目标受众和内容

| 字段 | 值 |
| --- | --- |
| 目标年龄段 | **仅 18 及以上** |
| 是否面向儿童 | 否 |
| 广告内容是否适合儿童 | 不适用（无广告） |

> 两条理由叠加：合并清单里有 `AD_ID`；且内容是模拟赌博。
> 勾任何低龄段都会与内容分级结果冲突，直接被驳回。

## 广告 ID

| 问题 | 答案 |
| --- | --- |
| 应用是否使用广告 ID | 是 |
| 用途 | Analytics · App functionality |

## 应用访问权限（App access）

选 **All functionality is available without special access**。
全部功能无需登录即可使用，不需要提供审核账号，也不需要上传演示视频。

## 核心功能说明（若表单要求描述）

> Baccarat Road is a single-player card game that simulates punto banco baccarat
> with play money. The player bets a chip amount on Player, Banker or Tie; the app
> deals the hands following the standard third-card rules and settles the bet. The
> result of every hand is plotted on the traditional bead plate and big road
> score boards, which is the point of the app — practising how to read a shoe.
>
> **The chips have no real-world value.** They cannot be purchased, sold, cashed
> out or exchanged for anything. There is no real-money wagering, no prizes, no
> in-app purchase, no login and no user-generated content. The balance, the shoe
> history and the commission toggle are the only things stored, and they stay on
> the device.

## 第三方 SDK 与用途（若表单要求列出）

> The app uses the Flutter SDK and the following third-party packages:
>
> - AppsFlyer and Adjust — install attribution and app-open/session analytics.
> - Firebase Cloud Messaging (firebase_core, firebase_messaging) — push
>   notifications.
> - webview_flutter — renders remote content inside the app.
> - url_launcher — opens links in the device browser.
> - flutter_timezone — reads the device's IANA time zone.
> - shared_preferences — remembers the chip balance, the shoe history and the
>   commission setting, locally on the device.
>
> These SDKs are configured according to their published documentation. No
> advertising is displayed in the app. The app requests only the INTERNET
> permission in its own manifest; the additional permissions visible in the merged
> manifest (AD_ID, install-referrer, C2DM receive, POST_NOTIFICATIONS, WAKE_LOCK,
> ACCESS_NETWORK_STATE) are declared by those SDKs.

## 知识产权

**⚠️ 待确认（2026-12-23 换图标之后）。** 换图标之前这一项是干净的，现在不是。

App 内部那部分仍然成立：牌桌、筹码、卡牌、路单全部由代码绘制，Baccarat 本身
是公有领域的传统纸牌游戏。有问题的是**图标** —— 现在用的是运营给的成品图，
不是为这个项目画的，来源和版权归属都还没人说得清。

中央那个蓝/绿/黄橙三色旋涡尤其要查。扑克牌、筹码、牌桌都是百家乐的东西，
唯独这个主体图形跟百家乐没有任何关系，看着像是从别处搬来的现成标志。要是它
属于某个在用的品牌，这一项勾 No 就是虚假申报 —— 而图标恰恰是审核员第一眼
看到的东西。

**查清来源之后**按下面两种情况之一填：

### A. 图标是原创或已获授权

选 **No third party intellectual property appears in my app**。

> Baccarat is a traditional card game in the public domain. The in-app artwork
> (table, chips, cards and score boards) is generated in code for this project.
> The launcher icon was produced for this app by its publisher. The app uses
> standard Flutter/Material UI components, contains no third-party casino brand,
> no licensed characters and no copyrighted music, and does not represent any
> real casino or gambling operator.

### B. 图标含第三方素材

别勾 No，也别蒙混过去 —— 换一张图标，比填完再被下架省事得多。

> 原来的英文写的是 "The app uses original artwork drawn for this project"。
> 换图标之后这句整体不再准确，所以 A 里拆成了「App 内美术」和「图标」两句
> 分开陈述。

## 是否按地理位置或语言改变行为

**待定 —— 口径见 `SUBMISSION_NOTES.md`，必须与其余上架包一致。**
不要凭印象填「否」：本包带 AB 面网关，服务端会按请求来源国家决定下发内容。

## 隐私政策 URL

`https://velvet-marzipan-384786.netlify.app/`

本包**专用**的 Netlify 站点，不与其他包共用。内容是 `store/privacy-policy.html` 改名 `index.html` 部署的，所以根路径直接就是政策页。

2026-11-24 实测（未登录）：HTTP 200、标题 `Privacy Policy — Baccarat Road`、发布者名 Robin Hugh、邮箱与包名正确、无残留占位符。

部署方式与其余包一致：把 `store/privacy-policy.html` 改名为 `index.html` 传上去，
根路径即政策页。建好后把 URL 回填到这里、`README_GATE.md` 和 `SUBMISSION_NOTES.md`。

> **改了仓库里的 `store/privacy-policy.html` 不等于线上改了** —— 静态托管是把文件传上去的，
> 改完必须重新部署一次，否则线上还是旧版。
>
> 页面里的发布者名必须是 **Robin Hugh**（Play 上显示的开发者名），不是运营主体名。
> 2026-10-21 起 Google 强制执行，LinkFlow 就是写成 Aztra Global 被拒的。

## 联系邮箱

`appaztra@outlook.com`

与其余游戏类上架包共用这一个地址。**这是运营的决定，不是漏填** ——
代价是支持邮箱会公开显示在商店页，多个包填同一个地址等于把它们公开关联起来；
取舍与理由见 `SUBMISSION_NOTES.md`。

## 提交前清单

- [x] keystore 与 `key.properties` 就位（`RELEASE_SIGNING.md`）
- [x] **Adjust App Token 与 OpenBLanding 事件 token 已回填** —— `p39vhlrmc2kg` / `3zd4wy`
- [x] **`google-services.json` 已放入 `android/app/`** —— 已裁剪成只留本包，`google_app_id` = `1:609439342540:android:a1edd2703804f6f7a98769`
- [x] 隐私政策 URL 已上线且可匿名访问 —— `https://velvet-marzipan-384786.netlify.app/`，实测 HTTP 200
- [ ] 支持邮箱 `appaztra@outlook.com` 能收信（发一封测试邮件确认，别只是看着像对的）
- [ ] 商店素材齐备（icon 512、特色图 1024×500 无 alpha、截图 ≤2:1）
- [ ] Data safety 口径已定并与其余包一致
- [ ] 「按地理位置改变行为」口径已定并与其余包一致
- [ ] Console 侧本包 listing 的网关配置已核对
- [ ] IARC 问卷由能代表发行方的人本人提交 —— **本包会被问到模拟赌博，
      答案见上表，不要让不了解口径的人代填**
