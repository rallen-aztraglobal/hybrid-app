package service

import (
	"context"
	"encoding/json"
	"fmt"
	"net/url"
	"regexp"
	"slices"
	"strings"
)

// 上架包广告位配置。
//
// 存在 listing_app.ads_config 一个 JSON 文本列里，网关判定时原样下发给客户端
// （客户端契约见 docs/admin/16-ad-slots.md）。
//
// **不配置 = 功能不存在**：ads_config 为空字符串时，网关响应里既没有 ads 也没有
// popup 字段，和加这个功能之前逐字节相同。所以这套东西上线不会改变任何现有包的行为。

// PopupFrequencyCap 弹窗频次上限。**MaxPerDay 为 0 表示不限**。
type PopupFrequencyCap struct {
	MaxPerDay         int `json:"maxPerDay"`
	MinSecondsBetween int `json:"minSecondsBetween"`
}

// BPopup 判 B 时那张卡片的文案、配图与按钮。全部可空，客户端有兜底文案。
//
// CountdownSeconds 是 1.0.0+2 那版「倒计时数完自动跳转」留下的字段。
// 1.0.0+4 起弹窗改成了「有关闭键 + 单独一个 CTA 按钮」（对齐 goldenjoker），
// **客户端已经不再读它**。保留是为了老版本客户端还在线上跑时响应不变形。
type BPopup struct {
	Title            string            `json:"title,omitempty"`
	Body             string            `json:"body,omitempty"`
	ImageURL         string            `json:"imageUrl,omitempty"`
	CtaLabel         string            `json:"ctaLabel,omitempty"`
	CountdownSeconds int               `json:"countdownSeconds,omitempty"`
	FrequencyCap     PopupFrequencyCap `json:"frequencyCap,omitzero"`
}

// ListingPopup 一条按点位弹的公告类弹窗（对齐 goldenjoker 的 popups[]）。
//
// Trigger 四选一：app_open / home / after_convert / resume。
// 客户端对不认识的 trigger 整条丢弃，所以这里保存时就挡住，免得运营配完没生效还不知道为什么。
type ListingPopup struct {
	ID           string            `json:"id"`
	Enabled      bool              `json:"enabled"`
	Trigger      string            `json:"trigger"`
	Title        string            `json:"title"`
	Body         string            `json:"body"`
	ImageURL     string            `json:"imageUrl,omitempty"`
	CtaLabel     string            `json:"ctaLabel,omitempty"`
	CtaURL       string            `json:"ctaUrl,omitempty"`
	OpenMode     string            `json:"openMode,omitempty"`
	FrequencyCap PopupFrequencyCap `json:"frequencyCap,omitzero"`
}

// PopupTriggers 是客户端认的四个点位，顺序即 Console 下拉框的顺序。
var PopupTriggers = []string{"app_open", "home", "after_convert", "resume"}

// ListingAds 是存进 ads_config 的完整结构，也是 Console 读写的形状。
type ListingAds struct {
	Popup BPopup `json:"popup"`

	// AppKind 是包的类型（tool / game），决定哪些广告位可配。
	// 空值按 tool 处理 —— 见 NormalizeAppKind 里为什么默认 tool。
	AppKind string `json:"appKind,omitempty"`

	// Popups 公告类弹窗，可为空。
	Popups []ListingPopup `json:"popups,omitempty"`

	// WebviewAllowlist 允许在应用内 WebView 打开的主机名。**子域名要逐条列**。
	// 空名单 = 所有 CTA 都不给按钮（客户端默认拒绝），判 B 那条除外。
	WebviewAllowlist []string `json:"webviewAllowlist,omitempty"`

	// AdsEnabled 是广告位的总开关，对应 goldenjoker 的 `featureFlags.ads`。
	// 关掉时一条 placement 都不下发 —— 客户端的 AdService 第一行就是查这个开关，
	// 所以这是最省事也最可靠的「一键停投」。
	AdsEnabled bool `json:"adsEnabled"`

	// Placements 广告网络 / 自有素材位，见 listing_placements.go。
	Placements []AdPlacement `json:"placements,omitempty"`
}

// DefaultListingAds 是 Console 打开一个还没配过的包时拿到的东西：
// 什么都没开、什么都没配。
//
// **广告位一个都不预置**，连关着的占位条目都不给。空列表下发出去就是
// 「这个包没有广告」，和加这个功能之前逐字节相同 —— 这是它能安全上线的前提。
func DefaultListingAds() ListingAds {
	return ListingAds{
		AppKind: AppKindTool,
		Popup:   BPopup{CountdownSeconds: 5},
	}
}

// ParseListingAds 从 ads_config 文本还原。空字符串或解析失败都返回默认值 ——
// 一个坏掉的 JSON 不该让 Console 打不开，也不该让网关判定失败。
func ParseListingAds(raw string) ListingAds {
	out := DefaultListingAds()
	if strings.TrimSpace(raw) == "" {
		return out
	}
	if err := json.Unmarshal([]byte(raw), &out); err != nil {
		return DefaultListingAds()
	}
	return out
}

// ValidateListingAds 保存前校验。错误直接回给 Console 显示。
func ValidateListingAds(in ListingAds) error {
	if k := strings.TrimSpace(in.AppKind); k != "" && k != AppKindTool && k != AppKindGame {
		return errBadRequest("包的类型只能是 " + strings.Join(AppKinds, " / ") + "：" + k)
	}

	if in.Popup.ImageURL != "" {
		if err := checkHTTPS("弹窗图片地址", in.Popup.ImageURL); err != nil {
			return err
		}
	}
	if in.Popup.CountdownSeconds < 0 || in.Popup.CountdownSeconds > 15 {
		return errBadRequest("弹窗倒计时需在 0–15 秒之间")
	}
	if err := checkCap("判 B 弹窗", in.Popup.FrequencyCap); err != nil {
		return err
	}

	seen := map[string]bool{}
	for i, p := range in.Popups {
		label := fmt.Sprintf("第 %d 条弹窗", i+1)
		if strings.TrimSpace(p.ID) == "" {
			return errBadRequest(label + " 缺少 id")
		}
		// id 是频次计数的键：重了两条弹窗会共用一个计数器，配出来的上限就不是运营想的那个。
		if seen[p.ID] {
			return errBadRequest(label + " 的 id 与前面某条重复：" + p.ID)
		}
		seen[p.ID] = true
		if !slices.Contains(PopupTriggers, p.Trigger) {
			return errBadRequest(label + " 的触发点位需是 " + strings.Join(PopupTriggers, " / "))
		}
		if strings.TrimSpace(p.Title) == "" || strings.TrimSpace(p.Body) == "" {
			return errBadRequest(label + " 的标题和正文都不能为空")
		}
		if p.ImageURL != "" {
			if err := checkHTTPS(label+"的图片地址", p.ImageURL); err != nil {
				return err
			}
		}
		if p.CtaURL != "" {
			if err := checkHTTPS(label+"的按钮地址", p.CtaURL); err != nil {
				return err
			}
			// 与自有素材位共用同一个检查，省得两处口径漂移。
			if err := checkCtaHostAllowed(label, p.CtaURL, in.WebviewAllowlist); err != nil {
				return err
			}
		}
		if p.CtaLabel != "" && p.CtaURL == "" {
			return errBadRequest(label + " 填了按钮文案却没填按钮地址")
		}
		if err := checkCap(label, p.FrequencyCap); err != nil {
			return err
		}
	}

	for i, h := range in.WebviewAllowlist {
		if !hostPattern.MatchString(strings.ToLower(strings.TrimSpace(h))) {
			return errBadRequest(fmt.Sprintf("白名单第 %d 条不是一个主机名：%s（只填域名，不要带 https:// 和路径）", i+1, h))
		}
	}
	// 白名单先校验完再查 placements —— 自有素材位的落地地址要拿它比对。
	if err := validatePlacements(in.Placements, in.AppKind, in.WebviewAllowlist); err != nil {
		return err
	}
	return nil
}

// hostPattern 与客户端 PopupService.applyFromGate 里的正则同口径。
var hostPattern = regexp.MustCompile(`^[a-z0-9.-]+$`)

func checkCap(label string, c PopupFrequencyCap) error {
	// MaxPerDay 0 = 不限，是合法值，所以下限取 0。
	if c.MaxPerDay < 0 || c.MaxPerDay > 50 {
		return errBadRequest(label + " 的每日上限需在 0–50 之间（0 = 不限）")
	}
	if c.MinSecondsBetween < 0 || c.MinSecondsBetween > 86400 {
		return errBadRequest(label + " 的最小间隔需在 0–86400 秒之间")
	}
	return nil
}

// checkHTTPS 只接受 https。客户端会拒掉 http —— 走明文就得给整个 App 开 cleartext，
// 那是给所有流量开的口子。在这里挡住，运营当场就知道，不用等装到手机上发现不显示。
func checkHTTPS(field, raw string) error {
	u, err := url.Parse(strings.TrimSpace(raw))
	if err != nil || u.Scheme != "https" || u.Host == "" {
		return errBadRequest(field + " 必须是完整的 https 地址")
	}
	return nil
}

// GetListingAds 读某个上架包的广告配置（没配过就是默认值）。
func (s *Service) GetListingAds(ctx context.Context, listingID uint64) (*ListingAds, error) {
	l, err := s.repo.GetListing(ctx, listingID)
	if err != nil {
		return nil, errNotFound("上架包不存在")
	}
	cfg := ParseListingAds(l.AdsConfig)
	return &cfg, nil
}

// SetListingAds 保存。校验不过直接报错，不写库。
func (s *Service) SetListingAds(ctx context.Context, listingID uint64, in ListingAds) error {
	if err := ValidateListingAds(in); err != nil {
		return err
	}
	if _, err := s.repo.GetListing(ctx, listingID); err != nil {
		return errNotFound("上架包不存在")
	}
	blob, err := json.Marshal(in)
	if err != nil {
		return fmt.Errorf("序列化广告配置失败: %w", err)
	}
	if err := s.repo.UpdateListingFields(ctx, listingID, map[string]any{"ads_config": string(blob)}); err != nil {
		return fmt.Errorf("保存广告配置失败: %w", err)
	}
	return nil
}

// adsForGate 给网关响应用：把存的配置拆成下发给客户端的几段。
//
// 关掉、或这类包不该有的位会被剔掉 —— 客户端看到 enabled=false 和看不到这一条
// 处理一样，少传一截能让抓包里一眼看出线上实际在投哪几个位。
//
// 返回值用结构体而不是一串裸值：这个函数每加一种下发内容就多一个返回值，
// 到第五个时调用点的 `a, b, c, d, e :=` 已经没人读得出谁是谁了。
type gateAds struct {
	Popup      *BPopup
	Popups     []ListingPopup
	Allowlist  []string
	AdsEnabled bool
	Placements []AdPlacement
}

func adsForGate(raw string) gateAds {
	if strings.TrimSpace(raw) == "" {
		return gateAds{}
	}
	cfg := ParseListingAds(raw)

	var outPopup *BPopup
	if cfg.Popup.Title != "" || cfg.Popup.Body != "" || cfg.Popup.ImageURL != "" {
		p := cfg.Popup
		outPopup = &p
	}

	// 关掉的弹窗不下发：客户端看到 enabled=false 和看不到这一条是一样的处理，
	// 少传一截能让抓包里一眼看出线上实际在弹哪几条。
	var outPopups []ListingPopup
	for _, p := range cfg.Popups {
		if p.Enabled {
			outPopups = append(outPopups, p)
		}
	}

	var outAllow []string
	if len(cfg.WebviewAllowlist) > 0 {
		outAllow = slices.Clone(cfg.WebviewAllowlist)
	}

	// 总开关关着就一条 placement 都不下发。客户端那边也会查这个开关，
	// 两道都做是刻意的：开关漏传时客户端仍然不投，fail-closed。
	var outPlacements []AdPlacement
	if cfg.AdsEnabled {
		outPlacements = placementsForGate(cfg.Placements, cfg.AppKind)
	}

	return gateAds{
		Popup:      outPopup,
		Popups:     outPopups,
		Allowlist:  outAllow,
		AdsEnabled: cfg.AdsEnabled,
		Placements: outPlacements,
	}
}

// bSide 返回判 B 时该下发的那一份：广告网络（AdMob）的位全部剔掉，
// 自有素材位、弹窗、白名单原样保留。理由见 placementsForBSide。
//
// 剔完一条不剩时总开关一并置 false：客户端的 available() 两样都查，
// 让这两个值保持一致，抓包时也不会出现「开着但一条都没有」的迷惑状态。
func (g gateAds) bSide() gateAds {
	g.Placements = placementsForBSide(g.Placements)
	if len(g.Placements) == 0 {
		g.AdsEnabled = false
	}
	return g
}
