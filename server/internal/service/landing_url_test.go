package service

import (
	"context"
	"encoding/json"
	"net"
	"net/http"
	"net/http/httptest"
	"testing"

	"github.com/hybrid-app/server/internal/auth"
	"github.com/hybrid-app/server/internal/domainutil"
	"github.com/hybrid-app/server/internal/model"
)

func TestBuildLandingURLWithPath(t *testing.T) {
	cases := []struct{ domain, pal, extra, want string }{
		// 纯域名：补根路径，历史口径不变。
		{"https://arenaplus.ph", "1053259", "a=1", "https://arenaplus.ph/?palcode=1053259&a=1"},
		// 落地页路径：不额外补斜杠，尾斜杠原样保留。
		{"https://www.bingoplus.com/gc/strategy-user", "9", "channel=fb", "https://www.bingoplus.com/gc/strategy-user?palcode=9&channel=fb"},
		{"https://www.bingoplus.com/GC/Strategy-User/", "9", "", "https://www.bingoplus.com/GC/Strategy-User/?palcode=9"},
		// URL 自带 query：保留其它参数、替换已有 palcode（含转义写法）；fragment 留在最后。
		{"https://x.com/gc/user%2Fvip?source=app&palcode=old&pal%63ode=old2#guide", "9", "lang=en",
			"https://x.com/gc/user%2Fvip?source=app&palcode=9&lang=en#guide"},
		// 无 palcode 时不动 URL 自带的 palcode。
		{"https://x.com/p?palcode=keep", "", "a=1", "https://x.com/p?palcode=keep&a=1"},
		{"https://x.com/p?q=1", "", "", "https://x.com/p?q=1"},
	}
	for _, c := range cases {
		if got := buildLandingURL(c.domain, c.pal, c.extra); got != c.want {
			t.Errorf("buildLandingURL(%q,%q,%q) = %q，应为 %q", c.domain, c.pal, c.extra, got, c.want)
		}
	}
}

func TestNormalizeChannelExtraQuery(t *testing.T) {
	got, err := normalizeChannelExtraQuery("  ?&channel=fb&&tag=中文 ")
	if err != nil || got != "channel=fb&tag=%E4%B8%AD%E6%96%87" {
		t.Fatalf("规范化结果 %q, %v", got, err)
	}
	if _, err := normalizeChannelExtraQuery("?palcode=1"); err == nil {
		t.Fatal("渠道附加参数写 palcode 应被拒绝")
	}
	for _, in := range []string{"?appSource=x", "?a=1&APPSOURCE=x", "?app%53ource=x"} {
		if _, err := normalizeChannelExtraQuery(in); err == nil {
			t.Errorf("渠道附加参数写 appSource 应被拒绝: %q", in)
		}
	}
	// 上架包不用 appSource，不受限制。
	if got, err := normalizeListingExtraQuery("?appSource=x", nil); err != nil || got != "appSource=x" {
		t.Errorf("上架包附加参数 appSource 应放行: %q, %v", got, err)
	}
}

// TestChannelExtraQueryRoundTrip：渠道附加参数保存 → 回显 → 运行时配置 → CDN 快照 → 构建清单；
// 与是否继承品牌域名无关，改/清空即时生效。
func TestChannelExtraQueryRoundTrip(t *testing.T) {
	svc, _ := newTestService(t)
	ctx := context.Background()
	ch, err := svc.CreateChannel(ctx, CreateChannelInput{
		BrandCode: "bp", FlavorName: "bpextra", PalCode: "123456", AppName: "参数测试",
		ExtraQuery: "?channel=fb&lang=en",
	})
	if err != nil {
		t.Fatal(err)
	}
	if ch.ExtraQuery != "channel=fb&lang=en" {
		t.Fatalf("新建后应去掉前导 ?，实际 %q", ch.ExtraQuery)
	}

	check := func(want string) {
		t.Helper()
		saved, err := svc.GetChannel(ctx, ch.ID)
		if err != nil || saved.ExtraQuery != want {
			t.Fatalf("回显 = %q, %v；应为 %q", saved.ExtraQuery, err, want)
		}
		cfg, err := svc.AppConfigForAppId(ctx, ch.ApplicationID)
		if err != nil || cfg.ExtraQuery != want {
			t.Fatalf("运行时配置 extraQuery = %+v, %v；应为 %q", cfg, err, want)
		}
		snapshot, err := svc.storage.Get(ctx, snapshotKey(ch.ApplicationID))
		if err != nil {
			t.Fatal(err)
		}
		var cached AppConfig
		err = json.NewDecoder(snapshot).Decode(&cached)
		snapshot.Close()
		if err != nil || cached.ExtraQuery != want {
			t.Fatalf("CDN 快照 extraQuery = %q, %v；应为 %q", cached.ExtraQuery, err, want)
		}
		m, err := svc.BuildManifestForBrand(ctx, auth.FullScope(), "bp")
		if err != nil || len(m.Channels) != 1 || m.Channels[0].ExtraQuery != want {
			t.Fatalf("构建清单 extraQuery 异常: %+v, %v", m, err)
		}
	}
	// 继承品牌域名时同样下发。
	check("channel=fb&lang=en")

	next := "?channel=tt"
	if _, err := svc.UpdateChannel(ctx, ch.ID, UpdateChannelInput{ExtraQuery: &next}); err != nil {
		t.Fatal(err)
	}
	check("channel=tt")

	// 未传 = 不改动。
	name := "改名"
	if _, err := svc.UpdateChannel(ctx, ch.ID, UpdateChannelInput{AppName: &name}); err != nil {
		t.Fatal(err)
	}
	check("channel=tt")

	empty := ""
	if _, err := svc.UpdateChannel(ctx, ch.ID, UpdateChannelInput{ExtraQuery: &empty}); err != nil {
		t.Fatal(err)
	}
	check("")

	bad := "?PalCode=1"
	if _, err := svc.UpdateChannel(ctx, ch.ID, UpdateChannelInput{ExtraQuery: &bad}); err == nil {
		t.Fatal("附加参数写 palcode 应被拒绝")
	}
}

// TestListingDomainPathAndExtraQuery：上架包 B 面独立域名可带落地页路径，网关下发的 URL
// 保留路径并拼 palcode + 附加参数。
func TestListingDomainPathAndExtraQuery(t *testing.T) {
	svc, ctx := newListingTestService(t, map[string]string{"112.198.0.1": "PH"})
	l, err := svc.CreateListing(ctx, CreateListingInput{
		BrandCode: "ap", Platform: "android", BundleID: "com.x.landing", Name: "x",
		PalCode: "1053259", ExtraQuery: "?channel=fb",
	})
	if err != nil {
		t.Fatal(err)
	}
	// 不依赖外网；保存期探测失败仍允许保存。
	server := httptest.NewTLSServer(http.NotFoundHandler())
	defer server.Close()
	landing := server.URL + "/gc/strategy-user"
	res, err := svc.SetListingDomains(ctx, l.ID, false, []domainutil.DomainInput{{Position: 0, URL: landing, Enabled: true}})
	if err != nil {
		t.Fatal(err)
	}
	if len(res.Domains) != 1 || res.Domains[0] != landing {
		t.Fatalf("上架包域名保存丢失路径: %+v", res)
	}
	if _, err := svc.SetListingGate(ctx, l.ID, SetGateInput{Countries: []string{"PH"}}); err != nil {
		t.Fatal(err)
	}
	on := true
	if _, err := svc.UpdateListing(ctx, l.ID, UpdateListingInput{GateEnabled: &on}); err != nil {
		t.Fatal(err)
	}
	gate, err := svc.EvaluateListingGate(ctx, GateRequest{Platform: "android", BundleID: "com.x.landing", IP: net.ParseIP("112.198.0.1")})
	if err != nil {
		t.Fatal(err)
	}
	if gate.Mode != model.GateModeB || gate.URL != landing+"?palcode=1053259&channel=fb" {
		t.Fatalf("B 面 URL 应保留路径并拼参数，实际 %+v", gate)
	}
}
