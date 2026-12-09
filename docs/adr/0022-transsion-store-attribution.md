# ADR-0022: 传音商店渠道包的归因标记——按商店自动打 AF 预装名，渠道级填 Adjust 默认 tracker

- **状态**：已采纳
- **背景**：交给传音（Palm Store：TECNO / Infinix / itel）的 APK，必须在 App 用的两个归因 SDK 里，把从传音商店来的安装都记到传音渠道下（需求：yw《传音渠道包 - 开发需求》，2026-12-03；传音文档《Adjust 对接文档-渠道包》《AF 渠道包接入》）：
  - Adjust：在网络 *Transsion Holdings* 下建一个 tracker，作为默认跟踪链接（default tracker）；
  - AppsFlyer：预装名称 `shalltry_int`（传音文档方式 1.1：manifest 的 `AF_PRE_INSTALL_NAME`）。

  不打这两个标记，Palm Store 的安装会被记成自然量，传音也看不到、认领不了。反过来，标记一旦混进其它商店的包，那些商店的安装就会被算到传音头上。已确认：**只有应用商店选「传音（tr）」的渠道才需要处理**；SDK 初始化**不挪**到 Application 类。
- **决策**：
  1. **AF 预装名称按商店自动下发，不让运营填**：服务端在 manifest 里，只给 `store.code = tr` 的渠道带 `afPreinstallName = shalltry_int`（常量 `model.TranssionAFPreinstallName`）。CLI 渲染 `app/appsflyer-preinstall.json`（键为 applicationId，已 gitignore），`app/build.gradle` 的 `onVariants` 旁路只给这些变体生成一份只含 `<meta-data AF_PRE_INSTALL_NAME>` 的 overlay manifest（与 ADR-0021 OneLink 的做法相同）。与 Adjust 是否绑定无关。
  2. **Adjust 默认 tracker 是渠道级字段**：每个渠道包是一个独立的 Adjust app，tracker token 各不相同，只能逐个填。渠道新增 `adjust_default_tracker`（API 字段 `adjustDefaultTracker`），服务端规范化（trim；粘贴整条 tracker 链接时取 `adj_t` 参数或第一段路径；6~12 位字母数字），**非空只允许传音商店渠道**（新建、修改都校验）。随 `adjustAppToken` 走同一条链路：manifest → `adjust-tokens.json` 的 `defaultTracker` → `BuildConfig.ADJUST_DEFAULT_TRACKER` → `AdjustBootstrap.init` 在 `initSdk` 前 `setDefaultTracker`。
  3. **双保险**：manifest 只对传音渠道下发这两项，库里即使残留了值（例如绕过 service 直接改库），也不会进非传音的包。Console 渠道表单只在商店选「传音」时显示「传音归因」区块，切到其它商店会清空 tracker。
  4. **SDK 初始化保持在 `WebViewActivity.onCreate`**，不新建 Application 类：Adjust 5.8 通过自带的 `SystemLifecycleContentProvider` 注册生命周期，init 放在哪都不会漏 session；`WebViewActivity` 本身就是启动页，用户首次打开即初始化，与传音「进入启动页即算激活」的口径一致。挪到 Application 会让推送在后台拉起进程时也上报 `ad_app_opened`，并且改动会波及三个品牌的全部渠道包。
- **理由**：
  - 商店是建渠道时就定下的、之后不可改（它决定包名后缀），用它判断「是不是传音包」最稳；AF 预装名是传音给的固定值，跟着商店走就不会有人忘填，也不会填到别的包里。
  - 不动 `loadChannels` / `productFlavors`（ADR-0004）；非传音的包不生成任何文件、不注册任何任务，manifest 和 BuildConfig 与改动前一致（`ADJUST_DEFAULT_TRACKER` 为空串，不调用 `setDefaultTracker`）。
- **后果**：
  - 正面：传音渠道只需在 Console 绑定 Adjust（App Token + 事件 CSV）并填 tracker，重新打包即可；AF 标记零配置。
  - 负面：改 tracker 需要重新打包（编译期烧录，与 App Token 一致）。
  - 注意：开了「测试事件」的包首次安装会把注册、首存等事件一次全发出去。Adjust 那边是 sandbox，但 AppsFlyer 没有 sandbox，带 `shalltry_int` 的测试包会在 AF 里给传音记假事件；如果 AF 已经开启向传音回传，这些假事件也会被回传。传音包的运行时验收应放在开回传之前做。
  - 跟进：yw 在各传音渠道的 Adjust app 里建 tracker（网络 Transsion Holdings）并开放给传音账号；AF 后台激活传音集成、配置事件映射（Registration → `af_complete_registration`，First Payment → `TPFirstDeposit`；开 BP 原始事件模式的包还会额外发 `ad_registration` / `ad_deposit`，其中 `ad_deposit` 是每次充值，不能当首存映射）；两个 MMP 只能选一个向传音回传。
- **备选**：
  - 新建一个 `transsion` 构建变体（传音需求文档里的示例）：我们每个小渠道本来就是独立 flavor，商店也已经是渠道属性，再加一层变体是重复建设，并且要改 Gradle flavor 逻辑 → 放弃。
  - AF 预装名做成渠道级可填字段：值是固定的，运营要逐个填，还可能填到非传音包上 → 放弃。
  - AF 用代码方式 `setPreinstallAttribution`（传音文档方式 1.2）：效果相同，但 yw 和传音用 `apkanalyzer` 查 manifest 验收，manifest 方式可以直接被查到 → 选 manifest 方式。

## 修订（2026-12-09）：渠道级「传音归因」开关

- **背景**：运营需要给**非传音商店**的包也打上传音归因标记（交给传音分发、但商店不是 tr 的包），原判据「只有 `store.code = tr`」覆盖不了；反过来传音商店的包也可能需要临时关掉。
- **决策**：
  1. 渠道新增三态字段 `transsion_attribution`（API `transsionAttribution`，迁移 000024），与 `hms_enabled` 同构：`NULL` = 跟随默认规则（**商店为传音即开，其它商店 / 未选商店不开**，`model.DefaultTranssionAttribution`），`true/false` = 显式指定。最终值见 `model.Channel.EffectiveTranssionAttribution`。
  2. 上文决策 1、2、3 里的判据「`store.code = tr`」一律改为「`EffectiveTranssionAttribution()` 为真」：manifest 只对开了开关的渠道下发 `afPreinstallName` 与 `adjustDefaultTracker`；非空 tracker 只允许出现在开了开关的渠道，关开关时须同时清空 tracker（否则 400）；请求里开关和 tracker 都没传时不校验，避免历史值卡住无关修改。
  3. Console 渠道表单第 7 块「传音归因」对所有渠道都显示，顶部是开关：新增时跟随所选商店自动开 / 关（运营拨过就不再跟随）；开关关着时隐藏 tracker 输入、不校验、提交恒为空；非传音商店的包打开、或传音商店的包关闭时给出提示。保存即把开关固化为显式值。
  4. CLI、`app/build.gradle`、APK 不改：它们只认 manifest 下发的两个字段，本来就与商店无关。
- **理由**：不回填存量数据——生产走 GORM AutoMigrate，SQL 回填不会执行；三态保证加列后存量行为 `NULL` 与改动前一字不差（传音包照常带标记，其它包照常不带）。
- **后果**：「标记混进其它商店的包、把那些安装算到传音头上」从「系统上不可能」变成「运营显式打开才会发生」，表单上有提示兜底。验收口径不变：`apkanalyzer manifest print` 查 `AF_PRE_INSTALL_NAME`，开了开关的包有、关着的包没有。
