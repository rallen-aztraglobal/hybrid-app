# AppsFlyer OneLink 拉活链接配置指南（Android / OPPO）

可以在 **AppsFlyer 用 OneLink 配置拉活链接，但 App 本身必须支持通过链接打开**。只在 AF 后台填参数，无法让原本不支持的 App 获得唤起能力。下面以 **Android／OPPO 包**为例。[Knowledge Base](https://support.appsflyer.com/hc/en-us/articles/207032246-Create-a-OneLink-template?utm_source=chatgpt.com)

## 1. App 内需要研发支持什么？

| 支持项 | 研发需要做什么 | 是否必需 |
| --- | --- | --- |
| Android App Links | 在 `AndroidManifest.xml` 注册 OneLink 域名，配置 `intent-filter`、`autoVerify`，让系统验证域名与 App 的关联 | 与 URI scheme 至少支持一种，推荐配置 |
| URI scheme | 注册例如 `yourappoppo://home`，使这个地址能够打开对应 App | 建议作为备用唤起方式 |
| AppsFlyer SDK | 正常初始化、启动，供 AF 记录打开及归因；需要衡量后续转化时，继续上报相关事件 | 使用 AF 统计拉活需要 |
| 页面跳转逻辑 | 接收深链参数，把用户送到首页、活动页等目标位置 | 跳指定页面时需要 |

App Links 和 URI scheme 的注册都需要在 App 代码里完成。**URI scheme 不是绝对必填；App Links 配置完整且验证成功时，也能直接打开 App。只在 AF 填 SHA-256 仍不够，App 内还必须注册对应域名。** [dev.appsflyer.com](https://dev.appsflyer.com/hc/docs/dl_android_init_setup?utm_source=chatgpt.com)

如果需要打开活动页，推荐接入 AppsFlyer **UDL（统一深度链接）**：通过 `onDeepLinking()` 接收 `deep_link_value`，再由 App 执行跳转。例如双方约定 `home` 代表首页、`rewards` 代表奖励页。单纯填写参数不会自动生成页面跳转逻辑。[dev.appsflyer.com](https://dev.appsflyer.com/hc/docs/dl_android_unified_deep_linking?utm_source=chatgpt.com)

## 2. AppsFlyer 后台怎么配置？

### ① 开启 App 的再互动归因

进入目标 App：

`Settings → App settings → Re-engagement attribution`

开启该功能。如果投放 Meta 等自归因媒体，还需要在对应的 `Active integrations` 中开启媒体的再互动归因。[Knowledge Base](https://support.appsflyer.com/hc/en-us/articles/207033786-Retargeting-attribution-guide?utm_source=chatgpt.com)

### ② 创建或编辑 OneLink 模板

进入：

`Engage → OneLink management → 创建／编辑模板`

选择准确的 Android App，然后配置：

| 模板位置 | 配置内容 |
| --- | --- |
| **When app is installed** | 开启 Android App Links，填写手机实际安装包所用签名证书的 SHA-256 |
| App Links 生成的代码 | 发给研发，加入 App 的 `AndroidManifest.xml` |
| URI scheme／Fallback | 填写研发已在 App 内注册的地址，例如 `yourappoppo://home` |
| **When app isn’t installed** | 设置未安装用户的商店或网页去向 |

这些设置负责“链接如何打开 App、未安装时跳到哪里”。[Knowledge Base](https://support.appsflyer.com/hc/en-us/articles/207032246-Create-a-OneLink-template?utm_source=chatgpt.com)

如果 App **只上架 OPPO**，AF 中的应用应按 **Published out of store** 添加，并配置 OPPO 商店跳转和必要的网页备用地址。[Knowledge Base](https://support.appsflyer.com/hc/en-us/articles/360019130678-Bulletin-OneLink-redirection-to-third-party-Android-app-stores?query=3rd+party+store&utm_source=chatgpt.com)

### ③ 在模板下创建拉活链接

创建 OneLink 自定义链接时，设置：

- **Media source、Campaign**：标识渠道和活动。
- **Retargeting：开启**，对应 `is_retargeting=true`。
- **Re-engagement window**：例如设为 7 天，表示拉活后用于衡量后续事件的归因窗口。
- **Deep link value**：填写研发已支持的页面值，如 `home`。
- **Ignore active users**：按业务需要设置不活跃窗口；测试时要确认测试设备没有被排除。[Knowledge Base](https://support.appsflyer.com/hc/en-us/articles/208874366-Create-deep-linking-and-redirection-links-for-your-campaigns-with-OneLink?utm_source=chatgpt.com)

## 3. 链接示例

下面以短信召回、打开首页为例，域名和模板 ID 都是占位示例：

```text
https://yourbrand.onelink.me/ABCD?pid=sms_owned&c=recall_nov&is_retargeting=true&af_reengagement_window=7d&deep_link_value=home&af_dp=yourappoppo%3A%2F%2Fhome
```

| 参数 | 作用 |
| --- | --- |
| `is_retargeting=true` | 标记为拉活归因链接 |
| `af_reengagement_window=7d` | 拉活后的事件归因窗口 |
| `deep_link_value=home` | 由 App 解析后跳转首页 |
| `af_dp=…` | 编码后的 URI scheme，用作备用唤起地址 |

其中，**`is_retargeting=true` 负责归因标记，App Links／URI scheme 负责打开 App**。付费媒体投放时，应使用对应媒体集成生成的链接及参数。[Knowledge Base](https://support.appsflyer.com/hc/en-us/articles/207033786-Retargeting-attribution-guide?utm_source=chatgpt.com)

## 4. 怎么验收？

用已安装、已打开过 App 的真机，从实际投放入口点击 OneLink，检查：

1. App 完全关闭和处于后台时，都能正常打开。
2. 能进入约定页面；需要登录的页面，建议登录后继续跳转。
3. AF 的 `Overview → View type → Retargeting` 能看到正确渠道的再互动记录。
4. 未安装时，能跳到正确商店或备用网页。[dev.appsflyer.com](https://dev.appsflyer.com/hc/docs/dl_android_init_setup?utm_source=chatgpt.com)

**你现在最先需要向研发确认的是：当前线上版本已注册的 URI scheme、是否已注册 OneLink 域名，以及是否接入 UDL。** 这三项决定后台配置后能否直接使用，还是需要先更新 App。
