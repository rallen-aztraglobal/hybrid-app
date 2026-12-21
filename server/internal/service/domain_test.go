package service

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"

	"github.com/hybrid-app/server/internal/auth"
	"github.com/hybrid-app/server/internal/domainutil"
)

func TestChannelURLPathRoundTrip(t *testing.T) {
	svc, _ := newTestService(t)
	ctx := context.Background()
	ch, err := svc.CreateChannel(ctx, CreateChannelInput{
		BrandCode: "bp", FlavorName: "bppath", PalCode: "123456", AppName: "路径测试",
	})
	if err != nil {
		t.Fatal(err)
	}
	// 不依赖外网；保存期探测失败仍允许保存，由各 URL 读取链路检查路径保真。
	server := httptest.NewTLSServer(http.NotFoundHandler())
	defer server.Close()
	for _, path := range []string{"/gc/strategy-user", "/GC/Strategy-User/?source=app#guide"} {
		want := server.URL + path
		result, err := svc.SetChannelDomains(ctx, ch.ID, false, []domainutil.DomainInput{
			{Position: 0, URL: want, Enabled: true},
		})
		if err != nil {
			t.Fatal(err)
		}
		if len(result.Domains) != 1 || result.Domains[0] != want {
			t.Fatalf("保存响应丢失路径: %+v", result)
		}
		saved, err := svc.GetChannel(ctx, ch.ID)
		if err != nil || saved.UseBrandDomains || len(saved.Domains) != 1 || saved.Domains[0].URL != want {
			t.Fatalf("编辑回显丢失路径: %+v, %v", saved, err)
		}
		cfg, err := svc.AppConfigForAppId(ctx, ch.ApplicationID)
		if err != nil || len(cfg.Domains) != 1 || cfg.Domains[0] != want {
			t.Fatalf("运行时配置丢失路径: %+v, %v", cfg, err)
		}
		snapshot, err := svc.storage.Get(ctx, snapshotKey(ch.ApplicationID))
		if err != nil {
			t.Fatal(err)
		}
		var cached AppConfig
		err = json.NewDecoder(snapshot).Decode(&cached)
		snapshot.Close()
		if err != nil || len(cached.Domains) != 1 || cached.Domains[0] != want {
			t.Fatalf("CDN快照丢失路径: %+v, %v", cached, err)
		}
		manifest, err := svc.BuildManifestForBrand(ctx, auth.FullScope(), "bp")
		if err != nil || len(manifest.Channels) != 1 || len(manifest.Channels[0].EffectiveDomains) != 1 || manifest.Channels[0].EffectiveDomains[0] != want {
			t.Fatalf("构建清单丢失路径: %+v, %v", manifest, err)
		}
	}
	if _, err := svc.SetChannelDomains(ctx, ch.ID, true, nil); err != nil {
		t.Fatal(err)
	}
	saved, err := svc.GetChannel(ctx, ch.ID)
	if err != nil || !saved.UseBrandDomains || len(saved.Domains) != 0 {
		t.Fatalf("切回继承异常: %+v, %v", saved, err)
	}
}

func TestProbeChannelURLUsesSiteRoot(t *testing.T) {
	server := httptest.NewTLSServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.RequestURI() != "/healthz" {
			t.Errorf("探测应使用站点健康端点，实际 %s", r.URL.RequestURI())
			w.WriteHeader(http.StatusNotFound)
			return
		}
		w.WriteHeader(http.StatusOK)
	}))
	defer server.Close()
	base := server.URL + "/gc/strategy-user?source=app#guide"
	got := probeOne(context.Background(), server.Client(), base, "/healthz")
	if !got.OK || got.URL != base {
		t.Fatalf("探测失败或URL被改写: %+v", got)
	}
}
