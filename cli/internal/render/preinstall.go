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

// renderAFPreinstall 渲染 app/appsflyer-preinstall.json（传音 AppsFlyer 预装归因，ADR-0022）。
//
// 服务端只对开了「传音归因」的渠道下发 afPreinstallName（固定 shalltry_int；未显式配置时商店为传音即开），
// app/build.gradle 据此给对应变体合并 meta-data AF_PRE_INSTALL_NAME。
// 只收录 AfPreinstallName 非空（trim 后）的渠道，键用派生后的 applicationId（ADR-0009）；
// 值原样透传，不做格式校验（以服务端为准）。与 renderOneLink 同构（合并 / 清理残留规则一致）。
//
// 返回写入的渠道数（供调用方在 Result 汇报）。
func renderAFPreinstall(r *repo.Repo, brand string, channels []manifest.Channel, opt Options) (int, error) {
	entries := make(map[string]manifest.AFPreinstallEntry)
	for _, ch := range channels {
		name := strings.TrimSpace(ch.AfPreinstallName)
		if name == "" {
			// 没开传音归因的渠道 → 不写入，该变体 manifest 不带 AF_PRE_INSTALL_NAME。
			continue
		}
		appID := manifest.DeriveApplicationID(brand, ch.Flavor)
		if appID == "" {
			// 派生失败（未知品牌等极端情况）时回退到 manifest 给定值，与 adjust-tokens.json 一致。
			appID = ch.ApplicationId
		}
		entries[appID] = manifest.AFPreinstallEntry{PreinstallName: name}
	}

	dest := r.AppAppsFlyerPreinstallJSON()

	// 与工作区已有文件合并（同 onelink.go）：不带 --brand 的 pull 会依次渲染 ap/bp/gp，整体覆盖会只剩
	// 最后一个品牌。先摘掉本品牌包名前缀下的旧键（本次 manifest 是本品牌的唯一权威，顺带清掉已删渠道），
	// 再并入本次结果；其余品牌的键原样保留。
	merged, err := readAFPreinstall(dest)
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
		// 没有任何传音渠道：不留空文件，并清理可能残留的旧文件。构建机工作区跨任务持久化（ADR-0008），
		// 残留文件会让本不该带传音标记的包继续带上 AF_PRE_INSTALL_NAME。
		if opt.DryRun {
			opt.logf("  [dry-run] 该品牌（%s）无开传音归因的渠道，%s 将保持缺省/被清理", brand, rel(r, dest))
			return 0, nil
		}
		if err := os.Remove(dest); err != nil && !os.IsNotExist(err) {
			opt.logf("  警告: 清理残留 appsflyer-preinstall.json 失败（%v）", err)
		} else {
			opt.logf("  ⏭ 该品牌（%s）无开传音归因的渠道，跳过 appsflyer-preinstall.json", brand)
		}
		return 0, nil
	}

	data, err := json.MarshalIndent(merged, "", "  ")
	if err != nil {
		return 0, fmt.Errorf("序列化 appsflyer-preinstall.json 失败: %w", err)
	}
	data = append(data, '\n')

	if opt.DryRun {
		opt.logf("  [dry-run] 将写 %s（%d 个传音归因渠道）", rel(r, dest), len(entries))
		return len(entries), nil
	}
	if err := os.MkdirAll(filepath.Dir(dest), 0o755); err != nil {
		return 0, fmt.Errorf("创建 app 目录失败: %w", err)
	}
	if err := os.WriteFile(dest, data, 0o644); err != nil {
		return 0, fmt.Errorf("写 %s 失败: %w", dest, err)
	}
	opt.logf("  appsflyer-preinstall.json 已落地 → %s（%d 个传音归因渠道）", rel(r, dest), len(entries))
	return len(entries), nil
}

// readAFPreinstall 读取工作区已有的 appsflyer-preinstall.json；文件不存在或为空时返回空 map。
func readAFPreinstall(path string) (map[string]manifest.AFPreinstallEntry, error) {
	out := map[string]manifest.AFPreinstallEntry{}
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
