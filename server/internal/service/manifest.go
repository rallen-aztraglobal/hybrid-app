package service

import (
	"context"
	"fmt"
	"strings"
	"time"

	"github.com/hybrid-app/server/internal/auth"
	"github.com/hybrid-app/server/internal/model"
	"github.com/hybrid-app/server/internal/repo"
)

// BuildManifest 是 GET /api/build/manifest?brand= 的响应（docs/admin/01 §5.5）。
// CLI 据此重写 channels/<brand>.csv + res + 每 flavor 的 assets/bootstrap.json，Gradle 零改动（ADR-0004）。
type BuildManifest struct {
	Brand         string            `json:"brand"`
	Scheme        string            `json:"scheme"`
	HMSEnabled    bool              `json:"hmsEnabled"`
	BrandDomains  []string          `json:"brandDomains"`  // 品牌默认域名（继承用）
	ConfigBaseURL string            `json:"configBaseUrl"` // CDN 配置端点前缀（烧录进 bootstrap.json）
	GeneratedAt   string            `json:"generatedAt"`
	Channels      []ManifestChannel `json:"channels"`
	// AdjustDeepLinkHost 该品牌 Adjust 品牌短链的 host（如 link.bingoplus.com），空 = 未配置。
	// omitempty：未配置的品牌（含非 bp）不下发该字段，CLI 侧按缺失/空同等对待。
	AdjustDeepLinkHost string `json:"adjustDeepLinkHost,omitempty"`
}

// ManifestChannel 单个渠道的全量信息。
//
// AdjustAppToken/AdjustEvents（ADR-0013 / docs/admin/08-adjust.md §5）：原样带出该渠道的 Adjust 绑定，
// 供 CLI pull/build 渲染 app/adjust-tokens.json（键=applicationId）；JSON 字段名 adjustAppToken /
// adjustEvents，与渠道 CRUD API 及本结构体其余字段一致走 camelCase。空 token 表示该渠道未绑定 Adjust，
// CLI 侧应据此跳过、不写入 adjust-tokens.json（保持依赖恒在 classpath、按 flavor 探测开关的心智）。
type ManifestChannel struct {
	FlavorName        string            `json:"flavorName"`
	ApplicationID     string            `json:"applicationId"`
	PalCode           string            `json:"palCode"`
	AppName           string            `json:"appName"`
	Status            string            `json:"status"`
	EffectiveDomains  []string          `json:"effectiveDomains"` // 合并继承后的域名（写 bootstrap.json 兜底）
	ResZipURL         string            `json:"resZipUrl"`        // 资源 zip 地址（CLI 下载解压到 flavor 目录）
	SplashURL         string            `json:"splashUrl"`
	ConfigSnapshotURL string            `json:"configSnapshotUrl"` // 该渠道的 CDN 配置快照地址
	AdjustAppToken    string            `json:"adjustAppToken,omitempty"`
	AdjustEvents      map[string]string `json:"adjustEvents,omitempty"`
	// SigningKey 签名 key 注册表 ID（空 = 默认 key）：构建机 runner 打包后据此用 apksigner 重签
	// （见 model.SigningKeyInfo）。CSVLine 不带出——Gradle 读的四列格式不变。
	SigningKey string `json:"signingKey,omitempty"`
	// HMSEnabled 该渠道是否集成华为 HMS/OAID，**已解析成有效值**（显式配置优先，未配置回落
	// 「品牌整体开 HMS 或 _hw 华为商店包」的默认规则，见 model.Channel.EffectiveHMSEnabled）。
	// CLI 据此渲染 app/hms-channels.json，供 build.gradle 的旁路块按 applicationId 查表决定
	// 是否注入 OAID 依赖。用指针只为兼容老 CLI/老后端组合：字段缺失（null）时 CLI 自行回落
	// 同一套默认规则，不会把 bp/_hw 包的 HMS 误关成 false。CSVLine 不带出——CSV 四列格式不变。
	HMSEnabled *bool `json:"hmsEnabled,omitempty"`
	// AdjustBpRawEvents：BP 原始事件开关，原样带出渠道值（编译期 feature gate，沿本条 manifest
	// 链路下发给 CLI → adjust-tokens.json → BuildConfig，与 AdjustAppToken 同一条链路）。
	AdjustBpRawEvents bool `json:"adjustBpRawEvents,omitempty"`
	// AfOneLinkHost：AppsFlyer OneLink 子域名（已规范化），原样带出；空 = 该包不注册 App Links，
	// omitempty 不下发。
	AfOneLinkHost string `json:"afOneLinkHost,omitempty"`
	// ExtraQuery：落地页自定义附加参数（已规范化），CLI 写进 bootstrap.json 作首启兜底；
	// 运行时以 /api/app/config 下发的值为准。空 = 无，omitempty 不下发。
	ExtraQuery string `json:"extraQuery,omitempty"`
	// 以下两项是传音归因标记（ADR-0022 及其修订），**只对开了传音归因的渠道下发**（未显式配置时
	// 商店为传音即开，见 model.Channel.EffectiveTranssionAttribution），其它渠道恒不带（omitempty），
	// 即使库里残留了值也不会进包：传音标记混进不该带的包会把那些安装算到传音头上。

	// AdjustDefaultTracker：传音渠道的 Adjust 默认跟踪链接 token，CLI 写进 adjust-tokens.json 的
	// defaultTracker（随 appToken 一起，未绑定 Adjust 的渠道自然不生效）。仅开了传音归因的渠道下发。
	AdjustDefaultTracker string `json:"adjustDefaultTracker,omitempty"`
	// AfPreinstallName：AppsFlyer 预装名称（传音固定 shalltry_int），CLI 渲染 app/appsflyer-preinstall.json，
	// build.gradle 据此给该变体合并 meta-data AF_PRE_INSTALL_NAME。与 Adjust 是否绑定无关。仅开了传音归因的渠道下发。
	AfPreinstallName string `json:"afPreinstallName,omitempty"`
}

// CSVLine 渲染成与现有 channels/*.csv 字节级兼容的一行：flavor|applicationId|palCode|appName。
func (m ManifestChannel) CSVLine() string {
	return strings.Join([]string{m.FlavorName, m.ApplicationID, m.PalCode, m.AppName}, "|")
}

// appConfigBaseURL 返回烧进 bootstrap.json 的运行时配置端点基址。
// APK 用 GET ${base}?appId=<applicationId> 拉「该渠道当前的 web 域名列表」（ADR-0002/0009）。
// 优先 APP_CONFIG_BASE_URL（如 https://api.<域名>/api/app/config）；未设则回退对象存储前缀
// （旧静态快照方案，但那样烧进 APK 的是相对地址、拉不到实时配置、改域名不热更）。
func (s *Service) appConfigBaseURL() string {
	if b := strings.TrimRight(strings.TrimSpace(s.cfg.AppConfigBaseURL), "/"); b != "" {
		return b
	}
	return s.storage.PublicURL("app-config")
}

// BuildManifestForBrand 组装某品牌的构建 manifest。
// scope 是调用者的数据范围（数据权限强制点：GET /build/manifest 按范围裁剪，见
// docs/admin/10-rbac.md）：runner 恒 auth.FullScope()（不受数据权限约束，要拉全量才能构建）；
// 非全量范围的人类账号请求一个不在范围内的品牌时，channels 会被过滤到空（不做硬性 404——
// 品牌枚举本身不敏感，裁剪掉的是渠道明细）。
func (s *Service) BuildManifestForBrand(ctx context.Context, scope auth.Scope, brandCode string) (*BuildManifest, error) {
	brand, err := s.repo.GetBrandByCode(ctx, brandCode)
	if err != nil {
		return nil, errNotFound(fmt.Sprintf("品牌 %q 不存在", brandCode))
	}

	brandDomains := make([]string, 0, len(brand.Domains))
	for _, d := range brand.Domains {
		if d.Enabled {
			brandDomains = append(brandDomains, d.URL)
		}
	}

	// 拉取该品牌所有 enabled 渠道（archived/disabled 不下发给构建），按数据范围裁剪。
	chFilter := repo.ChannelFilter{
		BrandCode: brandCode,
		Status:    model.ChannelEnabled,
		PageSize:  500,
	}
	ApplyChannelScope(&chFilter, scope)
	list, _, err := s.repo.ListChannels(ctx, chFilter)
	if err != nil {
		return nil, err
	}

	out := &BuildManifest{
		Brand:              brand.Code,
		Scheme:             brand.Scheme,
		HMSEnabled:         brand.HMSEnabled,
		BrandDomains:       brandDomains,
		ConfigBaseURL:      s.appConfigBaseURL(),
		GeneratedAt:        time.Now().UTC().Format(time.RFC3339),
		AdjustDeepLinkHost: brand.AdjustDeepLinkHost,
	}
	for i := range list {
		ch := &list[i]
		eff, err := s.effectiveDomains(ctx, ch.ID)
		if err != nil {
			return nil, err
		}
		adjustToken := ""
		if ch.AdjustAppToken != nil {
			adjustToken = *ch.AdjustAppToken
		}
		defaultTracker, afPreinstall := "", ""
		// 传音归因开关（ADR-0022 修订）：显式配置优先，未配置则商店为传音即开。
		if ch.EffectiveTranssionAttribution() {
			// 再按格式过一道：库里的值若是绕过 service 直接写入的脏数据（带引号、尖括号等），
			// 原样下发会让 build.gradle 拼出的 BuildConfig 编译失败，宁可不设 tracker。
			if adjustTrackerTokenRe.MatchString(ch.AdjustDefaultTracker) {
				defaultTracker = ch.AdjustDefaultTracker
			}
			afPreinstall = model.TranssionAFPreinstallName
		}
		out.Channels = append(out.Channels, ManifestChannel{
			FlavorName:        ch.FlavorName,
			ApplicationID:     ch.ApplicationID,
			PalCode:           ch.PalCode,
			AppName:           ch.AppName,
			Status:            ch.Status,
			EffectiveDomains:  eff,
			HMSEnabled:        boolPtr(ch.EffectiveHMSEnabled(brand.HMSEnabled)),
			ResZipURL:         ch.IconSetURL,
			SplashURL:         ch.SplashURL,
			ConfigSnapshotURL: s.SnapshotURL(ch.ApplicationID),
			AdjustAppToken:    adjustToken,
			AdjustEvents:      map[string]string(ch.AdjustEvents),
			SigningKey:        ch.SigningKey,
			AdjustBpRawEvents: ch.AdjustBpRawEvents,
			AfOneLinkHost:     ch.AfOneLinkHost,
			ExtraQuery:        ch.ExtraQuery,

			AdjustDefaultTracker: defaultTracker,
			AfPreinstallName:     afPreinstall,
		})
	}
	return out, nil
}

// boolPtr 返回指向 v 的指针（manifest 里用指针区分「未下发」与「显式 false」）。
func boolPtr(v bool) *bool { return &v }
