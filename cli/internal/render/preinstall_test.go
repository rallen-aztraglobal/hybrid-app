package render

import (
	"context"
	"os"
	"strings"
	"testing"

	"github.com/hybrid-app/cli/internal/manifest"
)

// TestRenderAFPreinstallWritesTranssionChannelsOnly 验证只有带 afPreinstallName 的渠道（服务端只对
// 传音商店渠道下发）写入 appsflyer-preinstall.json，键=派生后的 applicationId。
func TestRenderAFPreinstallWritesTranssionChannelsOnly(t *testing.T) {
	r := fakeRepo(t)
	m := &manifest.Manifest{
		Brand: "bp",
		Channels: []manifest.Channel{
			{
				Flavor: "bpocmk70290_tr", ApplicationId: "com.bingoplus.bpocmk70290.tr", PalCode: "1", AppName: "B1",
				AfPreinstallName: " shalltry_int ",
			},
			{
				// 非传音渠道：不应出现。
				Flavor: "bpocmk70187", ApplicationId: "com.bingoplus.bpocmk70187", PalCode: "2", AppName: "B2",
			},
		},
	}
	res, err := RenderManifest(context.Background(), r, &fixtureSource{m: m}, m, Options{SkipRes: true})
	if err != nil {
		t.Fatal(err)
	}
	if res.AFPreinstallCount != 1 {
		t.Fatalf("期望 1 个传音渠道，实得 %d", res.AFPreinstallCount)
	}
	data, err := os.ReadFile(r.AppAppsFlyerPreinstallJSON())
	if err != nil {
		t.Fatalf("appsflyer-preinstall.json 应已写出: %v", err)
	}
	want := "{\n  \"com.bingoplus.bpocmk70290.tr\": {\n    \"preinstallName\": \"shalltry_int\"\n  }\n}\n"
	if string(data) != want {
		t.Errorf("文件内容不符，实得:\n%s\n期望:\n%s", data, want)
	}
}

// TestRenderAFPreinstallCleansStaleFile 验证本品牌已无传音渠道时清理残留文件
// （构建机工作区跨任务持久化，残留会让非传音包继续带 AF_PRE_INSTALL_NAME）。
func TestRenderAFPreinstallCleansStaleFile(t *testing.T) {
	r := fakeRepo(t)
	stale := r.AppAppsFlyerPreinstallJSON()
	if err := os.MkdirAll(r.Root+"/app", 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(stale, []byte(`{"com.bingoplus.old.tr":{"preinstallName":"shalltry_int"}}`), 0o644); err != nil {
		t.Fatal(err)
	}
	m := &manifest.Manifest{Brand: "bp", Channels: []manifest.Channel{
		{Flavor: "bp01", ApplicationId: "com.bingoplus.bp01", PalCode: "1", AppName: "B"},
	}}
	res, err := RenderManifest(context.Background(), r, &fixtureSource{m: m}, m, Options{SkipRes: true})
	if err != nil {
		t.Fatal(err)
	}
	if res.AFPreinstallCount != 0 {
		t.Fatalf("期望 0，实得 %d", res.AFPreinstallCount)
	}
	if _, err := os.Stat(stale); !os.IsNotExist(err) {
		t.Error("无传音渠道时应清理残留的 appsflyer-preinstall.json")
	}
}

// TestRenderAFPreinstallMergesAcrossBrands 验证多品牌依次渲染互不覆盖：渲染 gp（无传音渠道）
// 不会摘掉 bp 的条目。
func TestRenderAFPreinstallMergesAcrossBrands(t *testing.T) {
	r := fakeRepo(t)
	render := func(m *manifest.Manifest) {
		t.Helper()
		if _, err := RenderManifest(context.Background(), r, &fixtureSource{m: m}, m, Options{SkipRes: true}); err != nil {
			t.Fatal(err)
		}
	}
	render(&manifest.Manifest{Brand: "bp", Channels: []manifest.Channel{
		{Flavor: "bp01_tr", ApplicationId: "com.bingoplus.bp01.tr", PalCode: "1", AppName: "B", AfPreinstallName: "shalltry_int"},
	}})
	render(&manifest.Manifest{Brand: "gp", Channels: []manifest.Channel{
		{Flavor: "gp01", ApplicationId: "com.gamezone.gp01", PalCode: "2", AppName: "G"},
	}})
	got, err := readAFPreinstall(r.AppAppsFlyerPreinstallJSON())
	if err != nil {
		t.Fatal(err)
	}
	if got["com.bingoplus.bp01.tr"].PreinstallName != "shalltry_int" {
		t.Errorf("渲染 gp 不应影响 bp 的条目，实得 %+v", got)
	}
}

// TestRenderAdjustTokensDefaultTracker 验证传音默认 tracker 写进 adjust-tokens.json 的 defaultTracker；
// 未下发的渠道不写出该键（omitempty）。
func TestRenderAdjustTokensDefaultTracker(t *testing.T) {
	r := fakeRepo(t)
	m := &manifest.Manifest{Brand: "bp", Channels: []manifest.Channel{
		{
			Flavor: "bp01_tr", ApplicationId: "com.bingoplus.bp01.tr", PalCode: "1", AppName: "B",
			AdjustAppToken: "abcdefghijkl", AdjustDefaultTracker: " abc123 ",
		},
		{
			Flavor: "bp02", ApplicationId: "com.bingoplus.bp02", PalCode: "2", AppName: "B",
			AdjustAppToken: "mnopqrstuvwx",
		},
	}}
	if _, err := RenderManifest(context.Background(), r, &fixtureSource{m: m}, m, Options{SkipRes: true}); err != nil {
		t.Fatal(err)
	}
	data, err := os.ReadFile(r.AppAdjustTokensJSON())
	if err != nil {
		t.Fatal(err)
	}
	s := string(data)
	if !strings.Contains(s, `"defaultTracker": "abc123"`) {
		t.Errorf("传音渠道应写出 defaultTracker=abc123，实得:\n%s", s)
	}
	if strings.Count(s, "defaultTracker") != 1 {
		t.Errorf("非传音渠道不应写出 defaultTracker，实得:\n%s", s)
	}
}
