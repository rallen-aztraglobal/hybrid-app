package service

import (
	"context"
	"encoding/json"
	"fmt"
	"net/url"
	"strings"
)

// 上架包广告位配置。
//
// 存在 listing_app.ads_config 一个 JSON 文本列里，网关判定时原样下发给客户端
// （客户端契约见 docs/admin/16-ad-slots.md）。
//
// **不配置 = 功能不存在**：ads_config 为空字符串时，网关响应里既没有 ads 也没有
// popup 字段，和加这个功能之前逐字节相同。所以这套东西上线不会改变任何现有包的行为。

// AdCreative 一条素材：一张图 + 一个落地地址。
//
// 字段少是故意的 —— 排版交给图片本身。加字段就意味着客户端要跟着改、跟着发版，
// 自有广告位「不发版就能换」的意义就没了。
type AdCreative struct {
	ImageURL string `json:"imageUrl"`
	ClickURL string `json:"clickUrl"`
	// Height 只有底部横幅用，单位是逻辑像素。全屏位不填。
	Height int `json:"height,omitempty"`
}

func (c AdCreative) empty() bool {
	return strings.TrimSpace(c.ImageURL) == "" && strings.TrimSpace(c.ClickURL) == ""
}

// AdRules 插屏与激励位的节奏。客户端对每一项都有上下限，越界会被忽略退回默认；
// 这里保存时也校验一遍，让运营在 Console 上就看到错，而不是配完没生效还不知道为什么。
type AdRules struct {
	LaunchDelaySeconds      int `json:"launchDelaySeconds"`
	PeriodicIntervalSeconds int `json:"periodicIntervalSeconds"`
	PeriodicMinHands        int `json:"periodicMinHands"`
	PostResultDelaySeconds  int `json:"postResultDelaySeconds"`
	CloseDelaySeconds       int `json:"closeDelaySeconds"`
	RewardChips             int `json:"rewardChips"`
	RewardCooldownSeconds   int `json:"rewardCooldownSeconds"`
	RewardSessionCap        int `json:"rewardSessionCap"`
}

// AdSlots 四个广告位 + 节奏。
type AdSlots struct {
	BannerBottom         AdCreative `json:"bannerBottom,omitzero"`
	InterstitialLaunch   AdCreative `json:"interstitialLaunch,omitzero"`
	InterstitialPeriodic AdCreative `json:"interstitialPeriodic,omitzero"`
	RewardedChips        AdCreative `json:"rewardedChips,omitzero"`
	Rules                AdRules    `json:"rules"`
}

// BPopup 判 B 时那张卡片的文案与配图。三项都可空，客户端有兜底文案。
type BPopup struct {
	Title            string `json:"title,omitempty"`
	Body             string `json:"body,omitempty"`
	ImageURL         string `json:"imageUrl,omitempty"`
	CountdownSeconds int    `json:"countdownSeconds,omitempty"`
}

// ListingAds 是存进 ads_config 的完整结构，也是 Console 读写的形状。
type ListingAds struct {
	Ads   AdSlots `json:"ads"`
	Popup BPopup  `json:"popup"`
}

// DefaultListingAds 是 Console 打开一个还没配过的包时拿到的东西。
// 节奏给一套保守的默认值，素材全空。
func DefaultListingAds() ListingAds {
	return ListingAds{
		Ads: AdSlots{
			Rules: AdRules{
				LaunchDelaySeconds:      3,
				PeriodicIntervalSeconds: 300,
				PeriodicMinHands:        3,
				PostResultDelaySeconds:  2,
				CloseDelaySeconds:       5,
				RewardChips:             500,
				RewardCooldownSeconds:   120,
				RewardSessionCap:        5,
			},
		},
		Popup: BPopup{CountdownSeconds: 5},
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
	type slot struct {
		name     string
		c        AdCreative
		isBanner bool
	}
	for _, s := range []slot{
		{"底部横幅", in.Ads.BannerBottom, true},
		{"启动插屏", in.Ads.InterstitialLaunch, false},
		{"周期插屏", in.Ads.InterstitialPeriodic, false},
		{"强制看广告", in.Ads.RewardedChips, false},
	} {
		if s.c.empty() {
			continue // 整条留空 = 这个位不投，合法
		}
		if err := checkHTTPS(s.name+"的图片地址", s.c.ImageURL); err != nil {
			return err
		}
		if err := checkHTTPS(s.name+"的落地地址", s.c.ClickURL); err != nil {
			return err
		}
		if s.isBanner && (s.c.Height < 24 || s.c.Height > 320) {
			return errBadRequest("底部横幅的高度需在 24–320 之间")
		}
	}

	r := in.Ads.Rules
	for _, chk := range []struct {
		name   string
		v      int
		lo, hi int
	}{
		{"启动插屏延迟", r.LaunchDelaySeconds, 2, 120},
		{"周期插屏间隔", r.PeriodicIntervalSeconds, 0, 3600},
		{"周期插屏最少局数", r.PeriodicMinHands, 1, 50},
		{"结算后延迟", r.PostResultDelaySeconds, 0, 10},
		{"关闭倒计时", r.CloseDelaySeconds, 0, 15},
		{"奖励筹码数", r.RewardChips, 0, 100000},
		{"奖励冷却", r.RewardCooldownSeconds, 0, 3600},
		{"单次启动奖励上限", r.RewardSessionCap, 0, 50},
	} {
		if chk.v < chk.lo || chk.v > chk.hi {
			return errBadRequest(fmt.Sprintf("%s 需在 %d–%d 之间", chk.name, chk.lo, chk.hi))
		}
	}

	if in.Popup.ImageURL != "" {
		if err := checkHTTPS("弹窗图片地址", in.Popup.ImageURL); err != nil {
			return err
		}
	}
	if in.Popup.CountdownSeconds < 0 || in.Popup.CountdownSeconds > 15 {
		return errBadRequest("弹窗倒计时需在 0–15 秒之间")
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

// adsForGate 给网关响应用：把存的配置拆成 ads / popup 两段。
//
// 整条素材为空的位会被剔掉 —— 客户端看到 null 和看不到这个键是一样的处理，
// 但少传一截能让响应体保持干净，也便于在抓包里一眼看出配了哪几个位。
func adsForGate(raw string) (*AdSlots, *BPopup) {
	if strings.TrimSpace(raw) == "" {
		return nil, nil
	}
	cfg := ParseListingAds(raw)

	slots := cfg.Ads
	any := false
	for _, c := range []AdCreative{
		slots.BannerBottom, slots.InterstitialLaunch,
		slots.InterstitialPeriodic, slots.RewardedChips,
	} {
		if !c.empty() {
			any = true
			break
		}
	}
	var outAds *AdSlots
	if any {
		outAds = &slots
	}

	var outPopup *BPopup
	if cfg.Popup.Title != "" || cfg.Popup.Body != "" || cfg.Popup.ImageURL != "" {
		p := cfg.Popup
		outPopup = &p
	}
	return outAds, outPopup
}
