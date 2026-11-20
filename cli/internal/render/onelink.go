package render

import (
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"strings"

	"github.com/hybrid-app/cli/internal/manifest"
	"github.com/hybrid-app/cli/internal/repo"
)

// renderOneLink 渲染 app/appsflyer-onelink.json（AppsFlyer OneLink 拉活）。
//
// 每个包在 AF 后台有一个独立的 OneLink 子域名（如 bpocmk70187.onelink.me），
// app/build.gradle 据此为对应变体生成 App Links intent-filter。
// 只收录 AfOneLinkHost 非空（trim 后）的渠道，键用派生后的 applicationId（ADR-0009）；
// host 在此再做一次 trim + 转小写兜底，不做格式校验（以服务端为准）。
//
// 返回写入的渠道数（供调用方在 Result 汇报）。
func renderOneLink(r *repo.Repo, brand string, channels []manifest.Channel, opt Options) (int, error) {
	entries := make(map[string]manifest.OneLinkEntry)
	for _, ch := range channels {
		host := strings.ToLower(strings.TrimSpace(ch.AfOneLinkHost))
		if host == "" {
			// 未配置 → 不写入，该变体不生成 OneLink intent-filter。
			continue
		}
		appID := manifest.DeriveApplicationID(brand, ch.Flavor)
		if appID == "" {
			// 派生失败（未知品牌等极端情况）时回退到 manifest 给定值，与 adjust-tokens.json 一致。
			appID = ch.ApplicationId
		}
		entries[appID] = manifest.OneLinkEntry{OneLinkHost: host}
	}

	dest := r.AppAppsFlyerOneLinkJSON()

	// 与工作区已有文件合并（同 hms.go）：`hybrid-pack pull` 不带 --brand 时会依次渲染 ap/bp/gp，
	// 若每个品牌整体覆盖，最后只剩最后一个品牌的条目，前面品牌的包打出来会悄悄缺 App Links。
	// 做法：先摘掉本品牌包名前缀下的所有旧键（本次 manifest 是本品牌的唯一权威，顺带清掉已删渠道
	// 或已清空配置的陈旧键），再并入本次结果；其余品牌的键原样保留。
	merged, err := readOneLink(dest)
	if err != nil {
		return 0, err
	}
	if prefix := manifest.BrandPackagePrefix(brand); prefix != "" {
		for k := range merged {
			if strings.HasPrefix(k, prefix+".") {
				delete(merged, k)
			}
		}
	}
	for k, v := range entries {
		merged[k] = v
	}

	if len(merged) == 0 {
		// 所有品牌都没有渠道配置 OneLink：不留空文件，并清理可能残留的旧文件。
		// 构建机工作区跨任务持久化（ADR-0008），残留文件会让已取消配置的包继续生成 intent-filter。
		if opt.DryRun {
			opt.logf("  [dry-run] 该品牌（%s）无渠道配置 OneLink，%s 将保持缺省/被清理", brand, rel(r, dest))
			return 0, nil
		}
		if err := os.Remove(dest); err != nil && !os.IsNotExist(err) {
			opt.logf("  警告: 清理残留 appsflyer-onelink.json 失败（%v）", err)
		} else {
			opt.logf("  ⏭ 该品牌（%s）无渠道配置 OneLink，跳过 appsflyer-onelink.json", brand)
		}
		return 0, nil
	}

	data, err := json.MarshalIndent(merged, "", "  ")
	if err != nil {
		return 0, fmt.Errorf("序列化 appsflyer-onelink.json 失败: %w", err)
	}
	data = append(data, '\n')

	if opt.DryRun {
		opt.logf("  [dry-run] 将写 %s（%d 个配置 OneLink 的渠道）", rel(r, dest), len(entries))
		return len(entries), nil
	}
	if err := os.MkdirAll(filepath.Dir(dest), 0o755); err != nil {
		return 0, fmt.Errorf("创建 app 目录失败: %w", err)
	}
	if err := os.WriteFile(dest, data, 0o644); err != nil {
		return 0, fmt.Errorf("写 %s 失败: %w", dest, err)
	}
	opt.logf("  appsflyer-onelink.json 已落地 → %s（%d 个配置 OneLink 的渠道）", rel(r, dest), len(entries))
	return len(entries), nil
}

// readOneLink 读取工作区已有的 appsflyer-onelink.json；文件不存在或为空时返回空 map。
func readOneLink(path string) (map[string]manifest.OneLinkEntry, error) {
	out := map[string]manifest.OneLinkEntry{}
	data, err := os.ReadFile(path)
	if os.IsNotExist(err) {
		return out, nil
	}
	if err != nil {
		return nil, fmt.Errorf("读 %s 失败: %w", path, err)
	}
	if len(strings.TrimSpace(string(data))) == 0 {
		return out, nil
	}
	if err := json.Unmarshal(data, &out); err != nil {
		return nil, fmt.Errorf("解析 %s 失败（可删除该文件后重试）: %w", path, err)
	}
	return out, nil
}
