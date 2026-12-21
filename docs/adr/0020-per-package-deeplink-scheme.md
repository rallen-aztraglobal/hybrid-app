# ADR-0020: deeplink scheme 按包区分——scheme = applicationId，品牌级 scheme 仅兼容保留

- **状态**：已采纳
- **背景**：要用 AppsFlyer OneLink 给已上架商店的渠道包（首批为 OPPO 的 13 个包：ap 4 个、bp 9 个）做拉活，OneLink 需要一个能唤起 App 的 URI scheme（`af_dp` / 模板里的 URI scheme 备用唤起地址）。现状是 scheme 按**品牌**注入（`app/build.gradle` brandConfig：ap=`arenaplus`、gp=`gzone`、bp=`bingo`），同品牌几十个小渠道包共用一个 scheme：用户装了两个同品牌包时，系统会弹选择器或唤错包，拉活归因也会落到别的包上。需求文档：`docs/prd/AppsFlyer_OneLink_Android_OPPO_拉活配置指南.md`。
- **决策**：
  1. 每个包新增一个**包级 scheme，值就是该包的 applicationId**（如 `com.bingoplus.bpocmk70187.op://home`）。在 `AndroidManifest.xml` 用 AGP 内置的 `${applicationId}` 占位符声明，**不改 Gradle**（ADR-0004）。
  2. **品牌级 scheme 保留不删**，只用来兼容存量链接（H5 写死的 `bingo://deposit-success-back` 充值回跳等）。
  3. 新投放链接（OneLink `af_dp`、模板 URI scheme）**一律用包级 scheme**；代码里处理 scheme 的地方同时认这两种（如 `BpStrategy.onDeepLinkIntent`）。
- **理由**：
  - applicationId 本来就是全局唯一的身份键（ADR-0009），拿来当 scheme 天然唯一，不需要新增配置字段，也不用人工维护映射。
  - 线上全部 applicationId 都只含小写字母、数字和点，符合 RFC 3986 对 scheme 的字符要求（以字母开头，只允许字母、数字、`+`、`-`、`.`）；Android 的 scheme 匹配区分大小写，全小写可以避开大小写问题。服务端从 2026-11-20 起强制 flavor 只能是小写（与前端一致），从源头保证派生出的 scheme 全小写。
  - 直接删品牌 scheme 会打断已上线 H5 的充值回跳（BP 的 AddToCart 归因），代价大于保留它。
- **后果**：
  - 正面：拉活/唤起精确到包；以后 H5 可以逐步把回跳地址迁到包级 scheme，彻底消除选择器问题。
  - 负面：品牌级 scheme 的选择器问题在存量链接上依然存在，要等 H5 迁移后才能下线；scheme 比较长，运营填 OneLink 时需要从 Console 复制，不能手敲。
  - 跟进：Console 渠道详情页展示 `<applicationId>://`，方便运营复制；scheme 只能唤起 App，要跳到指定页面还得接 AppsFlyer UDL（另行决策）；库里 `brand.scheme` 只是展示数据（CLI 不渲染），ap 品牌在库里是 `gzone`、实际是 `arenaplus`，需要订正。
- **备选**：
  - 在 Console 给每个渠道新增可编辑的 scheme 字段：要多维护一份配置、要改 Gradle 注入、还要做唯一性校验，收益为零 → 放弃。
  - 用 flavor 名当 scheme：flavor 里有 `_`，不是合法的 scheme 字符，还得再做一次转换 → 放弃。
  - 只做 App Links、不要 scheme：App Links 的 autoVerify 依赖 OneLink 域名的 assetlinks 校验，部分 ROM 或校验失败时需要 scheme 兜底；两者是互补关系 → 两个都做，本 ADR 只管 scheme。
