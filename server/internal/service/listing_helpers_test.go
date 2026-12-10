package service

import (
	"net"
	"strings"
	"testing"

	"github.com/hybrid-app/server/internal/model"
)

func TestNormalizeListingExtraQuery(t *testing.T) {
	ok := []struct{ in, want string }{
		{"", ""},
		{"   ", ""},
		{"?", ""},
		{"?channel=fb&lang=en", "channel=fb&lang=en"},
		{"channel=fb&lang=en", "channel=fb&lang=en"},
		{"  ?&a=1&&b=2&  ", "a=1&b=2"},
		{"?z=1&a=2", "z=1&a=2"},                                   // 保留输入顺序，不按 key 排序
		{"?redirect=/home/index?x=1", "redirect=/home/index?x=1"}, // query 合法字符原样保留
		{"?flag", "flag"},                                         // 无值参数
		{"?name=a b&tag=中文", "name=a%20b&tag=%E4%B8%AD%E6%96%87"}, // 非法字符转义
		{"?ref=x#top", "ref=x%23top"},                             // # 不能截断 URL
		{"?v=%E4%B8%AD", "v=%E4%B8%AD"},                           // 已转义的保持不变
	}
	for _, c := range ok {
		got, err := normalizeListingExtraQuery(c.in, nil)
		if err != nil {
			t.Errorf("%q 应合法，实际报错 %v", c.in, err)
			continue
		}
		if got != c.want {
			t.Errorf("%q 规范化应为 %q，实际 %q", c.in, c.want, got)
		}
	}

	bad := []string{
		"?=1",              // 缺参数名
		"?a=1&palcode=123", // palcode 只能走 PAL_CODE 字段
		"?PalCode=123",     // 大小写不敏感
		"?pal%63ode=123",   // 转义绕过也要拦
		"?a=100%",          // 悬空 %
		"?a=%zz",           // 非法转义
		"?" + strings.Repeat("a", listingExtraQueryMaxLen+1),
	}
	for _, in := range bad {
		if _, err := normalizeListingExtraQuery(in, nil); err == nil {
			t.Errorf("%q 应被拒绝", in)
		}
	}
}

func TestBuildListingBSideURL(t *testing.T) {
	cases := []struct{ domain, pal, extra, want string }{
		{"https://arenaplus.ph", "", "", "https://arenaplus.ph"},
		{"https://arenaplus.ph", "1053259", "", "https://arenaplus.ph/?palcode=1053259"},
		{"https://arenaplus.ph/", "1053259", "channel=fb&lang=en", "https://arenaplus.ph/?palcode=1053259&channel=fb&lang=en"},
		{"https://arenaplus.ph", "", "channel=fb", "https://arenaplus.ph/?channel=fb"},
	}
	for _, c := range cases {
		if got := buildListingBSideURL(c.domain, c.pal, c.extra, true); got != c.want {
			t.Errorf("buildListingBSideURL(%q,%q,%q) = %q，应为 %q", c.domain, c.pal, c.extra, got, c.want)
		}
	}
}

// TestBuildListingBSideURLListingOnlyBrand：不带 palcode 的品牌（WP）下发时剔除域名 URL 自带的、
// 附加参数里存量的 palcode / pid（大小写不敏感），其余参数与路径原样保留。
func TestBuildListingBSideURLListingOnlyBrand(t *testing.T) {
	cases := []struct{ domain, pal, extra, want string }{
		{"https://www.waveplay.co", "1053259", "", "https://www.waveplay.co"},
		{"https://www.waveplay.co", "", "lang=en", "https://www.waveplay.co/?lang=en"},
		{"https://www.waveplay.co/promo?palcode=1053259&pid=7&src=x", "", "", "https://www.waveplay.co/promo?src=x"},
		{"https://www.waveplay.co/?PalCode=1&PID=2", "", "", "https://www.waveplay.co/"},
		{"https://www.waveplay.co", "", "pid=7&lang=en&palcode=1", "https://www.waveplay.co/?lang=en"},
		{"https://www.waveplay.co/promo?a=1#top", "", "pid=7", "https://www.waveplay.co/promo?a=1#top"},
	}
	for _, c := range cases {
		if got := buildListingBSideURL(c.domain, c.pal, c.extra, false); got != c.want {
			t.Errorf("buildListingBSideURL(%q,%q,%q,false) = %q，应为 %q", c.domain, c.pal, c.extra, got, c.want)
		}
	}
}

// TestListingExtraQueryEndToEnd：后台填附加参数 → 网关下发的 B 面 URL 立即带上，改/清空也即时生效。
func TestListingExtraQueryEndToEnd(t *testing.T) {
	svc, ctx := newListingTestService(t, map[string]string{"112.198.0.1": "PH"})
	l, err := svc.CreateListing(ctx, CreateListingInput{
		BrandCode: "ap", Platform: "android", BundleID: "com.x.extraquery", Name: "x",
		PalCode: "1053259", ExtraQuery: "?channel=fb&lang=en",
	})
	if err != nil {
		t.Fatal(err)
	}
	if l.ExtraQuery != "channel=fb&lang=en" {
		t.Fatalf("新建后 ExtraQuery 应去掉前导 ?，实际 %q", l.ExtraQuery)
	}
	if _, err := svc.SetListingGate(ctx, l.ID, SetGateInput{Countries: []string{"PH"}}); err != nil {
		t.Fatal(err)
	}
	on := true
	if _, err := svc.UpdateListing(ctx, l.ID, UpdateListingInput{GateEnabled: &on}); err != nil {
		t.Fatal(err)
	}
	gateURL := func() string {
		t.Helper()
		res, err := svc.EvaluateListingGate(ctx, GateRequest{Platform: "android", BundleID: "com.x.extraquery", IP: net.ParseIP("112.198.0.1")})
		if err != nil {
			t.Fatal(err)
		}
		if res.Mode != model.GateModeB {
			t.Fatalf("菲律宾 IP 应进 B 面，实际 %s", res.Mode)
		}
		return res.URL
	}

	if got := gateURL(); got != "https://arenaplus.ph/?palcode=1053259&channel=fb&lang=en" {
		t.Errorf("B 面 URL 应带附加参数，实际 %q", got)
	}

	next := "?channel=tt"
	if _, err := svc.UpdateListing(ctx, l.ID, UpdateListingInput{ExtraQuery: &next}); err != nil {
		t.Fatal(err)
	}
	if got := gateURL(); got != "https://arenaplus.ph/?palcode=1053259&channel=tt" {
		t.Errorf("改参数后 B 面 URL 应即时更新，实际 %q", got)
	}

	empty := ""
	if _, err := svc.UpdateListing(ctx, l.ID, UpdateListingInput{ExtraQuery: &empty}); err != nil {
		t.Fatal(err)
	}
	if got := gateURL(); got != "https://arenaplus.ph/?palcode=1053259" {
		t.Errorf("清空参数后 B 面 URL 应只剩 palcode，实际 %q", got)
	}

	dup := "?palcode=999"
	if _, err := svc.UpdateListing(ctx, l.ID, UpdateListingInput{ExtraQuery: &dup}); err == nil {
		t.Error("附加参数里写 palcode 应被拒绝")
	}
}

// TestListingWPBrandNoPalCode：只做上架包的品牌（wp，SupportsChannels=false）B 面不带 palcode、附加参数禁 pid；
// 代理改由客户端追加的 af_campaign 末尾 _P{代理ID} 决定（用户 2026-12-09 定）。渠道品牌行为不变。
func TestListingWPBrandNoPalCode(t *testing.T) {
	svc, ctx := newListingTestService(t, map[string]string{"112.198.0.1": "PH"})
	enableGate := func(id uint64) {
		t.Helper()
		if _, err := svc.SetListingGate(ctx, id, SetGateInput{Countries: []string{"PH"}}); err != nil {
			t.Fatal(err)
		}
		on := true
		if _, err := svc.UpdateListing(ctx, id, UpdateListingInput{GateEnabled: &on}); err != nil {
			t.Fatal(err)
		}
	}
	gateURL := func(bundle string) string {
		t.Helper()
		res, err := svc.EvaluateListingGate(ctx, GateRequest{Platform: "android", BundleID: bundle, IP: net.ParseIP("112.198.0.1")})
		if err != nil {
			t.Fatal(err)
		}
		if res.Mode != model.GateModeB {
			t.Fatalf("菲律宾 IP 应进 B 面，实际 %s", res.Mode)
		}
		return res.URL
	}

	// wp 新建可以不填 PAL_CODE；附加参数照常拼，但不带 palcode。
	wp, err := svc.CreateListing(ctx, CreateListingInput{
		BrandCode: "wp", Platform: "android", BundleID: "com.x.wp", Name: "wp", ExtraQuery: "?lang=en",
	})
	if err != nil {
		t.Fatalf("wp 上架包不填 PAL_CODE 应能新建: %v", err)
	}
	enableGate(wp.ID)
	if got := gateURL("com.x.wp"); got != "https://www.waveplay.co/?lang=en" {
		t.Errorf("wp B 面 URL 不应带 palcode，实际 %q", got)
	}

	// wp 附加参数禁 pid（大小写不敏感），新建与修改都拦。
	if _, err := svc.CreateListing(ctx, CreateListingInput{
		BrandCode: "wp", Platform: "android", BundleID: "com.x.wp2", Name: "wp2", ExtraQuery: "?PID=7",
	}); err == nil {
		t.Error("wp 附加参数写 pid 应被拒绝")
	}
	pid := "?pid=7"
	if _, err := svc.UpdateListing(ctx, wp.ID, UpdateListingInput{ExtraQuery: &pid}); err == nil {
		t.Error("wp 改附加参数写 pid 应被拒绝")
	}

	// 渠道品牌仍必填 PAL_CODE，且附加参数允许 pid（行为不变）。
	if _, err := svc.CreateListing(ctx, CreateListingInput{
		BrandCode: "ap", Platform: "android", BundleID: "com.x.ap0", Name: "ap0",
	}); err == nil {
		t.Error("ap 上架包不填 PAL_CODE 应被拒绝")
	}
	ap, err := svc.CreateListing(ctx, CreateListingInput{
		BrandCode: "ap", Platform: "android", BundleID: "com.x.ap", Name: "ap", PalCode: "1053259", ExtraQuery: "?pid=7",
	})
	if err != nil {
		t.Fatalf("ap 上架包附加参数带 pid 应允许: %v", err)
	}
	enableGate(ap.ID)

	// 挂 ap 带着 pid 的包改挂 wp：按新品牌复核附加参数，应被拒。
	toWP := "wp"
	if _, err := svc.UpdateListing(ctx, ap.ID, UpdateListingInput{BrandCode: &toWP}); err == nil {
		t.Error("附加参数带 pid 的包改挂 wp 应被拒绝")
	}
	clean := ""
	if _, err := svc.UpdateListing(ctx, ap.ID, UpdateListingInput{BrandCode: &toWP, ExtraQuery: &clean}); err != nil {
		t.Fatalf("清掉 pid 后改挂 wp 应成功: %v", err)
	}
	if got := gateURL("com.x.ap"); got != "https://www.waveplay.co" { // 无参数时原样返回域名（buildLandingURL 口径）
		t.Errorf("改挂 wp 后 B 面 URL 不应带 palcode，实际 %q", got)
	}

	// 改回 ap：库里的 PAL_CODE 还在，palcode 随之恢复。
	toAP := "ap"
	if _, err := svc.UpdateListing(ctx, ap.ID, UpdateListingInput{BrandCode: &toAP}); err != nil {
		t.Fatalf("改回 ap 应成功: %v", err)
	}
	if got := gateURL("com.x.ap"); got != "https://arenaplus.ph/?palcode=1053259" {
		t.Errorf("改回 ap 后 B 面 URL 应恢复 palcode，实际 %q", got)
	}

	// 没填过 PAL_CODE 的 wp 包改挂 ap：必须同时填上。
	if _, err := svc.UpdateListing(ctx, wp.ID, UpdateListingInput{BrandCode: &toAP}); err == nil {
		t.Error("PAL_CODE 为空的包改挂 ap 应被拒绝")
	}
	pal := "1053259"
	if _, err := svc.UpdateListing(ctx, wp.ID, UpdateListingInput{BrandCode: &toAP, PalCode: &pal}); err != nil {
		t.Fatalf("改挂 ap 同时填 PAL_CODE 应成功: %v", err)
	}
}
