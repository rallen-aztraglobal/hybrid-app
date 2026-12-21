# 架构决策记录（ADR）

记录本项目**重大、不易逆转**的技术决策：定了什么、为什么、放弃了什么。改主意时不要删旧 ADR，新写一条标「被 ADR-XXXX 取代」。新决策用 [0000-template.md](./0000-template.md) 起草，序号递增。

| # | 决策 | 状态 |
| --- | --- | --- |
| [0001](./0001-backend-language-go.md) | 后端与打包 CLI 采用 Go | 已采纳 |
| [0002](./0002-domain-runtime-config.md) | 域名运行时下发 + 自更新缓存 + 编译期兜底 | 已采纳 |
| [0003](./0003-domain-failover-no-flapping.md) | 域名容灾：区分域名故障与本机网络，绝不乱换 | 已采纳 |
| [0004](./0004-backend-source-of-truth.md) | 后台为唯一数据源，CLI 渲染回现有 CSV/res，Gradle 不动 | 已采纳 |
| [0005](./0005-icon-pipeline.md) | 图标管线：单张主图服务端 fan-out | 已采纳 |
| [0006](./0006-domain-granularity.md) | 域名配置粒度：大渠道默认 + 小渠道覆盖 | 已采纳 |
| [0007](./0007-repo-layout.md) | 仓库布局与工具链（go.work + React + 现有 Android） | 已采纳 |
| [0008](./0008-server-side-build.md) | 服务器端构建：独立构建机/容器 + build-job 队列 | 已采纳 |
| [0009](./0009-channel-identity-appid.md) | 渠道身份：applicationId 派生且唯一；PAL_CODE 不唯一、域名解析键改 appId | 已采纳（更正 0002） |
| [0010](./0010-delivery-prebuilt-images.md) | 交付模型：预构建镜像，运维仅运行 + 配域名/SSL | 已采纳（更正 0008） |
| [0011](./0011-first-deploy-seed.md) | 首次部署初始化：烧录 res + 首启自动注册（否决 init.sql） | 已采纳 |
| [0012](./0012-push-fcm.md) | Firebase 推送（FCM）集成与按品牌项目拆分 | 已采纳 |
| [0013](./0013-adjust-attribution.md) | Adjust 归因：按 flavor 绑定即启用、未绑定则休眠 | 提议 |
| [0014](./0014-listing-ab-gate.md) | 上架包 AB 面网关：服务端按 IP 国家+时区判定、fail-closed | 已采纳 |
| [0015](./0015-device-registry.md) | 设备登记：安装 UUID 唯一键、受众哈希导出时算不落库 | 已采纳 |
| [0016](./0016-multi-signing-key.md) | 多签名 key：Console 只存 ID、构建机打包后按渠道 apksigner 重签、fail-closed | 已采纳 |
| [0017](./0017-listing-only-brand.md) | 品牌分两条产线：渠道 APK 品牌 vs 只做上架包的品牌（wp），后端 fail-closed | 已采纳 |
| [0018](./0018-adjust-bp-raw-events.md) | Adjust「BP 原始事件」模式：按渠道编译期开关切换事件逻辑分支、H5 scheme 三入口统一上报 | 已采纳 |
| [0019](./0019-popup-module.md) | 马甲包弹窗：后台只管开关与素材、频控写死客户端、埋点入库即按天聚合 | 提议 |
| [0020](./0020-per-package-deeplink-scheme.md) | deeplink scheme 按包区分：scheme = applicationId，品牌级 scheme 仅兼容保留 | 已采纳 |
| [0021](./0021-appsflyer-onelink-app-links.md) | AppsFlyer OneLink 拉活：渠道级 OneLink 子域名，按变体生成 App Links | 已采纳 |
| [0022](./0022-transsion-store-attribution.md) | 传音商店渠道包归因标记：按商店自动打 AF 预装名，渠道级填 Adjust 默认 tracker | 已采纳（2026-12-09 修订：渠道级开关，非传音商店也可开） |
