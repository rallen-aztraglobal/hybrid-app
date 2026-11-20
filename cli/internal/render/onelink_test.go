package render

import (
	"context"
	"encoding/json"
	"os"
	"testing"

	"github.com/hybrid-app/cli/internal/manifest"
)

// TestRenderOneLinkWritesConfiguredChannelsOnly 验证只有 AfOneLinkHost 非空的渠道写入
// appsflyer-onelink.json，键=派生后的 applicationId，host 经 trim + 转小写兜底。
func TestRenderOneLinkWritesConfiguredChannelsOnly(t *testing.T) {
	r := fakeRepo(t)
	m := &manifest.Manifest{
		Brand: "bp",
		Channels: []manifest.Channel{
			{
				// 大小写 + 前后空白兜底。
				Flavor: "bpocmk70187", ApplicationId: "com.bingoplus.bpocmk70187", PalCode: "1", AppName: "B1",
				AfOneLinkHost: "  BPOCMK70187.OneLink.me \n",
			},
			{
				Flavor: "bpocmk001", ApplicationId: "com.bingoplus.bpocmk001", PalCode: "2", AppName: "B2",
				AfOneLinkHost: "bpocmk001.onelink.me",
			},
			{
				// 未配置：不应出现。
				Flavor: "bpocmk002", ApplicationId: "com.bingoplus.bpocmk002", PalCode: "3", AppName: "B3",
			},
			{
				// 仅空白：trim 后为空，同样不应出现。
				Flavor: "bpocmk003", ApplicationId: "com.bingoplus.bpocmk003", PalCode: "4", AppName: "B4",
				AfOneLinkHost: "   ",
			},
		},
	}
	src := &fixtureSource{m: m}

	res, err := RenderManifest(context.Background(), r, src, m, Options{SkipRes: true})
	if err != nil {
		t.Fatal(err)
	}
	if res.OneLinkCount != 2 {
		t.Fatalf("期望 2 个配置 OneLink 的渠道，实得 %d", res.OneLinkCount)
	}

	data, err := os.ReadFile(r.AppAppsFlyerOneLinkJSON())
	if err != nil {
		t.Fatalf("appsflyer-onelink.json 应已写出: %v", err)
	}
	want := "{\n" +
		"  \"com.bingoplus.bpocmk001\": {\n    \"oneLinkHost\": \"bpocmk001.onelink.me\"\n  },\n" +
		"  \"com.bingoplus.bpocmk70187\": {\n    \"oneLinkHost\": \"bpocmk70187.onelink.me\"\n  }\n" +
		"}\n"
	if string(data) != want {
		t.Errorf("文件内容不符，实得:\n%s\n期望:\n%s", data, want)
	}
	var got map[string]manifest.OneLinkEntry
	if err := json.Unmarshal(data, &got); err != nil {
		t.Fatalf("解析失败: %v", err)
	}
	if _, ok := got["com.bingoplus.bpocmk002"]; ok {
		t.Error("未配置渠道不应出现在 appsflyer-onelink.json 中")
	}
}

// TestRenderOneLinkSkipsAndCleansWhenNoneConfigured 验证全部为空时不生成文件，
// 且清理工作区残留的旧文件。
func TestRenderOneLinkSkipsAndCleansWhenNoneConfigured(t *testing.T) {
	r := fakeRepo(t)
	m := &manifest.Manifest{
		Brand: "ap",
		Channels: []manifest.Channel{
			{Flavor: "ap01018", ApplicationId: "com.arenaplus.ap01018", PalCode: "1", AppName: "A"},
		},
	}
	src := &fixtureSource{m: m}

	stale := r.AppAppsFlyerOneLinkJSON()
	if err := os.MkdirAll(r.Root+"/app", 0o755); err != nil {
		t.Fatal(err)
	}
	// 残留的是本品牌（ap）已取消配置的旧键：本次 ap 无任何配置 → 摘掉后为空 → 删文件。
	if err := os.WriteFile(stale, []byte(`{"com.arenaplus.ap09999":{"oneLinkHost":"old.onelink.me"}}`), 0o644); err != nil {
		t.Fatal(err)
	}

	res, err := RenderManifest(context.Background(), r, src, m, Options{SkipRes: true})
	if err != nil {
		t.Fatal(err)
	}
	if res.OneLinkCount != 0 {
		t.Fatalf("期望 0 个渠道，实得 %d", res.OneLinkCount)
	}
	if _, err := os.Stat(stale); !os.IsNotExist(err) {
		t.Error("无渠道配置时应清理残留的 appsflyer-onelink.json，但文件仍存在")
	}
}

// TestRenderOneLinkDryRunDoesNotWrite 验证 dry-run 不落盘，也不清理残留，但计数照常返回。
func TestRenderOneLinkDryRunDoesNotWrite(t *testing.T) {
	r := fakeRepo(t)
	m := &manifest.Manifest{
		Brand: "bp",
		Channels: []manifest.Channel{
			{Flavor: "bpocmk001", ApplicationId: "com.bingoplus.bpocmk001", PalCode: "1", AppName: "B", AfOneLinkHost: "bpocmk001.onelink.me"},
		},
	}
	src := &fixtureSource{m: m}

	res, err := RenderManifest(context.Background(), r, src, m, Options{DryRun: true})
	if err != nil {
		t.Fatal(err)
	}
	if res.OneLinkCount != 1 {
		t.Errorf("dry-run 应照常统计，实得 %d", res.OneLinkCount)
	}
	if _, err := os.Stat(r.AppAppsFlyerOneLinkJSON()); !os.IsNotExist(err) {
		t.Error("dry-run 不应写 appsflyer-onelink.json")
	}
}

// TestRenderOneLinkFallsBackToChannelApplicationID 验证品牌未知导致派生失败时回退 ch.ApplicationId。
func TestRenderOneLinkFallsBackToChannelApplicationID(t *testing.T) {
	r := fakeRepo(t)
	m := &manifest.Manifest{
		Brand: "zz",
		Channels: []manifest.Channel{
			{Flavor: "zz001", ApplicationId: "com.example.zz001", PalCode: "1", AppName: "Z", AfOneLinkHost: "zz001.onelink.me"},
		},
	}
	n, err := renderOneLink(r, m.Brand, m.Channels, Options{})
	if err != nil {
		t.Fatal(err)
	}
	if n != 1 {
		t.Fatalf("期望 1，实得 %d", n)
	}
	data, err := os.ReadFile(r.AppAppsFlyerOneLinkJSON())
	if err != nil {
		t.Fatal(err)
	}
	var got map[string]manifest.OneLinkEntry
	if err := json.Unmarshal(data, &got); err != nil {
		t.Fatal(err)
	}
	if got["com.example.zz001"].OneLinkHost != "zz001.onelink.me" {
		t.Errorf("派生失败应回退 ch.ApplicationId，实得 %+v", got)
	}
}

// TestRenderOneLinkMergesAcrossBrands 验证不带 --brand 的 pull（依次渲染多个品牌）不会互相覆盖：
// 先渲染 ap、再渲染 bp，两个品牌的条目都在；随后 bp 清空配置，只摘掉 bp 的键，ap 的键保留。
func TestRenderOneLinkMergesAcrossBrands(t *testing.T) {
	r := fakeRepo(t)
	render := func(m *manifest.Manifest) {
		t.Helper()
		if _, err := RenderManifest(context.Background(), r, &fixtureSource{m: m}, m, Options{SkipRes: true}); err != nil {
			t.Fatal(err)
		}
	}
	read := func() map[string]manifest.OneLinkEntry {
		t.Helper()
		got, err := readOneLink(r.AppAppsFlyerOneLinkJSON())
		if err != nil {
			t.Fatal(err)
		}
		return got
	}

	render(&manifest.Manifest{Brand: "ap", Channels: []manifest.Channel{
		{Flavor: "ap01018", ApplicationId: "com.arenaplus.ap01018", PalCode: "1", AppName: "A", AfOneLinkHost: "ap01018.onelink.me"},
	}})
	render(&manifest.Manifest{Brand: "bp", Channels: []manifest.Channel{
		{Flavor: "bpocmk70187", ApplicationId: "com.bingoplus.bpocmk70187", PalCode: "2", AppName: "B", AfOneLinkHost: "bpocmk70187.onelink.me"},
	}})
	got := read()
	if got["com.arenaplus.ap01018"].OneLinkHost != "ap01018.onelink.me" || got["com.bingoplus.bpocmk70187"].OneLinkHost != "bpocmk70187.onelink.me" {
		t.Fatalf("连续渲染 ap、bp 后两个品牌的条目都应保留，实得 %+v", got)
	}

	// bp 清空配置：只摘 bp 的键，ap 的保留，文件不被删。
	render(&manifest.Manifest{Brand: "bp", Channels: []manifest.Channel{
		{Flavor: "bpocmk70187", ApplicationId: "com.bingoplus.bpocmk70187", PalCode: "2", AppName: "B"},
	}})
	got = read()
	if _, ok := got["com.bingoplus.bpocmk70187"]; ok {
		t.Error("bp 清空配置后其旧键应被摘掉")
	}
	if got["com.arenaplus.ap01018"].OneLinkHost != "ap01018.onelink.me" {
		t.Errorf("bp 渲染不应影响 ap 的条目，实得 %+v", got)
	}
}
