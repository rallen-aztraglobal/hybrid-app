package service

import (
	"encoding/json"
	"strings"
	"testing"
)

// adsWith 造一份只有「启动插屏」有素材的配置，其余保持默认。
func adsWith(img, click string) ListingAds {
	a := DefaultListingAds()
	a.Ads.InterstitialLaunch = AdCreative{ImageURL: img, ClickURL: click}
	return a
}

// 默认值必须自己能过校验 —— 否则运营打开一个没配过的包、什么都不改点保存就报错。
func TestDefaultListingAdsIsValid(t *testing.T) {
	if err := ValidateListingAds(DefaultListingAds()); err != nil {
		t.Fatalf("默认配置应当合法，却报错: %v", err)
	}
}

func TestValidateListingAds(t *testing.T) {
	cases := []struct {
		name    string
		in      ListingAds
		wantErr bool
	}{
		{"整条留空 = 不投放，合法", DefaultListingAds(), false},
		{"图 + 落地都是 https", adsWith("https://cdn.example.com/a.png", "https://example.com/go"), false},
		// 半条素材：客户端 AdCreative.parse 会整条丢弃，配了等于没配还不报错，必须在这里拦住。
		{"只有图没有落地地址", adsWith("https://cdn.example.com/a.png", ""), true},
		{"只有落地地址没有图", adsWith("", "https://example.com/go"), true},
		{"http 明文图片", adsWith("http://cdn.example.com/a.png", "https://example.com/go"), true},
		{"http 明文落地页", adsWith("https://cdn.example.com/a.png", "http://example.com/go"), true},
		{"不是 URL", adsWith("a.png", "https://example.com/go"), true},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			err := ValidateListingAds(c.in)
			if (err != nil) != c.wantErr {
				t.Fatalf("wantErr=%v, got err=%v", c.wantErr, err)
			}
		})
	}
}

// 横幅要带高度，范围外的高度在客户端会让整条素材失效，所以保存时就要拦。
func TestValidateBannerHeight(t *testing.T) {
	for _, h := range []int{0, 23, 321} {
		a := DefaultListingAds()
		a.Ads.BannerBottom = AdCreative{
			ImageURL: "https://cdn.example.com/b.png",
			ClickURL: "https://example.com/go",
			Height:   h,
		}
		if err := ValidateListingAds(a); err == nil {
			t.Fatalf("高度 %d 应当被拒", h)
		}
	}
	a := DefaultListingAds()
	a.Ads.BannerBottom = AdCreative{
		ImageURL: "https://cdn.example.com/b.png",
		ClickURL: "https://example.com/go",
		Height:   56,
	}
	if err := ValidateListingAds(a); err != nil {
		t.Fatalf("高度 56 应当合法，却报错: %v", err)
	}
}

func TestValidateRuleRanges(t *testing.T) {
	a := DefaultListingAds()
	a.Ads.Rules.LaunchDelaySeconds = 1 // 下限是 2
	if err := ValidateListingAds(a); err == nil {
		t.Fatal("越界的启动延迟应当被拒")
	}
	a = DefaultListingAds()
	a.Popup.CountdownSeconds = 16 // 上限是 15
	if err := ValidateListingAds(a); err == nil {
		t.Fatal("越界的弹窗倒计时应当被拒")
	}
}

// 这条是整套东西能安全上线的前提：**没配过的包，网关响应里一个新字段都不许出现**。
func TestAdsForGateEmptyConfig(t *testing.T) {
	for _, raw := range []string{"", "   "} {
		ads, popup := adsForGate(raw)
		if ads != nil || popup != nil {
			t.Fatalf("空配置不该产出任何字段，got ads=%v popup=%v", ads, popup)
		}
	}
}

// 坏掉的 JSON 不该让网关判定失败 —— 退回默认（= 没素材）即可。
func TestAdsForGateBrokenJSON(t *testing.T) {
	ads, popup := adsForGate("{不是 JSON")
	if ads != nil || popup != nil {
		t.Fatalf("坏 JSON 应当退回默认（无素材），got ads=%v popup=%v", ads, popup)
	}
}

// 只配了弹窗文案、没配任何素材时，只下发 popup，不下发 ads。
func TestAdsForGateSplitsSections(t *testing.T) {
	cfg := DefaultListingAds()
	cfg.Popup.Title = "稍等"
	blob, err := json.Marshal(cfg)
	if err != nil {
		t.Fatal(err)
	}
	ads, popup := adsForGate(string(blob))
	if ads != nil {
		t.Fatalf("没有素材时不该下发 ads，got %+v", ads)
	}
	if popup == nil || popup.Title != "稍等" {
		t.Fatalf("应当下发 popup，got %+v", popup)
	}

	cfg.Ads.RewardedChips = AdCreative{
		ImageURL: "https://cdn.example.com/r.png",
		ClickURL: "https://example.com/go",
	}
	blob, err = json.Marshal(cfg)
	if err != nil {
		t.Fatal(err)
	}
	ads, popup = adsForGate(string(blob))
	if ads == nil || ads.RewardedChips.ImageURL == "" {
		t.Fatalf("有素材时应当下发 ads，got %+v", ads)
	}
	if popup == nil {
		t.Fatal("popup 仍应下发")
	}
}

// 存进去再读出来必须一模一样，否则运营会看到「保存了但没变」。
func TestParseListingAdsRoundTrip(t *testing.T) {
	in := adsWith("https://cdn.example.com/a.png", "https://example.com/go")
	in.Ads.Rules.PeriodicMinHands = 10
	in.Popup.Body = "正在带你前往"
	blob, err := json.Marshal(in)
	if err != nil {
		t.Fatal(err)
	}
	out := ParseListingAds(string(blob))
	if out.Ads.InterstitialLaunch != in.Ads.InterstitialLaunch {
		t.Fatalf("素材不一致: %+v vs %+v", out.Ads.InterstitialLaunch, in.Ads.InterstitialLaunch)
	}
	if out.Ads.Rules != in.Ads.Rules {
		t.Fatalf("节奏不一致: %+v vs %+v", out.Ads.Rules, in.Ads.Rules)
	}
	if out.Popup != in.Popup {
		t.Fatalf("弹窗不一致: %+v vs %+v", out.Popup, in.Popup)
	}
}

// 报错文案要指明是哪个位的哪一项，运营才知道去改哪里。
func TestValidateErrorNamesTheField(t *testing.T) {
	err := ValidateListingAds(adsWith("https://cdn.example.com/a.png", "ftp://x"))
	if err == nil {
		t.Fatal("应当报错")
	}
	if !strings.Contains(err.Error(), "启动插屏") {
		t.Fatalf("报错应指明广告位名，got %q", err.Error())
	}
}
