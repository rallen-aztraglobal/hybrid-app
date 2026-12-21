# 提交前的内部讨论 — Baccarat Road

**这份不要粘进 Console。** Console 里逐项要填什么见
[`PLAY_CONSOLE_FORM_ANSWERS.md`](PLAY_CONSOLE_FORM_ANSWERS.md)。

## 还缺的

| 项 | 状态 |
| --- | --- |
| 隐私政策线上地址 | ✅ `https://velvet-marzipan-384786.netlify.app/` |
| 支持邮箱收信验证 | ❌ 给 `appaztra@outlook.com` 发一封测试邮件，别只是看着像对的 |
| IARC 问卷 | ❌ 必须由能代表发行方的人**本人**提交 |
| 「按地理位置改变行为」口径 | ❌ 待定，必须与其余上架包一致 |
| Console 侧 listing 网关配置 | ❌ 待核对 |

已完成的：Adjust（`p39vhlrmc2kg` / `3zd4wy`）、Firebase、签名、商店素材、
推送、广告位、全部文档。

## 这个包和其余包的根本差异

其余 14 个上架包是拼图和工具，**只有这一个是赌场题材**。两层影响：

**申报层面**（必须不同，照抄会违规）：类别 Casino、内容分级勾模拟赌博、
目标年龄只能 18+。

**风险层面**（值得上面知道）：之前那批 A 面刻意选了和博彩无关的题材，B 面才是
博彩站。现在 A 面本身就是百家乐，审核员看到的关联性强很多。这是产品决策，
不是技术问题，但**做决定的人应该知道代价变了**。

同理，本包**不接 AdMob**。赌场题材接 AdMob 风险高，而且会和自有博彩素材同包。
见 [`docs/admin/16-ad-slots.md`](../../docs/admin/16-ad-slots.md)。

## 联系邮箱共用的取舍

`appaztra@outlook.com` 与其余游戏类上架包共用。

**代价是支持邮箱会公开显示在商店页** —— 多个包填同一个地址，等于把它们公开
关联起来，这和各包使用互不相关厂商命名空间的目的是矛盾的。

这是运营的决定，不是漏填。要彻底隔离就得一包一个邮箱，运维成本换隔离度，
目前选了前者。

## 隐私政策的发布者名

必须写 **Robin Hugh**（Play 上显示的开发者名），**不是** Aztra Global。

Google 自 2026-10-21 起强制执行这一条，**LinkFlow 就是因为写成 Aztra Global
被拒的**。本包的两份政策（`PRIVACY_POLICY.md` 和 `store/privacy-policy.html`）
从一开始就写对了，但部署时别用旧模板覆盖。

> 另外：其余包的 `PRIVACY_POLICY.md`（仓库副本）很多**还是旧的发布者名**，
> 只有 `.html` 改过。线上看的是 `.html`，所以不致命，但迟早要统一。

## 提交顺序别跳

1. 建应用条目
2. **App content 全部填完**（Data safety、内容分级、目标受众、广告 ID、隐私政策 URL…）
3. Store listing
4. **最后**才 Production

只提交 Production 而 App content 没填完，会被系统**几分钟内自动驳回**，
通知中心一条记录都没有。TileFit 当初就是这么被拒的。

## versionCode

当前 `pubspec.yaml` 里是什么就是什么。本包**从未上传过 Play**，所以首次上传
用现有值即可；之后每次更新都要加一。

改版本号必须重新编译，它在编译期烧进产物。

## 一个待确认的历史问题

runbook 附录里 tilefit 写的是 `com.emberlane.tilefit4482`，而代码和 Firebase 里
实际都是 `com.emberlane.tilefit8264`。代码与 Firebase 一致，所以多半只是附录写错。

**但如果当初在 Adjust 里按 4482 填了 App ID，那边的归因就是错的。**
和本包无关，顺手记一笔，别忘了查。
