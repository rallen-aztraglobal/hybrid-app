package service

import (
	"strings"
	"testing"
)

// 默认值必须自己能过校验 —— 否则运营打开一个没配过的包、什么都不改点保存就报错。
func TestDefaultListingAdsIsValid(t *testing.T) {
	if err := ValidateListingAds(DefaultListingAds()); err != nil {
		t.Fatalf("默认配置应当合法，却报错: %v", err)
	}
}

// 默认不预置任何广告位：一个没配过的包，网关响应里不该多出 placements。
func TestDefaultListingAdsHasNoPlacements(t *testing.T) {
	if got := DefaultListingAds(); len(got.Placements) != 0 || got.AdsEnabled {
		t.Fatalf("默认不该有广告位、也不该开总开关，got %+v", got)
	}
}

// 这条是整套东西能安全上线的前提：**没配过的包，网关响应里一个新字段都不许出现**。
func TestAdsForGateEmptyConfig(t *testing.T) {
	for _, raw := range []string{"", "   "} {
		g := adsForGate(raw)
		if g.Popup != nil || g.Popups != nil || g.Allowlist != nil ||
			g.AdsEnabled || g.Placements != nil {
			t.Fatalf("空配置不该产出任何字段，got %+v", g)
		}
	}
}

// 坏掉的 JSON 不该让网关判定失败 —— 退回默认（= 什么都不投）即可。
func TestAdsForGateBrokenJSON(t *testing.T) {
	g := adsForGate("{不是 JSON")
	if g.Popup != nil || g.Popups != nil || g.Allowlist != nil ||
		g.AdsEnabled || g.Placements != nil {
		t.Fatalf("坏 JSON 应当退回默认（什么都不投），got %+v", g)
	}
}

// 关掉的弹窗不下发；开着的照常下发，白名单原样带出去。
func TestAdsForGateFiltersDisabledPopups(t *testing.T) {
	cfg := DefaultListingAds()
	cfg.WebviewAllowlist = []string{"promo.example.com"}
	cfg.Popups = []ListingPopup{
		{ID: "on", Enabled: true, Trigger: "home", Title: "T", Body: "B"},
		{ID: "off", Enabled: false, Trigger: "resume", Title: "T", Body: "B"},
	}
	g := adsForGate(mustJSON(t, cfg))
	popups, allow := g.Popups, g.Allowlist
	if len(popups) != 1 || popups[0].ID != "on" {
		t.Fatalf("只该下发开着的那条，got %+v", popups)
	}
	if len(allow) != 1 || allow[0] != "promo.example.com" {
		t.Fatalf("白名单应当原样下发，got %v", allow)
	}
}

// 只配了弹窗文案时，下发 popup，不下发广告位。
func TestAdsForGateSplitsSections(t *testing.T) {
	cfg := DefaultListingAds()
	cfg.Popup.Title = "稍等"
	g := adsForGate(mustJSON(t, cfg))
	if g.Popup == nil || g.Popup.Title != "稍等" {
		t.Fatalf("应当下发 popup，got %+v", g.Popup)
	}
	if g.Placements != nil {
		t.Fatalf("没配广告位时不该下发 placements，got %+v", g.Placements)
	}
}

// CTA 地址不在白名单里，客户端根本不会画按钮 —— 保存时就要拦下来。
func TestValidateRejectsCtaOutsideAllowlist(t *testing.T) {
	cfg := DefaultListingAds()
	cfg.Popups = []ListingPopup{{
		ID: "p1", Enabled: true, Trigger: "home", Title: "T", Body: "B",
		CtaLabel: "Go", CtaURL: "https://promo.example.com/x",
	}}
	if err := ValidateListingAds(cfg); err == nil {
		t.Fatal("不在白名单里的 CTA 地址应当被拒")
	}
	cfg.WebviewAllowlist = []string{"promo.example.com"}
	if err := ValidateListingAds(cfg); err != nil {
		t.Fatalf("加进白名单后应当通过，got %v", err)
	}
}

// id 重复会让两条弹窗共用一个频次计数器，配出来的上限就不是运营想的那个。
func TestValidateRejectsDuplicatePopupID(t *testing.T) {
	cfg := DefaultListingAds()
	cfg.Popups = []ListingPopup{
		{ID: "same", Enabled: true, Trigger: "home", Title: "T", Body: "B"},
		{ID: "same", Enabled: true, Trigger: "resume", Title: "T", Body: "B"},
	}
	if err := ValidateListingAds(cfg); err == nil {
		t.Fatal("重复的弹窗 id 应当被拒")
	}
}

// 不认识的点位客户端会整条丢掉，保存时就挡住。
func TestValidateRejectsUnknownTrigger(t *testing.T) {
	cfg := DefaultListingAds()
	cfg.Popups = []ListingPopup{{
		ID: "p1", Enabled: true, Trigger: "after_win", Title: "T", Body: "B",
	}}
	if err := ValidateListingAds(cfg); err == nil {
		t.Fatal("after_win 不是本包的点位，应当被拒")
	}
}

// 白名单只填主机名。带上 https:// 或路径是运营最容易犯的错，要当场报出来。
func TestValidateRejectsAllowlistWithScheme(t *testing.T) {
	cfg := DefaultListingAds()
	cfg.WebviewAllowlist = []string{"https://promo.example.com/"}
	if err := ValidateListingAds(cfg); err == nil {
		t.Fatal("带 scheme 的白名单项应当被拒")
	}
}

// 越界的弹窗倒计时要拦住。
func TestValidateRejectsPopupCountdownOutOfRange(t *testing.T) {
	cfg := DefaultListingAds()
	cfg.Popup.CountdownSeconds = 16 // 上限是 15
	if err := ValidateListingAds(cfg); err == nil {
		t.Fatal("越界的弹窗倒计时应当被拒")
	}
}

// 包的类型只认 tool / game，脏值当场报错而不是悄悄按 tool 存下去 ——
// 悄悄收敛的话，运营会以为自己存的是 game，结果激励位一个都配不出来。
func TestValidateRejectsUnknownAppKind(t *testing.T) {
	cfg := DefaultListingAds()
	cfg.AppKind = "casino"
	err := ValidateListingAds(cfg)
	if err == nil {
		t.Fatal("不认识的包类型应当被拒")
	}
	if !strings.Contains(err.Error(), "casino") {
		t.Fatalf("报错应当带上填错的值，got %q", err.Error())
	}
}

// 存进去再读出来必须一模一样，否则运营会看到「保存了但没变」。
func TestParseListingAdsRoundTrip(t *testing.T) {
	in := DefaultListingAds()
	in.AppKind = AppKindGame
	in.AdsEnabled = true
	in.Popup.Body = "正在带你前往"
	in.Placements = []AdPlacement{{
		ID: "rewarded_continue", Enabled: true, Source: AdSourceProvider,
		UnitIDAndroid: "ca-app-pub-1234567890123456/1234567890",
		MaxPerDay:     8,
	}}
	out := ParseListingAds(mustJSON(t, in))
	if out.AppKind != in.AppKind || out.AdsEnabled != in.AdsEnabled {
		t.Fatalf("包类型/总开关不一致: %+v vs %+v", out, in)
	}
	if len(out.Placements) != 1 || out.Placements[0] != in.Placements[0] {
		t.Fatalf("广告位不一致: %+v vs %+v", out.Placements, in.Placements)
	}
	if out.Popup != in.Popup {
		t.Fatalf("弹窗不一致: %+v vs %+v", out.Popup, in.Popup)
	}
}
