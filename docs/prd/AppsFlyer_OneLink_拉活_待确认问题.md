# AppsFlyer OneLink 拉活：待确认问题（已答复 2026-11-20）

> 关联需求：[AppsFlyer_OneLink_Android_OPPO_拉活配置指南.md](AppsFlyer_OneLink_Android_OPPO_拉活配置指南.md)
> 整理日期：2026-11-19

## 背景：App 现状与已定方案

| 项 | 现状 |
| --- | --- |
| AppsFlyer SDK | 已集成（6.17.0），所有包都在正常初始化 |
| URI scheme | **已定：一个包一个 scheme，值就是包名**，例如 `com.bingoplus.bpocmk70187.op://home`。旧的品牌 scheme（`bingo://`、`arenaplus://`）保留，只给存量链接用（同品牌所有包共用，装了多个包会弹选择器或唤错包）。**下一版开始生效** |
| App Links（OneLink 域名） | 未接入 |
| UDL（跳转指定页面） | 未接入，目前链接唤起后只打开首页 |
| 签名 | 13 个 OPPO 包都用同一把默认签名 key，所以 AF 后台只需要填**一个** SHA-256 |

线上 OPPO 包共 13 个：

| 品牌 | 包名 |
| --- | --- |
| ArenaPlus（4） | `com.arenaplus.johnc2010356.op` / `…357.op` / `…358.op` / `…359.op` |
| BingoPlus（9） | `com.bingoplus.bpocmk70187.op` / `…70277.op` / `…70282.op` / `…70283.op` / `…70284.op` / `…70285.op` / `…80054.op` / `…80055.op` / `…80056.op` |

---

## 一、决定开发范围的问题（需要先答）

### Q1. 老版本用户怎么拉活？⚠️ 最关键

拉活的对象是不活跃用户，他们手机上大多是**旧版本**。旧版本只认品牌 scheme，不认新的包名 scheme；新 scheme 要等新版本在 OPPO 上架、用户更新后才生效。

| 选项 | 说明 |
| --- | --- |
| A. 只投放已更新新版本的用户 | 唤起精确到包，但能覆盖的人群会少很多 |
| B. 过渡期 `af_dp` 先填品牌 scheme（如 `bingo://home`） | 能覆盖老用户；但用户装了多个同品牌包时，会弹选择器或打开别的包，归因也会落到别的包 |
| C. 先按 B 投，等新版本普及后切到 A | 折中方案 |

**需要确认**：选哪个？如果选 B 或 C，运营能否先评估一下目标用户里同时装了多个同品牌包的比例？

**回答**：✅ **A**。新版本上架后，在开发者账号里对活跃用户开启强制更新；`af_dp` 只填包名 scheme，不再使用品牌 scheme。

### Q2. 是只拉回首页，还是要跳到指定页面？

- **只回首页**：本次的 scheme 改动就够了，发版后即可使用。
- **要跳活动页**：需要研发接入 AppsFlyer UDL，并约定 `deep_link_value` 的写法。

研发建议：`deep_link_value` **直接写网页路径**（如 `/rewards`、`/promo/618`），App 自动拼上当前可用域名后打开。这样以后新增活动页不用发版，也不用双方逐个约定代号。

**需要确认**：
1. 是否需要跳转指定页面？首批有哪些页面？
2. 是否同意 `deep_link_value` 直接写网页路径？
3. 跳到需要登录的页面时，是由 H5 自己处理「登录后回到原页面」，还是需要 App 处理？

**回答**：✅ **只拉回首页**（App 是 WebView 壳，页面都在 H5）。本期不接 UDL，`deep_link_value` 可以不填。

### Q3. OneLink 的域名和模板

研发要把 OneLink 域名注册进 App（App Links），才能在短信、浏览器等入口稳定唤起。需要 AF 后台提供：

1. OneLink 子域名（形如 `xxx.onelink.me`）
2. 模板 ID（形如 `ABCD`），以及模板是怎么划分的：
   - **每个品牌一个模板**（ArenaPlus 一个、BingoPlus 一个），还是
   - **每个包一个模板**

模板的划分方式决定研发怎么做配置：按品牌划分最简单；按包划分的话，需要在后台为每个渠道新增配置项。

**回答**：✅ 格式为 `<子域名>.onelink.me`，例如 `bpocmk001.onelink.me`，**一个包一个子域名**。研发会在 Console 渠道上新增「AF OneLink 子域名」字段，由运营逐个包填写；填了才会在该包里注册 App Links，没填的包不受影响。

---

## 二、范围确认

### Q4. 只做 OPPO 的 13 个包，还是所有商店包一起做？

线上其他商店包：华为 8 个、小米 13 个、vivo 13 个、tr 7 个。

包名 scheme 已经对所有包生效，下次哪个包重新打包，哪个包就带上。范围主要影响两件事：App Links 要给哪些包配置，以及哪些包需要重新提审发版。

**回答**：✅ **全部商店包**。

### Q5. 拉活归因看 AppsFlyer 还是 Adjust？

`com.bingoplus.bpocmk70187.op` 目前同时接了 Adjust（BP 原始事件模式），其余 12 个 OPPO 包只有 AppsFlyer。本次按 AppsFlyer 做，那这个包的拉活数据只看 AF 就行吗？

**回答**：✅ **只看 AppsFlyer**。

---

## 三、AF 后台配置项（运营确认即可，不影响开发）

| # | 事项 | 状态 |
| --- | --- | --- |
| 1 | 13 个包在 AF 后台是否都已按 **Published out of store** 建好 app | |
| 2 | 每个 app 是否已开启 `Settings → App settings → Re-engagement attribution` | |
| 3 | 每个包在 OPPO 商店的详情页链接（用于配置「未安装时」跳转） | |
| 4 | App Links 用的 **SHA-256**：见下方，研发已提供 | ✅ 已提供 |

**SHA-256 证书指纹**（AF 模板「When app is installed → Android App Links」里填写）：

| 签名 key | 适用渠道 | SHA-256 |
| --- | --- | --- |
| 默认 key | **全部 54 个商店包**（华为 8 / 小米 13 / OPPO 13 / vivo 13 / tr 7），以及其他未特别标注的渠道 | `94:3F:7C:ED:A1:97:4B:70:B8:3D:18:05:72:D1:1C:C9:85:6B:CB:ED:F3:F4:27:2C:3A:61:BB:30:C8:E3:06:0D` |
| `emptyapp` key | 仅 `ap01018`、`ap01019`、`ap01021`、`ap01022`、`gzmkt031`（无商店归属的老渠道） | `D0:78:76:8A:98:01:BD:78:CE:B5:6D:B5:58:59:03:A1:1A:E4:D6:D7:BC:A0:3B:FD:5A:46:BB:AD:C5:5A:6B:BE` |

> ⚠️ 要填的是**用户手机上实际安装包**的签名。如果某个商店替开发者重新签名（例如华为 AppGallery 开通了「应用签名服务」），手机上的证书就会变成商店的 key，上面的指纹会对不上。首次验收时，请从商店下载一次安装包，核对一下证书指纹。

---

## 附：发版后链接怎么填（以只回首页为例）

```text
https://<OneLink子域名>/<模板ID>?pid=sms_owned&c=recall_nov&is_retargeting=true&af_reengagement_window=7d&af_dp=com.bingoplus.bpocmk70187.op%3A%2F%2Fhome
```

- `af_dp` 填**该包自己的包名** + `://home`，要做 URL 编码（`://` → `%3A%2F%2F`）。
- 每个包的 `af_dp` 都不同，不能跨包复用。
