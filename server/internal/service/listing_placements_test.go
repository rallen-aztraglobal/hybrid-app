package service

import (
	"encoding/json"
	"strings"
	"testing"
)

func adsWithPlacements(enabled bool, allow []string, ps ...AdPlacement) ListingAds {
	cfg := DefaultListingAds()
	cfg.AdsEnabled = enabled
	cfg.WebviewAllowlist = allow
	cfg.Placements = ps
	return cfg
}

// gameAdsWith 同上，但包类型是游戏 —— 激励位只有游戏类能配。
func gameAdsWith(allow []string, ps ...AdPlacement) ListingAds {
	cfg := adsWithPlacements(true, allow, ps...)
	cfg.AppKind = AppKindGame
	return cfg
}

func mustJSON(t *testing.T, v any) string {
	t.Helper()
	b, err := json.Marshal(v)
	if err != nil {
		t.Fatal(err)
	}
	return string(b)
}

// TestPlacementFormatBackfilled format 由服务端按 id 回填，Console 不填也改不了 ——
// 省得每个包各自维护一份 id→素材类型的映射、各自写错一次。
func TestPlacementFormatBackfilled(t *testing.T) {
	cfg := gameAdsWith(nil,
		AdPlacement{ID: "home_banner", Enabled: true, Source: AdSourceProvider},
		AdPlacement{ID: "interstitial_exit", Enabled: true, Source: AdSourceProvider},
		AdPlacement{ID: "rewarded_continue", Enabled: true, Source: AdSourceProvider},
	)
	g := adsForGate(mustJSON(t, cfg))
	want := map[string]string{
		"home_banner":       "banner",
		"interstitial_exit": "interstitial",
		"rewarded_continue": "rewarded",
	}
	if len(g.Placements) != 3 {
		t.Fatalf("应当下发 3 个位，got %d", len(g.Placements))
	}
	for _, p := range g.Placements {
		if p.Format != want[p.ID] {
			t.Errorf("%s 的 format 应为 %q，实际 %q", p.ID, want[p.ID], p.Format)
		}
	}
}

// TestPlacementsHeldByMasterSwitch 总开关关着时一条都不下发。
// 这是「一键停投」的实现方式，比逐个关位置可靠。
func TestPlacementsHeldByMasterSwitch(t *testing.T) {
	cfg := adsWithPlacements(false, nil,
		AdPlacement{ID: "home_banner", Enabled: true, Source: AdSourceProvider},
	)
	g := adsForGate(mustJSON(t, cfg))
	if g.Placements != nil {
		t.Errorf("总开关关着不该下发任何位，got %+v", g.Placements)
	}
	if g.AdsEnabled {
		t.Error("AdsEnabled 应为 false")
	}
}

// TestDisabledPlacementNotSent 单个关掉的位也不下发。
func TestDisabledPlacementNotSent(t *testing.T) {
	cfg := adsWithPlacements(true, nil,
		AdPlacement{ID: "home_banner", Enabled: true, Source: AdSourceProvider},
		AdPlacement{ID: "interstitial_exit", Enabled: false, Source: AdSourceProvider},
	)
	g := adsForGate(mustJSON(t, cfg))
	if len(g.Placements) != 1 || g.Placements[0].ID != "home_banner" {
		t.Fatalf("只该下发开着的那个，got %+v", g.Placements)
	}
}

// TestEmptyUnitIDAllowed 广告位 id 留空是合法的 —— 客户端会回落到测试 id。
// 真 id 还没拿到时整套也要能跑，否则这个功能得等 AdMob 开户才能验。
func TestEmptyUnitIDAllowed(t *testing.T) {
	cfg := adsWithPlacements(true, nil,
		AdPlacement{ID: "home_banner", Enabled: true, Source: AdSourceProvider},
	)
	if err := ValidateListingAds(cfg); err != nil {
		t.Fatalf("留空的广告位 id 应当允许，got %v", err)
	}
}

// TestMalformedUnitIDRejected 填了就得填对。写错一位在后台当场看出来，
// 比装到手机上发现不出广告强。
func TestMalformedUnitIDRejected(t *testing.T) {
	cfg := adsWithPlacements(true, nil,
		AdPlacement{ID: "home_banner", Enabled: true, Source: AdSourceProvider, UnitIDAndroid: "ca-app-pub-123/456"},
	)
	err := ValidateListingAds(cfg)
	if err == nil || !strings.Contains(err.Error(), "格式不对") {
		t.Fatalf("格式不对的广告位 id 应被拒，got %v", err)
	}
}

// TestUnknownPlacementIDRejected 位置 id 必须在白名单里 ——
// 打错一个字客户端会静默忽略，运营只会看到「配了但不出广告」。
func TestUnknownPlacementIDRejected(t *testing.T) {
	cfg := adsWithPlacements(true, nil,
		AdPlacement{ID: "interstitial_game_exit", Enabled: true, Source: AdSourceProvider},
	)
	if err := ValidateListingAds(cfg); err == nil {
		t.Fatal("不认识的位置 id 应被拒")
	}
}

// TestDuplicatePlacementRejected 频控按 id 记，重复会互相挤掉。
func TestDuplicatePlacementRejected(t *testing.T) {
	cfg := adsWithPlacements(true, nil,
		AdPlacement{ID: "home_banner", Enabled: true, Source: AdSourceProvider},
		AdPlacement{ID: "home_banner", Enabled: false, Source: AdSourceProvider},
	)
	if err := ValidateListingAds(cfg); err == nil {
		t.Fatal("重复的位置 id 应被拒")
	}
}

// TestCustomPlacementNeedsContent 选了自有素材就得有内容。
func TestCustomPlacementNeedsContent(t *testing.T) {
	cfg := adsWithPlacements(true, nil,
		AdPlacement{ID: "interstitial_exit", Enabled: true, Source: AdSourceCustom},
	)
	if err := ValidateListingAds(cfg); err == nil {
		t.Fatal("自有素材位没填内容应被拒")
	}

	cfg.Placements[0].Custom = &AdCustomCreative{Title: "T"}
	if err := ValidateListingAds(cfg); err == nil {
		t.Fatal("只填标题没填正文应被拒")
	}
}

// TestCustomCtaMustBeAllowlisted 与弹窗同口径：落地地址的 host 不在白名单，
// 客户端根本不画按钮。在后台拦下来，否则运营配完看不见按钮还以为客户端坏了。
func TestCustomCtaMustBeAllowlisted(t *testing.T) {
	custom := &AdCustomCreative{
		Title: "T", Body: "B",
		CtaLabel: "Go", CtaURL: "https://promo.example.com/x",
	}
	cfg := adsWithPlacements(true, nil,
		AdPlacement{ID: "interstitial_exit", Enabled: true, Source: AdSourceCustom, Custom: custom},
	)
	err := ValidateListingAds(cfg)
	if err == nil || !strings.Contains(err.Error(), "白名单") {
		t.Fatalf("白名单外的落地地址应被拒，got %v", err)
	}

	cfg.WebviewAllowlist = []string{"promo.example.com"}
	if err := ValidateListingAds(cfg); err != nil {
		t.Fatalf("加进白名单后应当通过，got %v", err)
	}
}

// TestCustomCtaMustBeHTTPS http 会被客户端拒掉，在这里就挡住。
func TestCustomCtaMustBeHTTPS(t *testing.T) {
	cfg := adsWithPlacements(true, []string{"promo.example.com"},
		AdPlacement{ID: "interstitial_exit", Enabled: true, Source: AdSourceCustom,
			Custom: &AdCustomCreative{Title: "T", Body: "B", CtaURL: "http://promo.example.com/x"}},
	)
	if err := ValidateListingAds(cfg); err == nil {
		t.Fatal("http 落地地址应被拒")
	}
}

// TestUnknownSourceRejected source 只认两种。
func TestUnknownSourceRejected(t *testing.T) {
	cfg := adsWithPlacements(true, nil,
		AdPlacement{ID: "home_banner", Enabled: true, Source: "applovin"},
	)
	if err := ValidateListingAds(cfg); err == nil {
		t.Fatal("不认识的 source 应被拒")
	}
}

// TestPlacementCapsRange 频控越界要拦。
func TestPlacementCapsRange(t *testing.T) {
	for _, bad := range []AdPlacement{
		{ID: "interstitial_periodic", Enabled: true, Source: AdSourceProvider, EveryNActions: 101},
		{ID: "interstitial_periodic", Enabled: true, Source: AdSourceProvider, MinSecondsBetween: -1},
		{ID: "interstitial_periodic", Enabled: true, Source: AdSourceProvider, MaxPerDay: 101},
	} {
		if err := ValidateListingAds(adsWithPlacements(true, nil, bad)); err == nil {
			t.Errorf("越界的频控应被拒：%+v", bad)
		}
	}
}

// TestPlacementsClonedNotAliased 下发的 Custom 必须是副本 ——
// 直接把内部指针递出去，调用方改一下就把缓存的配置也改了。
func TestPlacementsClonedNotAliased(t *testing.T) {
	cfg := adsWithPlacements(true, []string{"promo.example.com"},
		AdPlacement{ID: "interstitial_exit", Enabled: true, Source: AdSourceCustom,
			Custom: &AdCustomCreative{Title: "原标题", Body: "B"}},
	)
	raw := mustJSON(t, cfg)
	a := adsForGate(raw)
	b := adsForGate(raw)
	a.Placements[0].Custom.Title = "改过了"
	if b.Placements[0].Custom.Title != "原标题" {
		t.Error("两次下发的 Custom 不该共享同一个指针")
	}
}

// TestBSideDropsProviderPlacements 判 B 时广告网络（AdMob）的位一条不下发，
// 自有素材位保留。A 面和 B 面的变现路径互斥，理由见 placementsForBSide。
func TestBSideDropsProviderPlacements(t *testing.T) {
	cfg := adsWithPlacements(true, []string{"example.com"},
		AdPlacement{ID: "home_banner", Enabled: true, Source: AdSourceProvider,
			UnitIDAndroid: "ca-app-pub-3940256099942544/6300978111"},
		AdPlacement{ID: "interstitial_exit", Enabled: true, Source: AdSourceCustom,
			Custom: &AdCustomCreative{Title: "t", ImageURL: "https://example.com/a.png",
				CtaLabel: "Go", CtaURL: "https://example.com/go"}},
	)
	g := adsForGate(mustJSON(t, cfg)).bSide()
	if len(g.Placements) != 1 {
		t.Fatalf("判 B 应只剩 1 个位，got %+v", g.Placements)
	}
	if g.Placements[0].ID != "interstitial_exit" {
		t.Errorf("留下的应是自有素材位，got %q", g.Placements[0].ID)
	}
	if !g.AdsEnabled {
		t.Error("还有自有素材位时总开关应保持 true")
	}
}

// TestBSideAllProviderTurnsSwitchOff 全是广告网络的位时，剔完一条不剩，
// 总开关一并置 false —— 不留「开着但一条都没有」的状态。
func TestBSideAllProviderTurnsSwitchOff(t *testing.T) {
	cfg := gameAdsWith(nil,
		AdPlacement{ID: "home_banner", Enabled: true, Source: AdSourceProvider,
			UnitIDAndroid: "ca-app-pub-3940256099942544/6300978111"},
		AdPlacement{ID: "rewarded_continue", Enabled: true, Source: AdSourceProvider,
			UnitIDAndroid: "ca-app-pub-3940256099942544/5224354917"},
	)
	g := adsForGate(mustJSON(t, cfg)).bSide()
	if g.Placements != nil {
		t.Errorf("判 B 不该剩下任何广告网络的位，got %+v", g.Placements)
	}
	if g.AdsEnabled {
		t.Error("一条不剩时 AdsEnabled 应为 false")
	}
}

// TestBSideKeepsPopupsAndAllowlist 过滤的是广告来源，不碰弹窗和白名单 ——
// 判 B 的跳转卡片正是靠这两样工作的，顺手砍掉就没入口了。
func TestBSideKeepsPopupsAndAllowlist(t *testing.T) {
	cfg := adsWithPlacements(true, []string{"example.com"},
		AdPlacement{ID: "home_banner", Enabled: true, Source: AdSourceProvider,
			UnitIDAndroid: "ca-app-pub-3940256099942544/6300978111"},
	)
	cfg.Popup = BPopup{Title: "欢迎", Body: "点这里"}
	before := adsForGate(mustJSON(t, cfg))
	g := before.bSide()
	if g.Popup == nil || g.Popup.Title != "欢迎" {
		t.Errorf("跳转卡片不该被动，got %+v", g.Popup)
	}
	if len(g.Allowlist) != 1 || g.Allowlist[0] != "example.com" {
		t.Errorf("白名单不该被动，got %+v", g.Allowlist)
	}
	// 原来那份不受影响：bSide 是值接收者，调用方的 A 面配置还要用。
	if len(before.Placements) != 1 {
		t.Errorf("bSide 不该改坏调用方手上的 A 面配置，got %+v", before.Placements)
	}
}

// TestRewardedRejectedForToolApps 激励位只有游戏类的包能配。
//
// 工具包没有可发的奖励（没有金币、没有关卡），配了之后用户看完广告什么都拿不到。
// 那种「配了但不生效」的位是最难查的一类线上问题，在保存这一步就拦掉。
func TestRewardedRejectedForToolApps(t *testing.T) {
	for _, id := range []string{"rewarded_continue"} {
		cfg := adsWithPlacements(true, nil,
			AdPlacement{ID: id, Enabled: true, Source: AdSourceProvider},
		)
		err := ValidateListingAds(cfg)
		if err == nil || !strings.Contains(err.Error(), "游戏") {
			t.Errorf("工具包配 %s 应被拒，got %v", id, err)
		}
		if err := ValidateListingAds(gameAdsWith(nil, cfg.Placements[0])); err != nil {
			t.Errorf("游戏包配 %s 应当允许，got %v", id, err)
		}
	}
}

// TestRewardedDroppedWhenKindDowngraded 包从 game 改回 tool 时，库里残留的
// 激励位不能继续下发 —— 客户端那边已经没有发奖励的地方了。
func TestRewardedDroppedWhenKindDowngraded(t *testing.T) {
	cfg := gameAdsWith(nil,
		AdPlacement{ID: "home_banner", Enabled: true, Source: AdSourceProvider},
		AdPlacement{ID: "rewarded_continue", Enabled: true, Source: AdSourceProvider},
	)
	if n := len(adsForGate(mustJSON(t, cfg)).Placements); n != 2 {
		t.Fatalf("游戏包应当下发 2 个位，got %d", n)
	}
	cfg.AppKind = AppKindTool
	g := adsForGate(mustJSON(t, cfg))
	if len(g.Placements) != 1 || g.Placements[0].ID != "home_banner" {
		t.Fatalf("改回工具包后激励位不该下发，got %+v", g.Placements)
	}
}

// TestDuplicateUnitIDRejected 两个位填同一个 AdMob 广告位 id 会互相抢 ——
// 客户端的预加载缓存是按 unit id 存的，一个位放出来，另一个就说「没备好」。
func TestDuplicateUnitIDRejected(t *testing.T) {
	const unit = "ca-app-pub-1234567890123456/1234567890"
	cfg := adsWithPlacements(true, nil,
		AdPlacement{ID: "interstitial_periodic", Enabled: true, Source: AdSourceProvider, UnitIDAndroid: unit},
		AdPlacement{ID: "interstitial_exit", Enabled: true, Source: AdSourceProvider, UnitIDAndroid: unit},
	)
	err := ValidateListingAds(cfg)
	if err == nil || !strings.Contains(err.Error(), "互相抢") {
		t.Fatalf("两个位共用同一个广告位 id 应被拒，got %v", err)
	}

	// Android 和 iOS 填同一个值是另一回事：那是两个平台各自的 id 恰好同名，
	// 同一台设备上只会用到其中一个，不存在互相抢。
	cfg.Placements = cfg.Placements[:1]
	cfg.Placements[0].UnitIDIos = unit
	if err := ValidateListingAds(cfg); err != nil {
		t.Fatalf("同一个位的两个平台填同值应当允许，got %v", err)
	}
}

// TestCustomBannerNeedsImage 横幅位没地方放标题正文，但必须有图 ——
// 没有图的自有横幅就是个空白条，占着位置什么都不显示。
func TestCustomBannerNeedsImage(t *testing.T) {
	cfg := adsWithPlacements(true, nil,
		AdPlacement{ID: "home_banner", Enabled: true, Source: AdSourceCustom,
			Custom: &AdCustomCreative{Title: "T", Body: "B"}},
	)
	if err := ValidateListingAds(cfg); err == nil {
		t.Fatal("自有横幅没填图片应被拒")
	}

	// 有图就行，标题正文可以空 —— 横幅上根本画不下。
	cfg.Placements[0].Custom = &AdCustomCreative{ImageURL: "https://cdn.example.com/b.png"}
	if err := ValidateListingAds(cfg); err != nil {
		t.Fatalf("只有图的自有横幅应当合法，got %v", err)
	}
}

// TestCustomBannerHeightRange 高度越界会把界面挤没，或者等于没有。
func TestCustomBannerHeightRange(t *testing.T) {
	mk := func(h int) ListingAds {
		return adsWithPlacements(true, nil,
			AdPlacement{ID: "home_banner", Enabled: true, Source: AdSourceCustom,
				Custom: &AdCustomCreative{ImageURL: "https://cdn.example.com/b.png", BannerHeight: h}},
		)
	}
	for _, h := range []int{23, 321, -1} {
		if err := ValidateListingAds(mk(h)); err == nil {
			t.Errorf("高度 %d 应被拒", h)
		}
	}
	// 0 = 用客户端默认，合法。
	for _, h := range []int{0, 24, 50, 320} {
		if err := ValidateListingAds(mk(h)); err != nil {
			t.Errorf("高度 %d 应当合法，got %v", h, err)
		}
	}
}
