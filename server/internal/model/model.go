// Package model 定义渠道中台的全部持久化实体（对应 docs/admin/01-architecture.md §4）。
// 这些 GORM 模型同时用于：① 开发期 AutoMigrate（sqlite/mysql）；② 生产期由 golang-migrate 的 SQL 建表，
// 模型仅作读写映射。两边表名/列名保持一致。
package model

import (
	"strings"
	"time"
)

// 渠道状态枚举。
const (
	ChannelEnabled  = "enabled"
	ChannelDisabled = "disabled"
	ChannelArchived = "archived"
)

// 应用商店状态枚举。
const (
	StoreEnabled  = "enabled"
	StoreDisabled = "disabled"
)

// 账号角色枚举（旧字符串角色，RBAC 落地后仅供 seed.EnsureRBAC 做一次性存量回填用，
// 鉴权已不再依赖它，见 internal/perm + internal/auth.RBAC + docs/admin/10-rbac.md）。
const (
	RoleAdmin    = "admin"    // 全部权限 → 回填为「超级管理员」角色
	RoleOperator = "operator" // 渠道/图标/域名写，构建 → 回填为「运营」角色
	RoleViewer   = "viewer"   // 只读 → 回填为「只读」角色
)

// 域名健康状态枚举。
const (
	HealthOK       = "ok"
	HealthDown     = "down"
	HealthHijacked = "hijacked"
	HealthUnknown  = "unknown"
)

// Brand 大渠道（品牌）。code 全局唯一：ap/bp/gp/wp。
// PackagePrefix 是 applicationId 的包前缀（ap→com.arenaplus / bp→com.bingoplus / gp→com.gamezone），
// 渠道 applicationId 由 PackagePrefix + "." + flavor 派生（ADR-0009），不手填。
//
// SupportsChannels 区分品牌走哪条产线（ADR-0017）：
//   - true（ap/bp/gp）：渠道 APK 产线，可建小渠道包（channels/*.csv + Gradle flavor）；
//   - false（wp）：只做上架包（listing_app.brand_id 指向它、继承其品牌域名作 B 面），
//     后端拒绝给它建渠道，Console 渠道页/打包中心也不展示它。
//
// 之所以要显式标记而非「看有没有渠道」：app/build.gradle 的 brandConfig 只登记了渠道产线的品牌，
// 一旦有人给 wp 建了渠道、CLI 拉下来渲染进 channels/wp.csv，Gradle 会在 brandConfig[wp] 为 null 时报错。
type Brand struct {
	ID            uint64 `gorm:"primaryKey;autoIncrement" json:"id"`
	Code          string `gorm:"column:code;type:varchar(16);not null;uniqueIndex" json:"code"`
	Name          string `gorm:"column:name;type:varchar(64);not null" json:"name"`
	PackagePrefix string `gorm:"column:package_prefix;type:varchar(128);not null;default:''" json:"packagePrefix"`
	Scheme        string `gorm:"column:scheme;type:varchar(32);not null" json:"scheme"`
	HMSEnabled    bool   `gorm:"column:hms_enabled;not null;default:false" json:"hmsEnabled"`
	// SupportsChannels 是否走渠道 APK 产线。默认 true：老库 AutoMigrate 加列后存量品牌自动为 true，
	// 与升级前行为一致；只做上架包的品牌由 seed 置 false。
	SupportsChannels bool   `gorm:"column:supports_channels;not null;default:true" json:"supportsChannels"`
	AccentColor      string `gorm:"column:accent_color;type:varchar(16)" json:"accentColor"`
	Sort             int    `gorm:"column:sort;not null;default:0" json:"sort"`
	// AdjustDeepLinkHost 该品牌 Adjust 品牌短链的 host（如 link.bingoplus.com），只存 host，
	// 不含 scheme/路径/端口。空串 = 未配置。NOT NULL DEFAULT ''，AutoMigrate 补列时存量品牌自然为空。
	AdjustDeepLinkHost string    `gorm:"column:adjust_deeplink_host;type:varchar(128);not null;default:''" json:"adjustDeepLinkHost"`
	CreatedAt          time.Time `gorm:"column:created_at;autoCreateTime" json:"createdAt"`
	UpdatedAt          time.Time `gorm:"column:updated_at;autoUpdateTime" json:"updatedAt"`

	Domains  []BrandDomain `gorm:"foreignKey:BrandID;constraint:OnDelete:CASCADE" json:"domains,omitempty"`
	Channels []Channel     `gorm:"foreignKey:BrandID" json:"-"`
}

// DeriveApplicationID 按 ADR-0009 从品牌包前缀与 flavor 派生 applicationId：<package_prefix>.<flavor>。
// 这是 applicationId 唯一的事实来源——不信任外部传入值。
// 商店后缀支持：flavor 中的 "_" 会被转换为 "."，使商店包 flavor（如 <base>_<storeCode>）
// 派生出点号分段的 appId（如 prefix.<base>.<storeCode>）。老数据 flavor 无下划线时结果不变（向后兼容）。
func (b *Brand) DeriveApplicationID(flavor string) string {
	return b.PackagePrefix + "." + strings.ReplaceAll(flavor, "_", ".")
}

func (Brand) TableName() string { return "brand" }

// BrandDomain 品牌级默认域名（小渠道默认继承）。position 0=主，1..3=备用。
type BrandDomain struct {
	ID       uint64 `gorm:"primaryKey;autoIncrement" json:"id"`
	BrandID  uint64 `gorm:"column:brand_id;not null;uniqueIndex:uk_brand_pos" json:"brandId"`
	Position int    `gorm:"column:position;not null;uniqueIndex:uk_brand_pos" json:"position"`
	URL      string `gorm:"column:url;type:varchar(255);not null" json:"url"`
	Enabled  bool   `gorm:"column:enabled;not null;default:true" json:"enabled"`
}

func (BrandDomain) TableName() string { return "brand_domain" }

// Channel 小渠道（= 一个 Gradle product flavor）。
// 唯一性约束（ADR-0009）：application_id 全局唯一（派生自 <品牌包前缀>.<flavor>）、(brand_id, flavor_name) 唯一。
// pal_code 不再全局唯一：营销 palcode 可跨品牌重复，仅作 URL 参数 /?palcode= 与编译期烧录。
type Channel struct {
	ID              uint64 `gorm:"primaryKey;autoIncrement" json:"id"`
	BrandID         uint64 `gorm:"column:brand_id;not null;uniqueIndex:uk_brand_flavor" json:"brandId"`
	FlavorName      string `gorm:"column:flavor_name;type:varchar(64);not null;uniqueIndex:uk_brand_flavor" json:"flavorName"`
	ApplicationID   string `gorm:"column:application_id;type:varchar(128);not null;uniqueIndex" json:"applicationId"`
	PalCode         string `gorm:"column:pal_code;type:varchar(64);not null;index" json:"palCode"`
	AppName         string `gorm:"column:app_name;type:varchar(128);not null" json:"appName"`
	Status          string `gorm:"column:status;type:varchar(16);not null;default:enabled" json:"status"`
	UseBrandDomains bool   `gorm:"column:use_brand_domains;not null;default:true" json:"useBrandDomains"`
	IconMasterURL   string `gorm:"column:icon_master_url;type:varchar(255)" json:"iconMasterUrl"`
	IconSetURL      string `gorm:"column:icon_set_url;type:varchar(255)" json:"iconSetUrl"`
	SplashURL       string `gorm:"column:splash_url;type:varchar(255)" json:"splashUrl"`
	Remark          string `gorm:"column:remark;type:varchar(255)" json:"remark"`
	// LiveVersion 线上版本号：运营**人工维护**的「当前已上线版本」备忘（如 1.2.3）。包太多记不住上次
	// 发的是哪个版本，故在后台记一笔。仅记录/展示：不参与打包（versionName 仍在打包中心填）、不下发 APK、
	// 不进 CLI 渲染的 CSV。空串 = 未记录。NOT NULL DEFAULT ''，AutoMigrate 补列时存量行自然为空。
	LiveVersion string `gorm:"column:live_version;type:varchar(32);not null;default:''" json:"liveVersion"`
	// SigningKey 签名 key 注册表 ID（见 signing_key.go）：空串 = 默认 key（构建机 Gradle
	// signingConfigs.release 那把，CN=bingo）；非空 = 该渠道需要用注册表里对应的另一把 keystore
	// 重签（如历史上架渠道的 CN=empty-app）。构建机 runner 打包后据此用 apksigner 重签。
	// DB 只存 ID，不存任何密钥材料（CLAUDE.md 护栏 4）。
	SigningKey string `gorm:"column:signing_key;type:varchar(32);not null;default:''" json:"signingKey,omitempty"`
	// HMSEnabled 该渠道是否集成华为 HMS/OAID（AppsFlyer oaid + hms-ads-identifier 依赖）。
	// 三态指针，因为「渠道粒度」是后加的，而存量语义是品牌/商店粒度（见 DefaultHMSEnabled）：
	//   nil   = 未显式配置 → 构建时回落默认规则（品牌整体开 HMS，或华为商店包 flavor 以 _hw 结尾）；
	//   true  = 显式集成（如上架华为商店但 flavor 不带 _hw 后缀的老渠道，本次需求的由来）；
	//   false = 显式不集成（即使品牌整体开着 HMS）。
	// 指针保证 AutoMigrate 补列后存量行为 NULL，行为与加列前完全一致（不误关任何包的 HMS）。
	HMSEnabled *bool  `gorm:"column:hms_enabled" json:"hmsEnabled,omitempty"`
	CreatedBy  uint64 `gorm:"column:created_by" json:"createdBy"`

	// StoreID 可选：渠道所属应用商店（华为/小米/Oppo 等）。非空时 flavor 形如 <base>_<store.Code>，
	// applicationId 据此派生出点号分段（见 Brand.DeriveApplicationID）。
	StoreID *uint64 `gorm:"column:store_id;index" json:"storeId,omitempty"`
	Store   *Store  `gorm:"foreignKey:StoreID" json:"store,omitempty"`

	// AdjustAppToken / AdjustEvents：Adjust 归因绑定（ADR-0013 / docs/admin/08-adjust.md §2）。
	// 均可空 = 该渠道未绑定 Adjust（合法状态，打包时不集成、不发事件）。
	// JSON 字段名 adjustAppToken / adjustEvents 与本结构体其余字段一致走 camelCase；
	// DB 列名 adjust_app_token / adjust_events 保持 snake_case（gorm column 标签，见下）不变。
	// AdjustAppToken 用指针：列允许 NULL，指针可原生对应 NULL/无值，避免历史行 NULL 的扫描问题。
	AdjustAppToken *string      `gorm:"column:adjust_app_token;type:varchar(64)" json:"adjustAppToken,omitempty"`
	AdjustEvents   AdjustEvents `gorm:"column:adjust_events;type:text" json:"adjustEvents,omitempty"`
	// AdjustBpRawEvents：BP 原始事件开关（本渠道打包时走新的 Adjust 事件逻辑，ADR-0013 延伸）。
	// 编译期 feature gate，沿 manifest → CLI → adjust-tokens.json → BuildConfig 与 adjustAppToken
	// 同一条链路下发。只有所属品牌为 bp 才允许 true（见 service.CreateChannel/UpdateChannel 校验），
	// 非 bp 恒为 false。JSON 不带 omitempty：false 也要显式带出，前端才能区分「未开」与「字段缺失」。
	AdjustBpRawEvents bool `gorm:"column:adjust_bp_raw_events;not null;default:false" json:"adjustBpRawEvents"`
	// AfOneLinkHost：本渠道在 AppsFlyer 后台的 OneLink 子域名（如 bpocmk001.onelink.me），一包一个、
	// 跨渠道唯一（service 层校验，空串不参与唯一）。CLI 据此渲染 App Links intent-filter；
	// 空串 = 未配置，该包不注册 App Links。只存规范化后的 host。JSON 不带 omitempty，空串也显式带出。
	AfOneLinkHost string `gorm:"column:af_onelink_host;type:varchar(128);not null;default:''" json:"afOneLinkHost"`
	// ExtraQuery：落地页自定义附加参数（选填），存规范化后的 query 串、不带前导 ?，如 "channel=fb&lang=en"。
	// 与域名是否继承品牌无关，随 /api/app/config 运行时下发（兼随 manifest 烧进 bootstrap.json 兜底），
	// APK 加载 ${域名URL}?palcode=X&<ExtraQuery>，改参数只需后台保存、不用重新打包。
	// palcode 只能由 PalCode 字段提供，此处禁止出现。JSON 不带 omitempty，空串也显式带出。
	ExtraQuery string `gorm:"column:extra_query;type:varchar(1024);not null;default:''" json:"extraQuery"`
	// AdjustDefaultTracker：Adjust 默认跟踪链接（default tracker）的 token，运营在本渠道的 Adjust app 里
	// 建好传音 tracker（网络 Transsion Holdings）后填入。**仅开启了传音归因的渠道可填**
	// （service 层校验，见 ADR-0022 及其修订）：传音标记混进不该带的包会把那些安装算到传音头上。
	// 沿 manifest → adjust-tokens.json → BuildConfig 下发，APK 在 initSdk 前 setDefaultTracker。
	// 空串 = 不设置。JSON 不带 omitempty，空串也显式带出。
	AdjustDefaultTracker string `gorm:"column:adjust_default_tracker;type:varchar(32);not null;default:''" json:"adjustDefaultTracker"`
	// TranssionAttribution 该渠道是否打传音归因标记（AF 预装名 + Adjust 默认 tracker，ADR-0022 修订）。
	// 三态指针，与 HMSEnabled 同理（渠道粒度是后加的，原判据是商店粒度，见 EffectiveTranssionAttribution）：
	//   nil   = 未显式配置 → 回落默认规则（应用商店为传音即开）；
	//   true  = 显式打开（非传音商店的包也可以，运营手动开）；
	//   false = 显式关闭（即使是传音商店的包）。
	// 指针保证 AutoMigrate 补列后存量行为 NULL，行为与加列前完全一致（不误关任何传音包）。
	// JSON 不带 omitempty：null 也显式带出，前端据此区分「跟随默认」与「显式关闭」。
	TranssionAttribution *bool `gorm:"column:transsion_attribution" json:"transsionAttribution"`

	CreatedAt time.Time `gorm:"column:created_at;autoCreateTime" json:"createdAt"`
	UpdatedAt time.Time `gorm:"column:updated_at;autoUpdateTime" json:"updatedAt"`

	Brand   *Brand          `gorm:"foreignKey:BrandID" json:"brand,omitempty"`
	Domains []ChannelDomain `gorm:"foreignKey:ChannelID;constraint:OnDelete:CASCADE" json:"domains,omitempty"`

	// LatestApkURL 非持久化：按 flavor 取最近一次成功构建的 APK 下载地址（ADR-0008，列表/卡片「下载最新包」）。
	LatestApkURL string `gorm:"-" json:"latestApkUrl,omitempty"`
}

func (Channel) TableName() string { return "channel" }

// HuaweiStoreFlavorSuffix 华为商店包的 flavor 后缀（store.code = hw，见 ADR-0009 商店后缀）。
const HuaweiStoreFlavorSuffix = "_hw"

// DefaultHMSEnabled 是「渠道没有显式配置 HMS 时」的默认规则，与 app/build.gradle 加渠道级开关
// 之前的存量判据完全一致：品牌整体开 HMS（bp），或该渠道是华为商店包（flavor 以 _hw 结尾）。
func DefaultHMSEnabled(brandHMS bool, flavor string) bool {
	return brandHMS || strings.HasSuffix(flavor, HuaweiStoreFlavorSuffix)
}

// EffectiveHMSEnabled 返回该渠道最终是否集成 HMS：显式配置优先，未配置则回落默认规则。
// 这是下发给构建侧（manifest → app/hms-channels.json → build.gradle）的唯一权威值。
func (c *Channel) EffectiveHMSEnabled(brandHMS bool) bool {
	if c.HMSEnabled != nil {
		return *c.HMSEnabled
	}
	return DefaultHMSEnabled(brandHMS, c.FlavorName)
}

// StoreCodeTranssion 传音商店（Palm Store：TECNO / Infinix / itel）的 store.code（ADR-0022）。
const StoreCodeTranssion = "tr"

// TranssionAFPreinstallName 传音在 AppsFlyer 的预装名称（传音《AF 渠道包接入》文档给定的固定值）。
// 传音商店的包在 manifest 写 meta-data AF_PRE_INSTALL_NAME=该值，AF 才会把安装记为传音渠道。
const TranssionAFPreinstallName = "shalltry_int"

// IsTranssionStore 该渠道是否属于传音商店（需已 Preload Store）。商店建渠道后不可改（会改包名），
// 所以它是「传音归因默认开不开」的稳定判据（见 EffectiveTranssionAttribution）。
func (c *Channel) IsTranssionStore() bool {
	return c.Store != nil && c.Store.Code == StoreCodeTranssion
}

// DefaultTranssionAttribution 是「渠道没有显式配置传音归因时」的默认规则，与加渠道级开关之前的
// 判据完全一致：应用商店为传音（tr）即开，其它商店 / 未选商店不开。
func DefaultTranssionAttribution(storeCode string) bool {
	return storeCode == StoreCodeTranssion
}

// EffectiveTranssionAttribution 返回该渠道最终是否打传音归因标记（需已 Preload Store）：
// 显式配置优先，未配置则回落默认规则。这是 manifest 下发两项传音标记的唯一权威判据。
func (c *Channel) EffectiveTranssionAttribution() bool {
	if c.TranssionAttribution != nil {
		return *c.TranssionAttribution
	}
	return c.IsTranssionStore()
}

// ChannelDomain 小渠道级域名覆盖（use_brand_domains=false 时生效）。
type ChannelDomain struct {
	ID        uint64 `gorm:"primaryKey;autoIncrement" json:"id"`
	ChannelID uint64 `gorm:"column:channel_id;not null;uniqueIndex:uk_ch_pos" json:"channelId"`
	Position  int    `gorm:"column:position;not null;uniqueIndex:uk_ch_pos" json:"position"`
	URL       string `gorm:"column:url;type:varchar(255);not null" json:"url"`
	Enabled   bool   `gorm:"column:enabled;not null;default:true" json:"enabled"`
}

func (ChannelDomain) TableName() string { return "channel_domain" }

// Store 应用商店（华为/小米/Oppo 等）。code 全局唯一、小写字母数字，一旦使用（被渠道引用）即不可改，
// 因为它已进入 applicationId 分段（见 Brand.DeriveApplicationID）。
type Store struct {
	ID        uint64    `gorm:"primaryKey;autoIncrement" json:"id"`
	Code      string    `gorm:"column:code;type:varchar(16);not null;uniqueIndex" json:"code"`
	Name      string    `gorm:"column:name;type:varchar(64);not null" json:"name"`
	Sort      int       `gorm:"column:sort;not null;default:0" json:"sort"`
	Status    string    `gorm:"column:status;type:varchar(16);not null;default:enabled" json:"status"`
	CreatedAt time.Time `gorm:"column:created_at;autoCreateTime" json:"createdAt"`
	UpdatedAt time.Time `gorm:"column:updated_at;autoUpdateTime" json:"updatedAt"`
}

func (Store) TableName() string { return "store" }

// DomainHealth 域名健康巡检结果（仅监控展示，不直接决定 APK 行为）。
type DomainHealth struct {
	ID        uint64    `gorm:"primaryKey;autoIncrement" json:"id"`
	URL       string    `gorm:"column:url;type:varchar(255);not null;index:idx_url_time" json:"url"`
	Status    string    `gorm:"column:status;type:varchar(16);not null;default:unknown" json:"status"`
	HTTPCode  int       `gorm:"column:http_code" json:"httpCode"`
	LatencyMs int       `gorm:"column:latency_ms" json:"latencyMs"`
	CheckedAt time.Time `gorm:"column:checked_at;autoCreateTime;index:idx_url_time" json:"checkedAt"`
}

func (DomainHealth) TableName() string { return "domain_health" }

// 构建任务/记录状态机枚举（ADR-0008）。
const (
	BuildQueued  = "queued"  // 已入队，等待 runner 领取
	BuildRunning = "running" // runner 已领取，构建中
	BuildSuccess = "success" // 构建成功
	BuildFailed  = "failed"  // 构建失败
)

// BuildRecord 构建记录。一次「打包」= 一条 build_record，承载状态机（queued/running/success/failed）与日志。
// 产物以 build_artifact 子表记录（每个 flavor 一条）。Flavors/ApkURLs 用 JSON 字符串存储以兼容 sqlite/mysql。
type BuildRecord struct {
	ID          uint64     `gorm:"primaryKey;autoIncrement" json:"id"`
	Name        string     `gorm:"column:name;type:varchar(128)" json:"name"` // 任务名，空则默认 <brand>-<versionName>-<YYYYMMDD-HHmm>
	BrandCode   string     `gorm:"column:brand_code;type:varchar(16);not null" json:"brandCode"`
	Flavors     string     `gorm:"column:flavors;type:text;not null" json:"flavors"` // JSON 数组字符串
	TestEvents  bool       `gorm:"column:test_events;not null;default:false" json:"testEvents"`
	Status      string     `gorm:"column:status;type:varchar(16);not null" json:"status"` // queued/running/success/failed
	Operator    string     `gorm:"column:operator;type:varchar(64)" json:"operator"`
	VersionName string     `gorm:"column:version_name;type:varchar(32)" json:"versionName"`
	ApkURLs     string     `gorm:"column:apk_urls;type:text" json:"apkUrls"`       // JSON 数组字符串（汇总，兼容旧字段）
	Log         string     `gorm:"column:log;type:longtext" json:"log,omitempty"`  // 完整构建日志（runner 增量上报追加）
	LogExcerpt  string     `gorm:"column:log_excerpt;type:text" json:"logExcerpt"` // 日志摘要（末段，列表展示用）
	StartedAt   time.Time  `gorm:"column:started_at;autoCreateTime" json:"startedAt"`
	FinishedAt  *time.Time `gorm:"column:finished_at" json:"finishedAt"`

	// ADIRegistration Android 开发者验证（包名注册）的账号标识：打包中心选填。非空时构建机在打包前把它写入
	// 本任务各 flavor 的 assets/adi-registration.properties（Google 据此 + 签名证书登记包名归属）；
	// 空串 = 不带该文件。任务级而非渠道级：标识属于 Google 账号，同账号下各包名共用。
	ADIRegistration string `gorm:"column:adi_registration;type:varchar(128);not null;default:''" json:"adiRegistration,omitempty"`

	Artifacts []BuildArtifact `gorm:"foreignKey:BuildRecordID;constraint:OnDelete:CASCADE" json:"artifacts,omitempty"`
}

func (BuildRecord) TableName() string { return "build_record" }

// BuildArtifact 单个 APK 产物（每个 flavor 一条）。apk_url 指向 nginx 静态目录（ADR-0008，APK 不走对象存储）。
type BuildArtifact struct {
	ID            uint64    `gorm:"primaryKey;autoIncrement" json:"id"`
	BuildRecordID uint64    `gorm:"column:build_record_id;not null;index" json:"buildRecordId"`
	Flavor        string    `gorm:"column:flavor;type:varchar(64);not null;index:idx_flavor_time" json:"flavor"`
	VersionName   string    `gorm:"column:version_name;type:varchar(32)" json:"versionName"`
	ApkURL        string    `gorm:"column:apk_url;type:varchar(512);not null" json:"apkUrl"`
	Size          int64     `gorm:"column:size;not null;default:0" json:"size"`
	CreatedAt     time.Time `gorm:"column:created_at;autoCreateTime;index:idx_flavor_time" json:"createdAt"`
}

func (BuildArtifact) TableName() string { return "build_artifact" }

// AdminUser 后台账号。RoleID 是 RBAC 落地后的鉴权依据（挂 Role）；
// Role 字符串列保留但不再参与鉴权，仅 seed.EnsureRBAC 一次性回填 RoleID 时读取（见 ADR 与 10-rbac.md）。
type AdminUser struct {
	ID           uint64    `gorm:"primaryKey;autoIncrement" json:"id"`
	Username     string    `gorm:"column:username;type:varchar(64);not null;uniqueIndex" json:"username"`
	PasswordHash string    `gorm:"column:password_hash;type:varchar(255);not null" json:"-"`
	Role         string    `gorm:"column:role;type:varchar(16);not null;default:operator" json:"-"`
	RoleID       uint64    `gorm:"column:role_id;not null;default:0;index" json:"roleId"`
	CreatedAt    time.Time `gorm:"column:created_at;autoCreateTime" json:"createdAt"`
}

func (AdminUser) TableName() string { return "admin_user" }

// Role RBAC 角色：一组权限点 + 一个数据范围（可见哪些品牌/渠道）。超级管理员角色内置
// （Builtin=true），拥有全部权限与全部数据范围、不可编辑/删除（鉴权解析时对 builtin 角色恒等取
// perm.AllCodes() + 全量 scope，不依赖 role_permission/role_brand/role_channel 落库，
// 见 internal/auth.RBAC）。
//
// ScopeAllBrands/ScopeAllChannels 是数据权限（docs/admin/10-rbac.md「数据权限」节）：默认 true
// （全部，含以后新建的品牌/渠道，是「标志位」而不是当前存量的快照）；false 时分别按 role_brand/
// role_channel 关联表生效，且渠道范围与品牌范围求交（见 auth.RBAC.RoleEffectiveScope）。
// 默认 true 保证「已有角色默认全部范围，不改变现状行为」——迁移只加列、AutoMigrate 同理。
type Role struct {
	ID               uint64    `gorm:"primaryKey;autoIncrement" json:"id"`
	Name             string    `gorm:"column:name;type:varchar(64);not null;uniqueIndex" json:"name"`
	Description      string    `gorm:"column:description;type:varchar(255)" json:"description"`
	Builtin          bool      `gorm:"column:builtin;not null;default:false" json:"builtin"`
	ScopeAllBrands   bool      `gorm:"column:scope_all_brands;not null;default:true" json:"scopeAllBrands"`
	ScopeAllChannels bool      `gorm:"column:scope_all_channels;not null;default:true" json:"scopeAllChannels"`
	CreatedAt        time.Time `gorm:"column:created_at;autoCreateTime" json:"createdAt"`
	UpdatedAt        time.Time `gorm:"column:updated_at;autoUpdateTime" json:"updatedAt"`
}

func (Role) TableName() string { return "role" }

// RolePermission 角色-权限点关联。(role_id, perm_code) 联合唯一。
type RolePermission struct {
	ID       uint64 `gorm:"primaryKey;autoIncrement" json:"id"`
	RoleID   uint64 `gorm:"column:role_id;not null;uniqueIndex:uk_role_perm" json:"roleId"`
	PermCode string `gorm:"column:perm_code;type:varchar(64);not null;uniqueIndex:uk_role_perm" json:"permCode"`
}

func (RolePermission) TableName() string { return "role_permission" }

// RoleBrand 角色-品牌数据范围关联。仅当 role.scope_all_brands=false 时生效
// （见 Role 与 auth.RBAC.RoleEffectiveScope 注释）。(role_id, brand_code) 联合唯一。
type RoleBrand struct {
	ID        uint64 `gorm:"primaryKey;autoIncrement" json:"id"`
	RoleID    uint64 `gorm:"column:role_id;not null;uniqueIndex:uk_role_brand" json:"roleId"`
	BrandCode string `gorm:"column:brand_code;type:varchar(16);not null;uniqueIndex:uk_role_brand" json:"brandCode"`
}

func (RoleBrand) TableName() string { return "role_brand" }

// RoleChannel 角色-渠道数据范围关联。仅当 role.scope_all_channels=false 时生效；
// 有效范围计算时还会与品牌范围求交（品牌范围收窄后，这里勾选的渠道若不在允许品牌内会自动失效，
// 不需要额外清理这张表，见 auth.RBAC.RoleEffectiveScope）。(role_id, channel_id) 联合唯一。
type RoleChannel struct {
	ID        uint64 `gorm:"primaryKey;autoIncrement" json:"id"`
	RoleID    uint64 `gorm:"column:role_id;not null;uniqueIndex:uk_role_channel" json:"roleId"`
	ChannelID uint64 `gorm:"column:channel_id;not null;uniqueIndex:uk_role_channel" json:"channelId"`
}

func (RoleChannel) TableName() string { return "role_channel" }

// AuditLog 审计日志。Detail 用 JSON 字符串。
type AuditLog struct {
	ID        uint64    `gorm:"primaryKey;autoIncrement" json:"id"`
	UserID    uint64    `gorm:"column:user_id" json:"userId"`
	Action    string    `gorm:"column:action;type:varchar(64);not null" json:"action"`
	Target    string    `gorm:"column:target;type:varchar(128)" json:"target"`
	Detail    string    `gorm:"column:detail;type:text" json:"detail"`
	CreatedAt time.Time `gorm:"column:created_at;autoCreateTime" json:"createdAt"`
}

func (AuditLog) TableName() string { return "audit_log" }

// AllModels 返回全部模型指针，供 AutoMigrate 使用。
func AllModels() []any {
	return []any{
		&Brand{},
		&BrandDomain{},
		&Store{},
		&Channel{},
		&ChannelDomain{},
		&DomainHealth{},
		&BuildRecord{},
		&BuildArtifact{},
		&Role{},
		&RolePermission{},
		&RoleBrand{},
		&RoleChannel{},
		&AdminUser{},
		&AuditLog{},
		// 推送功能（ADR-0012）
		&PushDeviceToken{},
		&PushCampaign{},
		&PushCampaignTarget{},
		&PushRecord{},
		// 上架包 + AB 面网关
		&ListingApp{},
		&ListingDomain{},
		&ListingGate{},
		&ListingGateLog{},
		// 渠道设备上报
		&ChannelDevice{},
		// 马甲包弹窗模块（ADR-0019）
		&Popup{},
		&PopupCard{},
		&PopupPosition{},
		&PopupStatDaily{},
		&PopupEventBatch{},
	}
}
