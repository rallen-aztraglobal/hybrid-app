/**
 * 领域类型 —— 对齐**真实后端**（server/internal/...）的数据模型与 REST 契约。
 *
 * 本轮（第二轮）把第一轮的占位类型对齐到 Go 后端实际返回的字段：
 *  - 登录返回 { accessToken, refreshToken, expiresIn, role, username }（auth.go）
 *  - 品牌/品牌域名以 string[] 下发（brand.go / domain.go），前端用适配器转 DomainEntry[]
 *  - 渠道 id 为数字主键（channels.go 路径参数），前端统一以字符串持有
 *  - 构建：ADR-0008 的「打包任务」(build job) + 日志流 + 单 APK 下载 + 渠道最新包
 *  - 身份：ADR-0009 的 applicationId 由 品牌包前缀 + flavor 派生
 *  - Adjust 归因（08-adjust.md / ADR-0013）：Channel/ChannelInput 新增
 *    `adjustAppToken` / `adjustEvents` 两个可空字段，随渠道保存接口一起提交。
 *    **待办**：server 的 CreateChannelInput/UpdateChannelInput OpenAPI 契约尚未收录
 *    这两个字段（本文件手写先行带上，等后端补齐并重新生成 OpenAPI 后对齐/替换）。
 *
 * 后端 OpenAPI 就绪后（server 暴露 /swagger/doc.json），可用 `openapi-typescript`
 * 生成 `src/lib/api/schema.d.ts` 替换本文件；当前手写以保证编译期类型安全。
 */

export type BrandCode = 'ap' | 'bp' | 'gp' | 'wp';

export type ChannelStatus = 'enabled' | 'disabled' | 'archived';

/** 域名探测健康度。'unconfigured' 为前端态：该槽位尚未填写。 */
export type DomainHealth = 'ok' | 'warn' | 'down' | 'unknown' | 'unconfigured';

/**
 * 大渠道（品牌）。对应后端 service.BrandView。
 * 注意：后端 BrandView.domains 是 string[]（仅 URL，按 position 升序）；
 * 前端在 api 适配层转成 DomainEntry[] 供编辑器使用。
 */
export interface Brand {
  /** 后端数字主键（字符串化） */
  id?: string;
  code: BrandCode;
  name: string;
  /** deeplink scheme：gzone / bingo */
  scheme: string;
  /** 是否集成 HMS/OAID（仅 bp） */
  hmsEnabled: boolean;
  /**
   * 是否走渠道 APK 产线（ADR-0017）。false = 只做上架包（wp）：渠道页、打包中心、
   * 推送（品牌 FCM 只服务渠道设备）都不展示它；域名配置与上架包归属品牌仍包含它。
   * 后端未下发时按 true 兜底（老后端行为不变）。
   */
  supportsChannels?: boolean;
  /** 后台 Tab 主题色（十六进制） */
  accentColor: string;
  /** 该品牌启用 + 停用的渠道总数（不含 archived） */
  channelCount: number;
  /** 品牌级默认域名（位置 0 = 主，1..3 = 备用）。由 string[] 适配而来。 */
  domains: DomainEntry[];
  /**
   * 品牌包前缀（ADR-0009）：ap→com.arenaplus / bp→com.bingoplus / gp→com.gamezone。
   * applicationId = packagePrefix + '.' + flavor。后端 BrandView 暂未下发时，
   * 前端用 BRAND_META 兜底（见 lib/brands.ts deriveApplicationId）。
   */
  packagePrefix?: string;
  /**
   * Adjust 短链 host（仅 bp 品牌使用）：只存 host，如 `link.bingoplus.com`，
   * 不含 `https://` 或路径。空字符串 = 未配置。见 PUT /api/brands/:code/adjust。
   */
  adjustDeepLinkHost?: string;
}

/** 单条域名（品牌级或渠道级覆盖通用）。 */
export interface DomainEntry {
  /** 0 = 主域名；1..3 = 备用 */
  position: number;
  url: string;
  enabled: boolean;
  /** 后台巡检结果（仅展示，不决定 APK 行为；见 ADR-0003） */
  health?: DomainHealth;
  latencyMs?: number;
}

/** 后端保存域名时的入参（domainutil.DomainInput）。 */
export interface DomainInput {
  position: number;
  url: string;
  enabled: boolean;
}

/** 保存域名后的探测结果（service.ProbeResult）。 */
export interface ProbeResult {
  url: string;
  ok: boolean;
  httpCode?: number;
  latencyMs?: number;
  note?: string;
}

/**
 * 应用商店（渠道包发布到的应用商店，如华为/应用宝/Google Play 等）。
 * 对应后端 model.Store。code 一经创建不可改（作为 flavor 后缀参与包名派生）。
 */
export interface Store {
  id: number;
  /** 商店代号，拼入 flavor 后缀（如 hw）；创建后不可改 */
  code: string;
  name: string;
  /** 展示排序，越小越靠前 */
  sort: number;
  status: 'enabled' | 'disabled';
  createdAt?: string;
  updatedAt?: string;
}

/** 新增商店入参（POST /api/stores）。 */
export interface StoreInput {
  code: string;
  name: string;
  sort?: number;
}

/** 编辑商店入参（PUT /api/stores/:id）；code 不可改故不在此列。 */
export interface StoreUpdateInput {
  name?: string;
  sort?: number;
  status?: Store['status'];
}

/**
 * 签名 key 元信息（GET /api/signing-keys 元素）。部分早年上架商店的渠道当年用另一把
 * keystore 签名（商店按包名绑定证书，换证书会导致商店拒收/用户无法覆盖安装），需保持
 * 与商店登记证书一致，故按渠道选择签名 key。清单固定很短（目前 2 项），只读、无 CRUD。
 * 默认项 `id === ''`、`isDefault: true`。
 */
export interface SigningKeyInfo {
  id: string;
  name: string;
  /** 证书 SHA-1 指纹（冒号分隔十六进制，供表单/卡片展示辨识用，不参与业务逻辑）。 */
  certSha1: string;
  certSha256: string;
  isDefault: boolean;
}

/** 小渠道（一个 Gradle product flavor）。对应后端 model.Channel。 */
export interface Channel {
  /** 后端数字主键（字符串化）；mock 模式下为 `<brand>-<flavor>` */
  id: string;
  brandCode: BrandCode;
  /** Gradle flavor 名，如 ap01018；带应用商店后缀时形如 `bpocmhuawei004_hw` */
  flavorName: string;
  /** 包名，全局唯一；ADR-0009 由 品牌包前缀 + flavor 派生（flavor 中的下划线会转为点号） */
  applicationId: string;
  /** URL 参数 /?palcode=，编译期烧录；ADR-0009：不再全局唯一、不再作解析键 */
  palCode: string;
  /** 桌面应用名 */
  appName: string;
  status: ChannelStatus;
  /** 是否继承品牌默认域名（见 ADR-0006） */
  useBrandDomains: boolean;
  /** use_brand_domains = false 时生效的渠道级覆盖 */
  domains?: DomainEntry[];
  iconMasterUrl?: string;
  splashUrl?: string;
  remark?: string;
  /**
   * 线上版本号（人工备忘）：运营手工记录「当前已上线的版本」，包太多记不清上次发的是哪个版本。
   * 仅记录/展示，不参与打包、不下发 APK。空/未设置 = 未记录。卡片正面可就地编辑。
   */
  liveVersion?: string;
  /** ADR-0008：该子渠道最近一次成功构建的 APK 下载地址（后端 latestApkUrl）。 */
  latestApkUrl?: string;
  updatedAt?: string;
  /** 关联应用商店主键（可空 = 无商店/默认）。 */
  storeId?: string | number | null;
  /** 关联应用商店（后端下发的精简视图，供列表展示商店标签）。 */
  store?: { id: string | number; code: string; name: string } | null;
  /**
   * 签名 key ID（空/未设置 = 默认 key）。见 SigningKeyInfo 注释：仅早年少数已上架商店的渠道
   * 需要设为非默认值，其余渠道保持空即可。选项来自 GET /api/signing-keys。
   */
  signingKey?: string;
  /**
   * 是否集成华为 HMS/OAID（AppsFlyer oaid + hms-ads-identifier 依赖）。
   * 三态：undefined = 未显式配置，打包时按默认规则推断（品牌整体开 HMS，或 flavor 以 `_hw`
   * 结尾的华为商店包，见 defaultHmsEnabled）；true/false = 该渠道显式指定，优先于默认规则。
   * 华为设备无 GMS 拿不到 GAID，缺 OAID 会导致 AppsFlyer 归因丢事件——上架华为商店的包必须开。
   */
  hmsEnabled?: boolean;
  /**
   * Adjust App Token（08-adjust.md / ADR-0013）。空/未设置 = 该渠道未绑定 Adjust，
   * 打包时不集成、不发任何 Adjust 事件。非机密，随 APK 分发。
   */
  adjustAppToken?: string;
  /**
   * Adjust 事件映射 `{ 事件name: token }`，由前端解析 Adjust 导出的事件 CSV
   * （`token,name,unique`，`unique` 列丢弃）得到。server 只存不解析（见 CLAUDE.md 跨层契约）。
   */
  adjustEvents?: Record<string, string>;
  /**
   * BP 原始事件开关（仅 bp 品牌可为 true）：false（默认）= 沿用现有逻辑，拦截站点接口响应后
   * 上报 6 个事件；true = 走 BP 原始事件逻辑（H5 通过 `adjusth5event://` 自定义 scheme 触发、
   * 原生统一上报，事件集为 14 个而非 6 个）。后端总是带出该字段（false 也带）。
   */
  adjustBpRawEvents: boolean;
  /**
   * AppsFlyer OneLink 子域名（如 `bpocmk001.onelink.me`），一个包一个。非空才会在该包注册 App Links，
   * 改动需重新打包才生效。后端总是带出，空串 = 未配置。跨渠道唯一由服务端校验。
   */
  afOneLinkHost: string;
  /**
   * 落地页自定义附加参数（后端规范化后、不带前导 ?，如 `channel=fb&lang=en`）；空/缺省 = 无。
   * 随运行时配置下发，APK 加载 `${域名URL}?palcode=X&<附加参数>`，保存即生效、无需重新打包。
   */
  extraQuery?: string;
  /**
   * Adjust 默认跟踪链接 token（ADR-0022）。**仅开了「传音归因」的渠道可填**，服务端校验；
   * 空/缺省 = 不设置。改动需重新打包才生效。
   */
  adjustDefaultTracker?: string;
  /**
   * 是否打传音归因标记（AF 预装名 shalltry_int + Adjust 默认 tracker，ADR-0022 修订）。
   * 三态：undefined = 未显式配置，按默认规则推断（应用商店为传音即开，见 defaultTranssionAttribution）；
   * true/false = 该渠道显式指定，非传音商店的包也可以开，传音商店的包也可以关。改动需重新打包才生效。
   */
  transsionAttribution?: boolean;
}

/**
 * 新增/编辑渠道的表单载荷（前端聚合）。
 *
 * 注意后端把职责拆开了：基本信息走 POST/PUT /channels（CreateChannelInput/
 * UpdateChannelInput）；域名覆盖走 PUT /channels/:id/domains；图标/splash 走
 * multipart 子端点。api 层据此把本载荷拆成多次请求。
 *
 * ADR-0009：applicationId 不在表单手填，由 品牌包前缀 + flavorName 派生、只读。
 */
export interface ChannelInput {
  brandCode: BrandCode;
  /** 合成 flavor（基础 flavor + 可选 `_`+商店 code）；提交给后端的 flavorName。 */
  flavorName: string;
  /** 派生只读（packagePrefix + '.' + flavorName，下划线转点号）；提交时仍带上供后端校验一致性 */
  applicationId: string;
  palCode: string;
  appName: string;
  useBrandDomains: boolean;
  domains?: DomainEntry[];
  status?: ChannelStatus;
  /** 前端裁剪后的 1024² 主图（dataURL，后端 fan-out 全部密度） */
  iconMasterDataUrl?: string;
  splashDataUrl?: string;
  remark?: string;
  /** 线上版本号（人工备忘，见 Channel.liveVersion）；空字符串 = 清空/未记录。 */
  liveVersion?: string;
  /** 应用商店主键（可空 = 无商店/默认）。 */
  storeId?: string | number | null;
  /**
   * 签名 key ID（见 Channel.signingKey 注释）。PUT 传空字符串 = 恢复默认 key；
   * 不传（undefined）= 不改动。语义与 liveVersion 一致。
   */
  signingKey?: string;
  /** 是否集成华为 HMS/OAID（见 Channel.hmsEnabled 注释）；表单总是提交显式布尔值。 */
  hmsEnabled?: boolean;
  /** Adjust App Token；空字符串 = 不启用（见 Channel.adjustAppToken 注释）。 */
  adjustAppToken?: string;
  /** Adjust 事件映射 `{ name: token }`（见 Channel.adjustEvents 注释）。 */
  adjustEvents?: Record<string, string>;
  /** BP 原始事件开关（见 Channel.adjustBpRawEvents 注释）；表单总是提交显式布尔值。 */
  adjustBpRawEvents?: boolean;
  /**
   * AF OneLink 子域名（见 Channel.afOneLinkHost 注释）。更新时 undefined = 不改，"" = 清空；
   * 表单提交总是带规范化后的值（含空串，否则清空不生效）。
   */
  afOneLinkHost?: string;
  /**
   * 落地页自定义附加参数（见 Channel.extraQuery），运营从 ? 开始手输。更新时 undefined = 不改，"" = 清空。
   */
  extraQuery?: string;
  /**
   * Adjust 默认跟踪链接 token（见 Channel.adjustDefaultTracker）。更新时 undefined = 不改，"" = 清空；
   * 「传音归因」关着时表单总是提交 ""。
   */
  adjustDefaultTracker?: string;
  /**
   * 是否打传音归因标记（见 Channel.transsionAttribution）。表单总是提交显式布尔值；
   * 更新时 undefined = 不改动。
   */
  transsionAttribution?: boolean;
}

/**
 * 构建任务（ADR-0008）。一次「打包中心」触发 = 一个 build job。
 * 对应后端（下一轮落地）的 POST /api/build/jobs 返回与 GET /api/build/jobs 列表项。
 *
 * 兼容旧的 build_record：字段语义一致，jobName 为新增（可填，留空用默认名）。
 */
export interface BuildJob {
  id: string;
  /** 任务名：留空用默认 `<品牌code>-<versionName>-<YYYYMMDD-HHmm>`（ADR-0008） */
  jobName: string;
  brandCode: BrandCode;
  flavors: string[];
  versionName: string;
  testEvents: boolean;
  /** Android 开发者验证（包名注册）标识：非空 = 本次产物带 assets/adi-registration.properties。 */
  adiRegistration?: string;
  status: BuildStatus;
  operator?: string;
  /** 每个 APK 一条产物（含下载地址）。 */
  artifacts?: BuildArtifact[];
  /** 日志摘要（列表页展示用；详情/实时日志走 logs 流）。 */
  logExcerpt?: string;
  startedAt: string;
  finishedAt?: string;
}

export type BuildStatus = 'queued' | 'running' | 'success' | 'failed';

/** 单个 APK 产物（ADR-0008 build_artifact）。 */
export interface BuildArtifact {
  flavor: string;
  versionName: string;
  /** nginx 静态下载地址 /apks/<brand>/<flavor>/<versionName>/app-<flavor>-release.apk */
  apkUrl: string;
  sizeBytes?: number;
  builtAt?: string;
}

/** 触发打包任务的请求体（ADR-0008：渠道 + versionName + 任务名 + 测试事件）。 */
export interface BuildJobRequest {
  brandCode: BrandCode;
  flavors: string[];
  /** X.Y.Z，前端校验 */
  versionName: string;
  /** 可空：留空后端用默认名 */
  jobName?: string;
  testEvents: boolean;
  /** 可空：Google 控制台「包名注册」给的账号标识，填了才往 APK 里放注册文件 */
  adiRegistration?: string;
}

/** 一段构建日志（GET /api/build/jobs/:id/logs?after= 增量拉取）。 */
export interface BuildLogChunk {
  /** 增量游标：下次请求带上以拉取新增行 */
  cursor: number;
  lines: string[];
  /** 任务是否已结束（结束后停止轮询） */
  done: boolean;
  status: BuildStatus;
}

/**
 * 登录态角色（10-rbac.md）：取代旧的 admin/operator/viewer 三档硬编码。
 * builtin=true 仅超级管理员，拥有全部权限、不可编辑/删除。
 */
export interface AuthRole {
  id: string;
  name: string;
  builtin: boolean;
}

/** 登录态用户。token = accessToken（请求头携带）。 */
export interface AuthUser {
  username: string;
  role: AuthRole;
  /** 该用户拥有的全部权限点 code（超级管理员返回完整 catalog code 列表）。 */
  perms: string[];
  /** 当前用户自身的数据范围（10-rbac.md）；后端灰度上线过程中可能暂缺。本轮仅持有以备后用。 */
  scope?: RoleScope;
  /** access token（写入请求头 Authorization: Bearer） */
  token: string;
  /** refresh token（用于续期；本轮仅持有，未做自动刷新调度） */
  refreshToken?: string;
}

/**
 * 数据范围（scope）在线上（wire）的原始形态：channelIds 是数字数组（uint64），
 * 与其它「id 全部字符串化」的 UI 类型一样需要适配层转换（api.ts adaptScope）——
 * 与 RoleScope（UI 清洗后形态，channelIds 为字符串）刻意区分，避免弱类型直接混用。
 */
export interface ScopeDTO {
  allBrands: boolean;
  brands: string[];
  allChannels: boolean;
  channelIds: number[];
}

/** 后端登录端点返回体（auth.go tokenResp，10-rbac.md 增补 role+perms+scope）。 */
export interface LoginResponse {
  accessToken: string;
  refreshToken: string;
  expiresIn: number;
  role: AuthRole;
  perms: string[];
  /** 数据权限（10-rbac.md「数据权限」节）；后端灰度上线过程中可能暂缺，前端按 FULL_ROLE_SCOPE 兜底。 */
  scope?: ScopeDTO;
  username: string;
}

/** GET /api/auth/me 返回体（登录后刷新 role+perms，角色被改后无需重登即可生效）。 */
export interface MeResponse {
  username: string;
  role: AuthRole;
  perms: string[];
  /** 数据权限（10-rbac.md「数据权限」节）；后端灰度上线过程中可能暂缺，前端按 FULL_ROLE_SCOPE 兜底。 */
  scope?: ScopeDTO;
}

/**
 * 角色数据范围（10-rbac.md「数据权限：角色可见的品牌/渠道范围(scope)」）。
 * 权限点回答「能不能做这件事」，scope 回答「能对哪些数据做」，两者正交。
 *
 * `allBrands`/`allChannels` 是**动态标志位**而非枚举快照：为 true 时以后新增的品牌/渠道
 * 自动纳入范围，不需要回头改角色；为 false 时才用 brands/channelIds 精确指定，
 * 且新增的品牌/渠道**不会**自动被这类角色看到（安全默认，也是最容易被运营误解的点）。
 */
export interface RoleScope {
  /** true = 全部品牌（含以后新增）；false 时看 brands。 */
  allBrands: boolean;
  /** allBrands=false 时生效的品牌白名单。 */
  brands: BrandCode[];
  /** true = 上述品牌范围内的全部渠道（含以后新增）；false 时看 channelIds。 */
  allChannels: boolean;
  /**
   * allChannels=false 时生效的渠道白名单（Channel.id 字符串）。
   * 品牌范围收窄后，所属品牌已不在 brands 内的 channelIds 会被后端自动忽略
   * （EffectiveScope 求交语义），前端也按同样规则实时收窄勾选。
   */
  channelIds: string[];
}

/** 未指定/未拿到 scope 时的兜底：等价于「全部品牌 + 全部渠道」（builtin 超管的真实语义）。 */
export const FULL_ROLE_SCOPE: RoleScope = { allBrands: true, brands: [], allChannels: true, channelIds: [] };

// =========================================================================
// RBAC：角色管理 + 权限点清单（10-rbac.md，唯一契约文档）
// =========================================================================

/** 权限点类型：route=路由权限（page:*，控制页面可见 + 读接口）；button=按钮权限（写接口 + 按钮显隐）。 */
export type PermKind = 'route' | 'button';

/** 单个权限点。 */
export interface PermItem {
  code: string;
  label: string;
  kind: PermKind;
}

/** 权限点分组（按模块，GET /api/perms/catalog 元素）。登录即可拉取，供角色管理渲染勾选树。 */
export interface PermCatalogModule {
  module: string;
  label: string;
  perms: PermItem[];
}

/** 角色（role 表 + role_permission 聚合视图，GET /api/roles 元素）。 */
export interface Role {
  id: string;
  name: string;
  description: string;
  /** 内置角色（仅超级管理员）：拥有全部权限，不可编辑/删除，数据范围恒为「全部品牌/全部渠道」。 */
  builtin: boolean;
  permCodes: string[];
  /** 挂在该角色下的用户数（删除前置校验：有用户挂载则后端 409）。 */
  userCount: number;
  /** 数据范围（10-rbac.md「数据权限」节）：该角色能操作哪些品牌/渠道的数据。 */
  scope: RoleScope;
}

/** 新增/编辑角色入参（POST/PUT /api/roles）。 */
export interface RoleInput {
  name: string;
  description: string;
  permCodes: string[];
  scope: RoleScope;
}

/** 后台用户（admin_user，GET /api/users 元素）。 */
export interface AdminUser {
  id: string;
  username: string;
  roleId: string;
  roleName: string;
  /** 所挂角色是否为内置超级管理员角色（列表展示用）。 */
  builtinRole: boolean;
  createdAt: string;
}

/** 新增用户入参（POST /api/users）。 */
export interface AdminUserInput {
  username: string;
  password: string;
  roleId: string;
}

/** 统一响应信封：{ code, message, data }（httpx.Envelope，成功 code=0）。 */
export interface ApiEnvelope<T> {
  code: number;
  message: string;
  data: T;
}

/** 列表信封：后端渠道列表返回 { items, total }。 */
export interface ListResult<T> {
  items: T[];
  total: number;
}

/**
 * 图标九宫格槽位定义（见 ADR-0005 / 03-build-and-icon-pipeline.md §2）。
 * variant 决定遮罩形态；px 是该 density 的边长。
 */
export type IconVariant = 'square' | 'round' | 'foreground';

export interface IconSlot {
  variant: IconVariant;
  dpi: 'mdpi' | 'hdpi' | 'xhdpi' | 'xxhdpi' | 'xxxhdpi';
  px: number;
  /** 单独覆盖该槽的图（dataURL）；为空则用主图 fan-out 的预览 */
  overrideDataUrl?: string;
}

/**
 * APK 运行时配置（GET /api/app/config?palcode=）。后端返回裸 JSON（无信封）。
 * 与编译期 assets/bootstrap.json 同构，便于三级取用合并（见 ADR-0002）。
 */
export interface AppRuntimeConfig {
  palcode: string;
  /** 主域名在前，最多 3 备用 */
  domains: string[];
  probePath: string;
  configVersion: number;
  ttlSeconds: number;
}

// =========================================================================
// 推送管理（07-push.md）
// =========================================================================

/** FCM 推送功能门控（GET /api/push/status）。 */
export interface PushStatus {
  enabled: boolean;
  brands: Record<BrandCode, boolean>;
}

/** 推送活动状态机（paused / cancelled 仅定时任务会出现）。 */
export type PushCampaignStatus = 'draft' | 'scheduled' | 'paused' | 'sending' | 'done' | 'failed' | 'cancelled';

/**
 * 定时/周期字段（渠道推送与上架包推送共用）。
 * 周期任务（repeatEveryDays>0）本身从不直接发送：scheduledAt 表示「下次运行时间」，
 * 每次触发由服务端克隆一条子活动（parentId 指回父任务）去发，子活动各自有状态与统计。
 */
export interface PushRepeatFields {
  /** 0/缺省=单次，1=每天，N=每 N 天。 */
  repeatEveryDays?: number;
  /** 截止时刻（含），缺省=不限。 */
  repeatEndAt?: string;
  /** 最多执行次数，0/缺省=不限。 */
  repeatMaxRuns?: number;
  /** 已触发次数。 */
  runCount?: number;
  lastRunAt?: string;
  /** 子活动：所属周期任务 id。 */
  parentId?: string;
}

/**
 * 推送活动（对应后端 push_campaign 表）。
 * id 类型与 Channel 等保持一致（后端数字主键，前端字符串化）。
 */
export interface PushCampaign extends PushRepeatFields {
  id: string;
  name: string;
  title: string;
  body: string;
  imageUrl?: string;
  /** 相对 path，如 /promo/618；不含域名（ADR-0002）。 */
  deeplinkPath?: string;
  extraData?: Record<string, string>;
  /** 目标渠道包 applicationId 集合。 */
  targetAppIds: string[];
  status: PushCampaignStatus;
  scheduledAt?: string;
  sentAt?: string;
  totalDevices: number;
  successCount: number;
  failureCount: number;
  createdBy?: string;
  createdAt: string;
}

/** 推送活动创建/编辑载荷（POST/PUT /api/push/campaigns）。 */
export interface PushCampaignInput {
  name: string;
  title: string;
  body: string;
  imageUrl?: string;
  deeplinkPath?: string;
  extraData?: Record<string, string>;
  targetAppIds: string[];
}

/** 单 applicationId 的发送结果汇总（GET /api/push/campaigns/:id → records）。 */
export interface PushRecord {
  applicationId: string;
  sent: number;
  failed: number;
  errorSample?: string;
  finishedAt?: string;
}

/** 触达预估（GET /api/push/audience?appIds=...）。 */
export interface PushAudience {
  totalDevices: number;
  byApp: Record<string, number>;
}

// =========================================================================
// 上架包管理（docs/admin/09-listing.md / ADR-0014）
// =========================================================================

/** 上架包所属平台。 */
export type ListingPlatform = 'android' | 'ios';

/** 上架包状态，与渠道同一套语义（enabled/disabled 可切换；archived 走硬删除或软归档）。 */
export type ListingStatus = 'enabled' | 'disabled' | 'archived';

/** B 面（web）打开方式：internal=内开（App 内嵌 WebView 打开，默认）/ external=外开（唤起系统浏览器打开）。 */
export type ListingOpenMode = 'internal' | 'external';

/**
 * AB 面网关规则（listing_gate，与上架包一对一）。
 * countries 必填非空才算「已配置」——空清单在后端语义上等同「配置无效」，不是「不限国家」。
 * CN/US 被服务端硬编码强制 A 面，前端也绝不提供这两个国家作为可选项（ADR-0014）。
 */
export interface ListingGateRule {
  countries: string[];
  /** 时区黑名单：命中即强制 A 面（选填，与 IP 黑名单同类）。 */
  timezoneDeny: string[];
  ipAllowCidrs: string[];
  ipDenyCidrs: string[];
  updatedAt?: string;
}

/** 上架包（对应后端 model.ListingApp，含品牌/域名/网关关联）。 */
export interface Listing {
  /** 后端数字主键（字符串化） */
  id: string;
  /** 域名继承的所属品牌；上架包本身与品牌小渠道包是两条独立产线（09-listing.md）。 */
  brandCode: BrandCode;
  platform: ListingPlatform;
  /** 包名；(platform, bundleId) 唯一，而非全局唯一（Flutter 双端可同包名）。 */
  bundleId: string;
  /** 内部代号，如 ColorStack */
  name: string;
  /** 商店展示名 */
  displayName: string;
  storeUrl: string;
  status: ListingStatus;
  /** B 面打开方式，internal 内开/external 外开（上架包级属性，不属于网关规则）。 */
  openMode: ListingOpenMode;
  /** 是否继承所属品牌的默认域名（ADR-0006 继承语义） */
  useBrandDomains: boolean;
  /** 参考渠道包的 PAL_CODE（运营手填，纯数字串），拼 B 面 /?palcode=。 */
  palCode?: string;
  /** B 面链接自定义附加参数（后端规范化后、不带前导 ?），拼在 palcode 之后；空 = 无。 */
  extraQuery?: string;
  /** AB 面总开关；打开前后端强制校验国家白名单非空（ADR-0014）。新建恒为 false。 */
  gateEnabled: boolean;
  /** AppsFlyer 账号级 Dev Key，可空 = 未接 AF */
  afDevKey: string;
  /** AppsFlyer 应用级 App ID（iOS 形如 id123456789，Android 为包名） */
  afAppId: string;
  /** Adjust App Token（复用 ADR-0013 跨层契约），空 = 未启用 Adjust */
  adjustAppToken?: string;
  /** Adjust 事件映射 `{ 事件name: token }` */
  adjustEvents?: Record<string, string>;
  remark: string;
  /** use_brand_domains=false 时生效的渠道级覆盖域名 */
  domains?: DomainEntry[];
  /** AB 面放行规则；未配置时为 undefined（前端据此判断「尚未配置国家白名单」） */
  gate?: ListingGateRule;
  createdAt?: string;
  updatedAt?: string;
}

/**
 * 新增/编辑上架包的表单载荷（前端聚合）。api 层按后端端点拆分为多次请求提交：
 * 基本信息 → POST/PUT /listings；域名 → PUT /listings/:id/domains；
 * 网关规则 → PUT /listings/:id/gate；总开关 → PUT /listings/:id { gateEnabled }
 * （必须晚于网关规则保存，见 ADR-0014「打开前校验国家白名单非空」）。
 */
export interface ListingInput {
  brandCode: BrandCode;
  /** 新建必填；编辑态只读不下发（换平台等于换包）。 */
  platform: ListingPlatform;
  /** 新建必填；编辑态只读不下发。 */
  bundleId: string;
  name: string;
  displayName: string;
  storeUrl: string;
  /** 参考渠道包的 PAL_CODE（运营手填，纯数字串），必填；拼 B 面 /?palcode=。 */
  palCode: string;
  /** B 面链接自定义附加参数，运营从 ? 开始手输（如 ?channel=fb&lang=en）；空串 = 清空。 */
  extraQuery: string;
  /** 新建时后端恒置 enabled，此字段仅编辑态下发。 */
  status: ListingStatus;
  /** B 面打开方式，internal 内开/external 外开；随基本信息一起提交，不属于网关规则。 */
  openMode: ListingOpenMode;
  remark: string;
  afDevKey: string;
  afAppId: string;
  /** 空字符串 = 不启用/解绑（与 Channel 的约定一致）。 */
  adjustAppToken?: string;
  adjustEvents?: Record<string, string>;
  useBrandDomains: boolean;
  domains?: DomainEntry[];
  /** 期望的 AB 面总开关目标态；api 层负责在网关规则保存之后再提交这一步。 */
  gateEnabled: boolean;
  gate: {
    countries: string[];
    timezoneDeny: string[];
    ipAllowCidrs: string[];
    ipDenyCidrs: string[];
  };
}

/** 网关试算结果（POST /listings/:id/gate/test，后台自查专用，含原因）。 */
export interface ListingGateTestResult {
  mode: 'A' | 'B';
  reason: string;
  country: string;
}

/** 网关判定流水一条记录（GET /listings/:id/gate/logs）。 */
export interface ListingGateLog {
  id: string;
  ip: string;
  country: string;
  timezone: string;
  decision: 'A' | 'B';
  reason: string;
  createdAt: string;
}

/**
 * POST /api/push/campaigns/:id/send 的响应体（envelope.data）。
 * dry-run 时 campaign 保持原状态（draft），preview 带触达数；
 * 真发时 campaign 状态变为 sending/done，preview 无意义（可忽略）。
 */
export interface PushSendResult {
  campaign: PushCampaign;
  dryRun: boolean;
  preview?: {
    totalDevices: number;
    byApp: Record<string, number>;
  };
}

// =========================================================================
// 上架包推送（09-listing.md §6）：ColorStack / DeckTallyPro 独立推送流程。
// 与渠道推送共用状态机字段与发送内核，差异仅两点：目标是 listingIds（而非
// targetAppIds）；发送时服务端**强制只投递最近判定为 B 面的活跃设备**
// （repo.ActiveListingTokensBMode 硬过滤，前端不提供、也不需要任何受众筛选项）。
// =========================================================================

/** 上架包推送活动创建载荷（POST /api/push/listing-campaigns）。 */
export interface ListingCampaignInput {
  name: string;
  title: string;
  body: string;
  imageUrl?: string;
  deeplinkPath?: string;
  extraData?: Record<string, string>;
  /** 目标上架包 Listing.id 集合；提交真实后端时转 number[]（后端字段 listingIds:[]uint64）。 */
  listingIds: string[];
}

/**
 * 上架包推送活动（对应后端 PushCampaignView，kind 恒为 'listing'）。
 * 注意：后端**没有编辑草稿的端点**（只有创建/列表/发送三个），Console 前端据此把
 * 创建后的活动视为不可再改——如需调整内容只能放弃当前草稿、重新创建一条。
 */
export interface ListingCampaign extends PushRepeatFields {
  id: string;
  kind: 'listing';
  name: string;
  title: string;
  body: string;
  imageUrl?: string;
  deeplinkPath?: string;
  extraData?: Record<string, string>;
  listingIds: string[];
  status: PushCampaignStatus;
  scheduledAt?: string;
  sentAt?: string;
  totalDevices: number;
  successCount: number;
  failureCount: number;
  createdBy?: string;
  createdAt: string;
}

// =========================================================================
// 设备管理（GET /api/devices）：渠道包内 Android 设备注册流水，供归因/合规排查。
// =========================================================================

/** 单条设备记录（GET /api/devices 元素）。 */
export interface ChannelDevice {
  id: number;
  deviceKey: string;
  deviceName: string;
  /** Google Advertising ID；用户关闭广告追踪或未回传时为空。 */
  gaid?: string;
  /** Adjust/AppsFlyer 侧的归因设备 id；未归因时为空。 */
  adid?: string;
  /** 华为/无 GMS 设备的 OAID；仅部分设备回传。 */
  oaid?: string;
  applicationId: string;
  appName: string;
  palCode: string;
  brandCode: BrandCode;
  /** ISO 注册时间。 */
  createdAt: string;
  /** ISO 最后活跃时间（最近一次上报，客户端 5 分钟节流；旧后端可能缺省）。 */
  updatedAt?: string;
}

/** 设备列表信封（{items,total}，与 ListResult<T> 同构，单列一个类型便于语义清晰）。 */
export interface DeviceListResult {
  items: ChannelDevice[];
  total: number;
}

/** 设备列表筛选 + 分页（GET /api/devices 查询参数）。from/to 为 YYYY-MM-DD。 */
export interface DeviceFilter {
  /** 渠道多选（applicationId 精确匹配，多个之间 OR）；空/缺省不限。请求时逗号拼接。 */
  applicationIds?: string[];
  /** 设备关键字：设备名 / deviceKey / GAID / ADID 模糊。 */
  device?: string;
  /** 包名关键字：applicationId 模糊。 */
  packageName?: string;
  from?: string;
  to?: string;
  /** 最后活跃时间（updatedAt）范围，YYYY-MM-DD，语义同 from/to。 */
  activeFrom?: string;
  activeTo?: string;
  page: number;
  pageSize: number;
}

/**
 * POST /api/push/listing-campaigns/:id/send 响应体（09-listing.md §6）。
 * dryRun=true：preview 为各目标上架包的 B 面活跃设备数，byApp 的 key 形如
 * `listing:<id>`（`<id>` 即 Listing.id）；dryRun=false：真发异步进行，响应仅
 * `{dryRun:false}`，需轮询 GET .../listing-campaigns 看 status/successCount/failureCount。
 */
export interface ListingCampaignSendResult {
  dryRun: boolean;
  preview?: {
    totalDevices: number;
    byApp: Record<string, number>;
  };
}

// ———————————————————————————————————————————————
// 上架包广告位配置
//
// 形状与服务端 service.ListingAds 一一对应，也与客户端读的 JSON 一致 ——
// Console 填什么，App 里就是什么，中间不做转换。
// ———————————————————————————————————————————————

/** 弹窗频次上限。**maxPerDay 为 0 = 不限**。 */
export interface PopupFrequencyCap {
  maxPerDay: number;
  minSecondsBetween: number;
}

/** 判 B 时那张卡片的文案、配图与按钮。都可空，客户端有兜底文案。 */
export interface BPopupConfig {
  title?: string;
  body?: string;
  imageUrl?: string;
  ctaLabel?: string;
  /**
   * 1.0.0+2 那版「倒计时数完自动跳转」留下的字段。1.0.0+4 起弹窗改成了
   * 「有关闭键 + 单独一个按钮」，**新版客户端已经不读它**；老版本还在线上跑，
   * 所以字段留着。
   */
  countdownSeconds?: number;
  frequencyCap?: PopupFrequencyCap;
}

/** 按点位弹的公告类弹窗。对齐 goldenjoker 的 popups[]。 */
export interface ListingPopup {
  id: string;
  enabled: boolean;
  /** app_open | home | after_convert | resume */
  trigger: string;
  title: string;
  body: string;
  imageUrl?: string;
  ctaLabel?: string;
  ctaUrl?: string;
  /** internal = 应用内 WebView（默认）| external = 外部浏览器 */
  openMode?: string;
  frequencyCap?: PopupFrequencyCap;
}

/** 四个点位，顺序即下拉框顺序。与服务端 service.PopupTriggers 一致。 */
export const POPUP_TRIGGERS: { value: string; label: string }[] = [
  { value: 'app_open', label: '启动（app_open）' },
  { value: 'home', label: '进首页（home）' },
  { value: 'after_convert', label: '完成一次换算（after_convert）' },
  { value: 'resume', label: '切回前台（resume）' },
];

// ———————————————————————————————————————————————
// 广告位（placements）—— 所有上架包共用的唯一一套广告配置。
//
// 一个位，一个开关，一个来源：`source` 改成 provider 就是 AdMob，改成 custom
// 就是自己的素材，运营改一下即生效，不用发版。
//
// 2026-12-18 之前还有一套 `AdSlots`（bannerBottom / interstitialLaunch /
// rewardedChips + 8 个节奏字段）只能贴自有图，和这套重叠 —— 同一个底部横幅
// 两个入口、两份频控。已删除，见服务端 listing_placements.go 顶部的说明。
//
// 形状与服务端 service.AdPlacement 一一对应。
// ———————————————————————————————————————————————

/**
 * 自有素材位的内容。
 *
 * 插屏/激励位上是全屏卡片（标题正文 + 倒计时跳过）；横幅位上只用图片和落地
 * 地址，按 bannerHeight 贴在底部 —— 横幅上没有地方放标题正文。
 */
export interface AdCustomCreative {
  title: string;
  body: string;
  imageUrl?: string;
  ctaLabel?: string;
  ctaUrl?: string;
  /** 几秒后才出现跳过键。0 = 用客户端默认（5 秒）。全屏位专用。 */
  skipAfterSeconds?: number;
  /** 横幅位专用，逻辑像素。0 = 用客户端默认（50）。 */
  bannerHeight?: number;
}

/** 一个广告位的完整配置。`format` 由服务端按 id 回填，Console 不填也改不了。 */
export interface AdPlacement {
  id: string;
  enabled: boolean;
  format?: string;
  /** provider = 广告网络（AdMob）| custom = 自有素材 */
  source: string;
  network?: string;
  unitIdAndroid?: string;
  unitIdIos?: string;
  custom?: AdCustomCreative;
  /** 每多少次「一个动作」出一次（换算器里是一次换算，游戏里是一局）。0 = 不按次数触发。 */
  everyNActions?: number;
  minSecondsBetween?: number;
  maxPerDay?: number;
}

export const AD_SOURCE_PROVIDER = 'provider';
export const AD_SOURCE_CUSTOM = 'custom';

/** 包的类型。决定哪些广告位可配 —— 激励位只有游戏类能配。 */
export const APP_KIND_TOOL = 'tool';
export const APP_KIND_GAME = 'game';

export const APP_KINDS: { value: string; label: string; hint: string }[] = [
  { value: APP_KIND_TOOL, label: '工具', hint: '换算器、计算器、日期这类，没有可发的奖励' },
  { value: APP_KIND_GAME, label: '游戏', hint: '有金币 / 关卡 / 次数这类可发的奖励，能配激励位' },
];

/**
 * 全部广告位。与服务端 `service.AdPlacementCatalog` 一一对应，顺序即展示顺序。
 *
 * 对应 goldenjoker 的点位，所有包长一样 —— 新包直接照搬，不用每个包各自想
 * 一套位置名。不要随便往这里加位：固定几个、所有包一致，是这套东西能
 * 「照搬不出 bug」的全部理由。**每一个位都必须有包真的会触发它**，
 * 否则就是给运营留一个「配了但线上永远不出」的坑。
 */
export const AD_PLACEMENTS: {
  id: string;
  label: string;
  format: string;
  hint: string;
  /** true = 只有游戏类的包能配（激励位）。 */
  gamesOnly?: boolean;
}[] = [
  {
    id: 'home_banner',
    label: '底部横幅',
    format: 'banner',
    hint: '主界面底部常驻',
  },
  {
    id: 'interstitial_periodic',
    label: '周期插屏',
    format: 'interstitial',
    hint: '每完成若干次操作后盖满全屏',
  },
  {
    id: 'interstitial_exit',
    label: '退出插屏',
    format: 'interstitial',
    hint: '按返回退出 App 时盖满全屏',
  },
  {
    id: 'rewarded_continue',
    label: '激励 · 继续',
    format: 'rewarded',
    hint: '失败后看广告复活 / 继续',
    gamesOnly: true,
  },
];

/** AdMob 广告位 id 的形状：ca-app-pub-<16位>/<10位>。与服务端同口径。 */
export const AD_UNIT_RE = /^ca-app-pub-\d{16}\/\d{10}$/;

export interface ListingAds {
  popup: BPopupConfig;
  /** 包的类型（tool / game）。空值按 tool 处理。 */
  appKind?: string;
  popups?: ListingPopup[];
  /** 广告位总开关。关掉 = 一条 placement 都不下发。 */
  adsEnabled?: boolean;
  placements?: AdPlacement[];
  /**
   * 允许在**应用内 WebView** 打开的主机名。子域名要逐条列。
   * 不在名单里的按钮地址，客户端根本不画按钮 —— 保存时服务端会直接报错。
   */
  webviewAllowlist?: string[];
}

// =========================================================================
// 弹窗管理（docs/admin/12-popup.md，实现契约）
// =========================================================================

/** 位置码，直接用 PRD 编号字符串（客户端遇未知位置码忽略）。 */
export type PopupPositionCode = 'P1' | 'P2' | 'P3' | 'P4' | 'P5' | 'P6' | 'P7' | 'P8';
export type PopupStatus = 'active' | 'scheduled' | 'ended' | 'disabled';
export type PopupUserType = 'all' | 'new' | 'old';
export type PopupOpenMode = 'webview' | 'browser' | 'store';

/** 位置开关（GET /api/popups/positions）。 */
export interface PopupPosition {
  code: PopupPositionCode;
  name: string;
  enabled: boolean;
  updatedAt?: string;
  updatedBy?: string;
}

/** 素材卡片；带 id 的卡片编辑时原地更新（ID 不变，统计连续）。 */
export interface PopupCard {
  id?: number;
  sort: number;
  imageUrl: string;
  linkUrl: string;
  buttonText: string;
  title: string;
  description: string;
}

/** 弹窗（管理端收发）。时间为 RFC3339 带偏移；版本为 X.Y.Z 字符串（空 = 不限）。 */
export interface Popup {
  id: number;
  name: string;
  position: PopupPositionCode;
  enabled: boolean;
  priority: number;
  startAt: string | null;
  endAt: string | null;
  brandCodes: BrandCode[];
  appIds: string[];
  minVersion: string;
  maxVersion: string;
  userType: PopupUserType;
  countries: string[];
  tabEnabled: boolean;
  tabIconUrl: string;
  tabText: string;
  countdown: boolean;
  maskClosable: boolean;
  closable: boolean;
  openMode: PopupOpenMode;
  autoplaySeconds: number;
  resumeGapMinutes: number;
  badge: boolean;
  cards: PopupCard[];
  /** 服务端计算：disabled > ended > scheduled > active。 */
  status: PopupStatus;
  /** 所属位置开关回显：false 时提示「位置未开启 · 不下发」。 */
  positionEnabled: boolean;
  createdBy?: string;
  createdAt?: string;
  updatedAt?: string;
}

/** 新建/更新入参：服务端计算的字段不提交。 */
export type PopupInput = Omit<
  Popup,
  'id' | 'status' | 'positionEnabled' | 'createdBy' | 'createdAt' | 'updatedAt'
>;

export interface PopupListFilter {
  position?: PopupPositionCode;
  brand?: BrandCode;
  status?: PopupStatus;
  keyword?: string;
}

/** POST /api/popups/upload-image 返回。 */
export interface PopupUploadResult {
  url: string;
  key: string;
  width: number;
  height: number;
  size: number;
}

export interface PopupFilteredBreakdown {
  frequency: number;
  mutex: number;
  targeting: number;
  time: number;
}

export interface PopupCloseByMethod {
  button: number;
  mask: number;
  back: number;
}

export interface PopupStatRates {
  showRate: number;
  ctr: number;
  closeRate: number;
  loadFailRate: number;
  carouselDepth: number;
  recoveryRate: number;
  tabAbandonRate: number;
  totalCtr: number;
}

export interface PopupCardStat {
  cardId: number;
  cardIndex: number;
  imageUrl: string;
  impressions: number;
  clicks: number;
  ctr: number;
}

export interface PopupDailyStat {
  date: string;
  trigger: number;
  displays: number;
  impressions: number;
  clicks: number;
}

/** GET /api/popups/stats 的一行（按弹窗）。 */
export interface PopupStatRow {
  popupId: number;
  name: string;
  position: PopupPositionCode;
  deleted: boolean;
  trigger: number;
  displays: number;
  impressions: number;
  /** Σ impression(card_index=0)，含便条重开；关闭率 / 轮播深度的分母。旧后端可能缺失。 */
  displaysAll?: number;
  clicks: number;
  closes: number;
  loadFails: number;
  collapses: number;
  tabImpressions: number;
  tabClicks: number;
  tabDismisses: number;
  slides: number;
  filtered: PopupFilteredBreakdown;
  closeByMethod: PopupCloseByMethod;
  rates: PopupStatRates;
  cards: PopupCardStat[];
  daily: PopupDailyStat[];
}

export interface PopupStatsQuery {
  from?: string;
  to?: string;
  brand?: BrandCode;
  appId?: string;
  popupId?: number;
  position?: PopupPositionCode;
}

/** GET /api/popups/runtime-preview：与 App 端 /api/app/popups 完全相同的 payload。 */
export interface PopupRuntimePayload {
  appId: string;
  configVersion: string;
  serverTime: number;
  tzOffsetMinutes: number;
  popups: {
    id: number;
    position: PopupPositionCode;
    priority: number;
    startAt: number;
    endAt: number;
    minVersionCode: number;
    maxVersionCode: number;
    userType: PopupUserType;
    openMode: PopupOpenMode;
    closable: boolean;
    maskClosable: boolean;
    countdown: boolean;
    tabEnabled: boolean;
    tabIconUrl: string;
    tabText: string;
    autoplaySeconds: number;
    resumeGapMinutes: number;
    badge: boolean;
    cards: { id: number; imageUrl: string; linkUrl: string; buttonText: string; title: string; description: string }[];
  }[];
}

/** GET /api/popups/stats 完整响应。 */
export interface PopupStatsResult {
  rows: PopupStatRow[];
  /** 统计归日时区（如 Asia/Manila）；旧后端缺失。 */
  tz?: string;
  tzOffsetMinutes?: number;
  from?: string;
  to?: string;
}
