package service

import (
	"context"
	"testing"

	"github.com/hybrid-app/server/internal/auth"
)

// TestNormalizeAdjustDefaultTracker 验证默认 tracker 的规范化：trim、粘贴整条链接时提取 token、格式校验。
func TestNormalizeAdjustDefaultTracker(t *testing.T) {
	ok := map[string]string{
		"":                                  "",
		"   ":                               "",
		"abc123":                            "abc123",
		"  1a2b3c4 ":                        "1a2b3c4",
		"https://app.adjust.com/abc123":     "abc123",
		"https://app.adjust.com/abc123?c=x": "abc123",
		"https://app.adjust.com/abc123/":    "abc123",
		"https://view.adjust.com/impression/abc1234":                 "abc1234",
		"https://bingoplus.go.link?adj_t=xyz789":                     "xyz789",
		"https://bingoplus.go.link/home?adj_t=xyz789&adj_campaign=a": "xyz789",
		"https://xyz.adj.st/welcome?adjust_t=abc1234":                "abc1234",
	}
	for in, want := range ok {
		got, err := normalizeAdjustDefaultTracker(in)
		if err != nil {
			t.Errorf("normalizeAdjustDefaultTracker(%q) 不应报错: %v", in, err)
			continue
		}
		if got != want {
			t.Errorf("normalizeAdjustDefaultTracker(%q) = %q，期望 %q", in, got, want)
		}
	}
	bad := []string{
		"abc", "abc 123", "abc-123", "传音tracker", "abcdefghijklm",
		"https://app.adjust.com/",
		// 链接里没有 tracker：不能把路径里的普通单词当 tracker 存进去。
		"https://bingoplus.go.link/welcome",
		"https://bingoplus.go.link?adj_campaign=a",
		"https://example.com/promotion",
	}
	for _, in := range bad {
		if _, err := normalizeAdjustDefaultTracker(in); err == nil {
			t.Errorf("normalizeAdjustDefaultTracker(%q) 应报错", in)
		}
	}
}

// TestAdjustDefaultTrackerOnlyForTranssionStore 验证不显式配置开关时，默认 tracker 只允许出现在
// 传音商店（tr）渠道（其它商店默认不开传音归因）：新建 / 修改两条路径都拦；空串对任何渠道都合法（ADR-0022）。
func TestAdjustDefaultTrackerOnlyForTranssionStore(t *testing.T) {
	svc, _ := newTestService(t)
	ctx := context.Background()

	tr, err := svc.CreateStore(ctx, CreateStoreInput{Code: "tr", Name: "传音"})
	if err != nil {
		t.Fatalf("创建传音商店失败: %v", err)
	}
	hw, err := svc.CreateStore(ctx, CreateStoreInput{Code: "hw", Name: "华为"})
	if err != nil {
		t.Fatalf("创建华为商店失败: %v", err)
	}

	// 传音渠道：可填，粘贴链接会被规范化成 token。
	trCh, err := svc.CreateChannel(ctx, CreateChannelInput{
		BrandCode: "bp", FlavorName: "bp501_tr", PalCode: "P1", AppName: "B", StoreID: &tr.ID,
		AdjustDefaultTracker: "https://app.adjust.com/abc123?campaign=x",
	})
	if err != nil {
		t.Fatalf("传音渠道带默认 tracker 应能创建: %v", err)
	}
	if trCh.AdjustDefaultTracker != "abc123" {
		t.Errorf("默认 tracker 应规范化为 abc123，实际 %q", trCh.AdjustDefaultTracker)
	}

	// 非传音商店 / 未选商店：非空一律 400。
	if _, err := svc.CreateChannel(ctx, CreateChannelInput{
		BrandCode: "bp", FlavorName: "bp502_hw", PalCode: "P2", AppName: "B", StoreID: &hw.ID,
		AdjustDefaultTracker: "abc123",
	}); err == nil {
		t.Error("华为商店渠道填默认 tracker 应被拒")
	}
	if _, err := svc.CreateChannel(ctx, CreateChannelInput{
		BrandCode: "bp", FlavorName: "bp503", PalCode: "P3", AppName: "B",
		AdjustDefaultTracker: "abc123",
	}); err == nil {
		t.Error("未选商店的渠道填默认 tracker 应被拒")
	}

	// 修改：传音渠道可改、可清空。
	updated, err := svc.UpdateChannel(ctx, trCh.ID, UpdateChannelInput{AdjustDefaultTracker: strPtr("def456")})
	if err != nil {
		t.Fatalf("传音渠道改默认 tracker 失败: %v", err)
	}
	if updated.AdjustDefaultTracker != "def456" {
		t.Fatalf("默认 tracker 应为 def456，实际 %q", updated.AdjustDefaultTracker)
	}
	// 未传 = 不改动。
	updated, err = svc.UpdateChannel(ctx, trCh.ID, UpdateChannelInput{AppName: strPtr("B2")})
	if err != nil {
		t.Fatalf("改应用名失败: %v", err)
	}
	if updated.AdjustDefaultTracker != "def456" {
		t.Fatalf("未传默认 tracker 时应保持原值，实际 %q", updated.AdjustDefaultTracker)
	}
	updated, err = svc.UpdateChannel(ctx, trCh.ID, UpdateChannelInput{AdjustDefaultTracker: strPtr("")})
	if err != nil {
		t.Fatalf("传音渠道清空默认 tracker 失败: %v", err)
	}
	if updated.AdjustDefaultTracker != "" {
		t.Fatalf("清空后应为空串，实际 %q", updated.AdjustDefaultTracker)
	}

	// 修改：非传音渠道填非空被拒，清空（空串）放行。
	hwCh, err := svc.CreateChannel(ctx, CreateChannelInput{
		BrandCode: "bp", FlavorName: "bp504_hw", PalCode: "P4", AppName: "B", StoreID: &hw.ID,
	})
	if err != nil {
		t.Fatalf("创建华为渠道失败: %v", err)
	}
	if _, err := svc.UpdateChannel(ctx, hwCh.ID, UpdateChannelInput{AdjustDefaultTracker: strPtr("abc123")}); err == nil {
		t.Error("华为渠道改填默认 tracker 应被拒")
	}
	if _, err := svc.UpdateChannel(ctx, hwCh.ID, UpdateChannelInput{AdjustDefaultTracker: strPtr("")}); err != nil {
		t.Errorf("非传音渠道传空串应放行: %v", err)
	}
}

// TestBuildManifestTranssionMarkers 验证不显式配置开关时，manifest 只给传音商店渠道带出传音归因标记：
// 传音渠道带 afPreinstallName=shalltry_int + 默认 tracker；其它渠道两项恒为空，
// 即使库里残留了 tracker 值（绕过 service 校验直接写库）也不下发。
func TestBuildManifestTranssionMarkers(t *testing.T) {
	svc, r := newTestService(t)
	ctx := context.Background()

	tr, err := svc.CreateStore(ctx, CreateStoreInput{Code: "tr", Name: "传音"})
	if err != nil {
		t.Fatalf("创建传音商店失败: %v", err)
	}
	if _, err := svc.CreateChannel(ctx, CreateChannelInput{
		BrandCode: "bp", FlavorName: "bp601_tr", PalCode: "P1", AppName: "B", StoreID: &tr.ID,
		AdjustAppToken: "abcdefghijkl", AdjustDefaultTracker: "abc123",
	}); err != nil {
		t.Fatalf("创建传音渠道失败: %v", err)
	}
	// 传音渠道未填 tracker：仍带 AF 预装名（AF 标记与 Adjust 是否绑定无关）。
	if _, err := svc.CreateChannel(ctx, CreateChannelInput{
		BrandCode: "bp", FlavorName: "bp602_tr", PalCode: "P2", AppName: "B", StoreID: &tr.ID,
	}); err != nil {
		t.Fatalf("创建传音渠道 2 失败: %v", err)
	}
	plain, err := svc.CreateChannel(ctx, CreateChannelInput{
		BrandCode: "bp", FlavorName: "bp603", PalCode: "P3", AppName: "B",
	})
	if err != nil {
		t.Fatalf("创建普通渠道失败: %v", err)
	}
	// 模拟脏数据：直接写库给普通渠道塞一个 tracker。
	plain.AdjustDefaultTracker = "zzz999"
	if err := r.UpdateChannel(ctx, plain); err != nil {
		t.Fatalf("直写库失败: %v", err)
	}

	// 传音渠道库里是非法值（带引号）：不下发 tracker，AF 预装名照常带。
	dirty, err := svc.CreateChannel(ctx, CreateChannelInput{
		BrandCode: "bp", FlavorName: "bp604_tr", PalCode: "P4", AppName: "B", StoreID: &tr.ID,
	})
	if err != nil {
		t.Fatalf("创建传音渠道 4 失败: %v", err)
	}
	dirty.AdjustDefaultTracker = `ab"c123`
	if err := r.UpdateChannel(ctx, dirty); err != nil {
		t.Fatalf("直写库失败: %v", err)
	}

	m, err := svc.BuildManifestForBrand(ctx, auth.FullScope(), "bp")
	if err != nil {
		t.Fatalf("manifest 失败: %v", err)
	}
	got := map[string]ManifestChannel{}
	for _, mc := range m.Channels {
		got[mc.FlavorName] = mc
	}
	if c := got["bp601_tr"]; c.AfPreinstallName != "shalltry_int" || c.AdjustDefaultTracker != "abc123" {
		t.Errorf("bp601_tr 应带 shalltry_int + abc123，实际 %q / %q", c.AfPreinstallName, c.AdjustDefaultTracker)
	}
	if c := got["bp602_tr"]; c.AfPreinstallName != "shalltry_int" || c.AdjustDefaultTracker != "" {
		t.Errorf("bp602_tr 应只带 shalltry_int，实际 %q / %q", c.AfPreinstallName, c.AdjustDefaultTracker)
	}
	c, ok := got["bp603"]
	if !ok {
		t.Fatal("bp603 应在 manifest 中")
	}
	if c.AfPreinstallName != "" || c.AdjustDefaultTracker != "" {
		t.Errorf("非传音渠道不得带传音标记，实际 %q / %q", c.AfPreinstallName, c.AdjustDefaultTracker)
	}
	if c := got["bp604_tr"]; c.AfPreinstallName != "shalltry_int" || c.AdjustDefaultTracker != "" {
		t.Errorf("bp604_tr 的非法 tracker 不应下发，实际 %q / %q", c.AfPreinstallName, c.AdjustDefaultTracker)
	}
}

// TestTranssionAttributionSwitch 验证渠道级「传音归因」开关（ADR-0022 修订）：
// 未显式配置时跟随商店（传音开、其它关）；非传音商店的包可手动打开，传音商店的包可手动关闭；
// 非空 tracker 只能出现在开了开关的渠道，关开关时须一并清空；manifest 按最终开关下发两项标记。
func TestTranssionAttributionSwitch(t *testing.T) {
	svc, _ := newTestService(t)
	ctx := context.Background()

	tr, err := svc.CreateStore(ctx, CreateStoreInput{Code: "tr", Name: "传音"})
	if err != nil {
		t.Fatalf("创建传音商店失败: %v", err)
	}
	hw, err := svc.CreateStore(ctx, CreateStoreInput{Code: "hw", Name: "华为"})
	if err != nil {
		t.Fatalf("创建华为商店失败: %v", err)
	}

	// 非传音商店 + 手动打开：可以带 tracker。
	hwOn, err := svc.CreateChannel(ctx, CreateChannelInput{
		BrandCode: "bp", FlavorName: "bp701_hw", PalCode: "P1", AppName: "B", StoreID: &hw.ID,
		TranssionAttribution: boolPtr(true), AdjustDefaultTracker: "abc123",
	})
	if err != nil {
		t.Fatalf("华为渠道手动打开传音归因应能创建: %v", err)
	}
	if hwOn.TranssionAttribution == nil || !*hwOn.TranssionAttribution {
		t.Fatalf("显式打开应存为 true，实际 %v", hwOn.TranssionAttribution)
	}

	// 未选商店 + 手动打开、不填 tracker：只带 AF 预装名。
	if _, err := svc.CreateChannel(ctx, CreateChannelInput{
		BrandCode: "bp", FlavorName: "bp702", PalCode: "P2", AppName: "B",
		TranssionAttribution: boolPtr(true),
	}); err != nil {
		t.Fatalf("未选商店的渠道手动打开传音归因应能创建: %v", err)
	}

	// 传音商店 + 手动关闭：不能再带 tracker；不带则可以创建。
	if _, err := svc.CreateChannel(ctx, CreateChannelInput{
		BrandCode: "bp", FlavorName: "bp703_tr", PalCode: "P3", AppName: "B", StoreID: &tr.ID,
		TranssionAttribution: boolPtr(false), AdjustDefaultTracker: "abc123",
	}); err == nil {
		t.Error("传音渠道关闭传音归因还带 tracker 应被拒")
	}
	if _, err := svc.CreateChannel(ctx, CreateChannelInput{
		BrandCode: "bp", FlavorName: "bp703_tr", PalCode: "P3", AppName: "B", StoreID: &tr.ID,
		TranssionAttribution: boolPtr(false),
	}); err != nil {
		t.Fatalf("传音渠道关闭传音归因应能创建: %v", err)
	}

	// 传音商店 + 不传开关：存 NULL（跟随默认 = 开），可带 tracker。
	trDefault, err := svc.CreateChannel(ctx, CreateChannelInput{
		BrandCode: "bp", FlavorName: "bp704_tr", PalCode: "P4", AppName: "B", StoreID: &tr.ID,
		AdjustDefaultTracker: "def456",
	})
	if err != nil {
		t.Fatalf("传音渠道默认开启应能带 tracker: %v", err)
	}
	if trDefault.TranssionAttribution != nil {
		t.Fatalf("未传开关应存 NULL（跟随默认），实际 %v", *trDefault.TranssionAttribution)
	}

	// 修改：关开关但不清 tracker → 400；一并清空 → 放行。
	if _, err := svc.UpdateChannel(ctx, trDefault.ID, UpdateChannelInput{TranssionAttribution: boolPtr(false)}); err == nil {
		t.Error("关闭传音归因却保留 tracker 应被拒")
	}
	updated, err := svc.UpdateChannel(ctx, trDefault.ID, UpdateChannelInput{
		TranssionAttribution: boolPtr(false), AdjustDefaultTracker: strPtr(""),
	})
	if err != nil {
		t.Fatalf("关闭传音归因并清空 tracker 应放行: %v", err)
	}
	if updated.TranssionAttribution == nil || *updated.TranssionAttribution || updated.AdjustDefaultTracker != "" {
		t.Fatalf("应为显式 false + 空 tracker，实际 %v / %q", updated.TranssionAttribution, updated.AdjustDefaultTracker)
	}

	// 修改：非传音渠道打开开关并填 tracker（同一次请求）→ 放行；未传开关的无关修改不动它。
	hwLater, err := svc.CreateChannel(ctx, CreateChannelInput{
		BrandCode: "bp", FlavorName: "bp705_hw", PalCode: "P5", AppName: "B", StoreID: &hw.ID,
	})
	if err != nil {
		t.Fatalf("创建华为渠道失败: %v", err)
	}
	if _, err := svc.UpdateChannel(ctx, hwLater.ID, UpdateChannelInput{
		TranssionAttribution: boolPtr(true), AdjustDefaultTracker: strPtr("ghi789"),
	}); err != nil {
		t.Fatalf("华为渠道打开传音归因并填 tracker 应放行: %v", err)
	}
	updated, err = svc.UpdateChannel(ctx, hwLater.ID, UpdateChannelInput{AppName: strPtr("B2")})
	if err != nil {
		t.Fatalf("改应用名失败: %v", err)
	}
	if updated.TranssionAttribution == nil || !*updated.TranssionAttribution || updated.AdjustDefaultTracker != "ghi789" {
		t.Fatalf("未传开关时应保持原值，实际 %v / %q", updated.TranssionAttribution, updated.AdjustDefaultTracker)
	}

	m, err := svc.BuildManifestForBrand(ctx, auth.FullScope(), "bp")
	if err != nil {
		t.Fatalf("manifest 失败: %v", err)
	}
	got := map[string]ManifestChannel{}
	for _, mc := range m.Channels {
		got[mc.FlavorName] = mc
	}
	want := map[string][2]string{ // flavor → {afPreinstallName, adjustDefaultTracker}
		"bp701_hw": {"shalltry_int", "abc123"},
		"bp702":    {"shalltry_int", ""},
		"bp703_tr": {"", ""},
		"bp704_tr": {"", ""},
		"bp705_hw": {"shalltry_int", "ghi789"},
	}
	for flavor, w := range want {
		c, ok := got[flavor]
		if !ok {
			t.Errorf("%s 应在 manifest 中", flavor)
			continue
		}
		if c.AfPreinstallName != w[0] || c.AdjustDefaultTracker != w[1] {
			t.Errorf("%s 应下发 %q / %q，实际 %q / %q", flavor, w[0], w[1], c.AfPreinstallName, c.AdjustDefaultTracker)
		}
	}
}
