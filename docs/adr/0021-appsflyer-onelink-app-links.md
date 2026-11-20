# ADR-0021: AppsFlyer OneLink 拉活——渠道级 OneLink 子域名，按变体生成 App Links

- **状态**：已采纳
- **背景**：要用 AppsFlyer OneLink 给全部商店渠道包做拉活（需求：`docs/prd/AppsFlyer_OneLink_Android_OPPO_拉活配置指南.md`；答复：`docs/prd/AppsFlyer_OneLink_拉活_待确认问题.md`）。已确认：
  - 只针对更新到新版本的用户，新版本上架后由开发者账号开启强制更新；
  - 只拉回首页，不做页面路由（App 是 WebView 壳，页面都在 H5）；
  - 一个包一个 OneLink 子域名（形如 `bpocmk001.onelink.me`）；
  - 归因只看 AppsFlyer。

  scheme 部分已经由 ADR-0020 解决（scheme = applicationId），本 ADR 处理 App Links。
- **决策**：
  1. 渠道新增字段 `af_onelink_host`（API 字段 `afOneLinkHost`），空串 = 未配置。服务端负责规范化：转小写；如果粘贴的是整条链接，自动提取 host。规范化后只接受 `xxx.onelink.me`，并且**跨渠道唯一**。
  2. 链路与 Adjust 的 `adjustBpRawEvents` 一致：Console 配置 → manifest 下发 → CLI 渲染 `app/appsflyer-onelink.json`（键为 applicationId；被 gitignore）→ `app/build.gradle` 用 `androidComponents.onVariants` 旁路，只给配置了子域名的变体生成一份 overlay manifest，里面是一条 `autoVerify` 的 https intent-filter（只限 host，不限 path）。生成任务与 Adjust 短链共用同一个通用任务类。
  3. 不接 UDL，运行时不改代码：AF SDK 原本就在 init/start，`singleTask` + `onNewIntent` 里调了 `setIntent`，足以完成再互动归因。冷启动加载首页，热启动保持当前页面。
- **理由**：
  - 多个包对同一个 host 都验证了 App Links，系统会弹选择器，所以 host 必须一包一个，也就必须是渠道级字段，并且要校验唯一。
  - 子域名是运营在 AF 后台逐个创建的，没有可推导的规则，只能配置。
  - 「没配置 = 现状」：没配置的包不生成任何文件、不注册任何任务，manifest 与改动前完全一致，不会出现在系统的「默认打开」列表里（沿用 ADR-0018 评审时定下的做法）。
  - 不动 `loadChannels` / `productFlavors`（ADR-0004）。
- **后果**：
  - 正面：运营在 Console 填一个字段、重新打包即可；短信、浏览器等入口可以直接唤起，不依赖 scheme。
  - 负面：改子域名需要重新打包发版（intent-filter 是编译期生成的）；只支持 `onelink.me`，以后要用 AF 自定义品牌域名时，需要在 App 里调 `setOneLinkCustomDomain`，并放开校验。
  - 负面：**Android 10/11（minSdk 29）对同一个 App 的所有 autoVerify 域名是「全过或全不过」**：同一个包如果同时配了 Adjust 短链（BP 原始事件）和 OneLink，只要有一边没登记证书指纹，两边的 App Links 都会失效；Android 12 起按域名分别验证。截至 2026-11-20，线上所有品牌都没有配置 Adjust 短链 host，暂时不会触发；以后开启时，两边后台都要登记 SHA-256。
  - 负面：子域名唯一性由 service 层「先查再写」保证，数据库没有唯一约束，理论上存在并发竞态。运营是手工填写，概率极低，暂不处理；真出现时，可以改成可空列加 UNIQUE 索引（空值存 NULL）。
  - 跟进：AF 后台每个包都要填 SHA-256（按渠道实际使用的签名 key 填：默认 key 一个指纹，`emptyapp` 老渠道是另一个，见 ADR-0016），App Links 才能验证通过；以后如果要跳到指定页面，再另行决策接入 UDL。
- **备选**：
  - 品牌级共用一个 OneLink 域名、用 path 区分包：同品牌的包会共享同一个 host 的验证，仍然会弹选择器 → 放弃。
  - 子域名按 flavor 自动推导：AF 子域名是人工创建的，没有固定规则；一旦推错，验证会静默失败 → 放弃。
