package service

import (
	"fmt"
	"net/url"
	"regexp"
	"slices"
	"strings"
)

// 广告位（placement）契约 —— 全部上架包共用这一份，照搬 goldenjoker 的
// `lib/shell/ads/` 点位模型，补上它缺的服务端那一半。
//
// **为什么只有这一套**：以前还有一套 `AdSlots`（bannerBottom / interstitialLaunch
// / rewardedChips + 8 个节奏字段），那是「后台传图直接贴」，只能贴自有素材、
// 切不了 AdMob。两套并存的结果是同一个底部横幅有两个配置入口、两份频控、
// 两条渲染路径，运营不知道该填哪个，客户端也要同时维护两套解析。
// 2026-12-18 把那套删了，只留这一份：**一个位，一个开关，一个来源（AdMob 或自有素材）**。
// 删除安全性：删之前逐个探测过线上 10 个已上架包的网关响应，全部是裸的
// `{"mode":"A"}` —— 一个包都没配过贴图位，所以删掉不改变任何线上用户看到的东西。

// 包的类型。决定哪些广告位可配 —— 见 AdPlacementSpec.GamesOnly。
const (
	AppKindTool = "tool" // 工具类（换算器、计算器、日期…），默认
	AppKindGame = "game" // 游戏类（有金币/关卡/次数这类可发的奖励）
)

// AppKinds 是 Console 下拉框的选项，顺序即展示顺序。
var AppKinds = []string{AppKindTool, AppKindGame}

// NormalizeAppKind 把空值和脏值都收敛到 tool。
//
// 默认 tool 而不是 game 是刻意的：认错成 tool 只是少两个位可配，
// 认错成 game 会让一个没有奖励可发的包配出激励位，用户看完广告拿不到东西。
func NormalizeAppKind(v string) string {
	if strings.TrimSpace(v) == AppKindGame {
		return AppKindGame
	}
	return AppKindTool
}

// AdPlacementSpec 是一个广告位在契约里的定义。清单写死在这里，Console 和
// 客户端都照这一份来 —— 以后的包直接照搬，不用每个包各自想一套位置名。
type AdPlacementSpec struct {
	ID     string
	Format string // banner / interstitial / rewarded

	// GamesOnly 为 true 的位只有 AppKindGame 的包能配。
	//
	// **为什么要拦**：激励广告的前提是「看完给点什么」—— 金币、复活、翻倍。
	// 一个单位换算器没有这种东西，给它配激励位的结果是用户看完 30 秒视频，
	// 什么都没发生。那种「配了但不生效」的位正是最难查的一类线上问题，
	// 所以在保存这一步就拦掉，而不是指望运营记得别配。
	GamesOnly bool
}

// AdPlacementCatalog 是全部广告位，顺序即 Console 里的展示顺序。
//
// **五个位一一对应 goldenjoker 的五个点**，但名字刻意取通用词，不照抄
// `interstitial_game_exit` / `rewarded_rescue` / `everyNSpins` 那套老虎机词汇：
// 那些词出现在一个单位换算器的流量里，抓包的人一眼就能看出这包不是它表面的样子。
//
//	goldenjoker                → 这里
//	home_banner                → home_banner
//	interstitial_after_spins   → interstitial_periodic
//	interstitial_game_exit     → interstitial_exit
//	rewarded_rescue            → rewarded_continue
//
// goldenjoker 的第五个点 `rewarded_wheel_double`（转盘翻倍）**没有搬过来**：
// 那是它自己转盘玩法专属的，我们的包里没有可翻倍的东西。留一个没有任何包
// 会触发的位，就等于留一个「运营配了、线上永远不出」的坑。
//
// **不要随便往这里加位**。固定几个、所有包长一样，是这套东西能「照搬不出 bug」
// 的全部理由；每加一个位，就多一处「某些包接了、某些包没接」的不一致。
var AdPlacementCatalog = []AdPlacementSpec{
	{ID: "home_banner", Format: "banner"},
	{ID: "interstitial_periodic", Format: "interstitial"},
	{ID: "interstitial_exit", Format: "interstitial"},
	{ID: "rewarded_continue", Format: "rewarded", GamesOnly: true},
}

// adPlacementSpec 按 id 查定义，不认识返回 nil。
func adPlacementSpec(id string) *AdPlacementSpec {
	for i := range AdPlacementCatalog {
		if AdPlacementCatalog[i].ID == id {
			return &AdPlacementCatalog[i]
		}
	}
	return nil
}

// AdPlacementFormat 返回广告位的素材类型，未知 id 返回空串。
func AdPlacementFormat(id string) string {
	if s := adPlacementSpec(id); s != nil {
		return s.Format
	}
	return ""
}

// AdPlacementIDsFor 返回某类包可配的广告位 id。
func AdPlacementIDsFor(appKind string) []string {
	game := NormalizeAppKind(appKind) == AppKindGame
	out := make([]string, 0, len(AdPlacementCatalog))
	for _, s := range AdPlacementCatalog {
		if s.GamesOnly && !game {
			continue
		}
		out = append(out, s.ID)
	}
	return out
}

// AdSourceProvider / AdSourceCustom 是 placement 的两种来源。
const (
	AdSourceProvider = "provider" // 广告网络（目前只有 AdMob）
	AdSourceCustom   = "custom"   // 自有素材
)

// AdCustomCreative 是自有素材位的内容，对应 goldenjoker 的 `CustomAd`。
//
// 插屏/激励位上它是全屏卡片（标题正文 + 倒计时跳过）；横幅位上只用图片和
// 落地地址，按 BannerHeight 贴在底部 —— 横幅位没有地方放标题正文。
type AdCustomCreative struct {
	Title    string `json:"title"`
	Body     string `json:"body"`
	ImageURL string `json:"imageUrl,omitempty"`
	CtaLabel string `json:"ctaLabel,omitempty"`
	CtaURL   string `json:"ctaUrl,omitempty"`

	// SkipAfterSeconds 几秒后才出现跳过键。0 = 用客户端默认（5 秒）。全屏位专用。
	SkipAfterSeconds int `json:"skipAfterSeconds,omitempty"`

	// BannerHeight 横幅位专用，逻辑像素。0 = 用客户端默认（50，AdMob 标准横幅高度）。
	BannerHeight int `json:"bannerHeight,omitempty"`
}

// AdPlacement 是一个广告位的完整配置。
type AdPlacement struct {
	ID      string `json:"id"`
	Enabled bool   `json:"enabled"`

	// Format 由服务端按 ID 回填，Console 不填、也改不了。
	Format string `json:"format,omitempty"`

	// Source 为 provider 或 custom。
	Source string `json:"source"`

	// Network 目前只认 admob；留着是为了将来换网络时不动契约。
	Network string `json:"network,omitempty"`

	// UnitIDAndroid / UnitIDIos 是广告网络的广告位 id。
	//
	// **留空是合法的**：客户端在 debug 构建里一律用 Google 的公开测试 id，
	// release 构建用这里配的值。真 id 拿到后在 Console 填进来即生效，不用重新发版。
	UnitIDAndroid string `json:"unitIdAndroid,omitempty"`
	UnitIDIos     string `json:"unitIdIos,omitempty"`

	// Custom 仅在 Source=custom 时有意义。
	Custom *AdCustomCreative `json:"custom,omitempty"`

	// EveryNActions 每多少次「一个动作」出一次（换算器里是一次换算，游戏里是一局）。
	// 对应 goldenjoker 的 everyNSpins。0 = 不按次数触发。
	EveryNActions int `json:"everyNActions,omitempty"`

	// MinSecondsBetween / MaxPerDay 频控，落盘按 placement id 记。0 = 不限。
	MinSecondsBetween int `json:"minSecondsBetween,omitempty"`
	MaxPerDay         int `json:"maxPerDay,omitempty"`
}

// adUnitPattern 是 AdMob 广告位 id 的形状：ca-app-pub-<16位>/<10位>。
// 只做形状校验 —— 填错一位在后台当场看出来，比装到手机上发现不出广告强。
var adUnitPattern = regexp.MustCompile(`^ca-app-pub-\d{16}/\d{10}$`)

// validatePlacements 校验广告位配置。
//
// appKind 决定激励位能不能配；allowlist 用来检查自有素材的落地地址：
// 与弹窗同口径 —— CTA 的 host 必须在白名单里，否则客户端 UrlPolicy 会拒掉它，
// 运营会看到一个点不动的按钮却不知道为什么。
func validatePlacements(list []AdPlacement, appKind string, allowlist []string) error {
	allowed := AdPlacementIDsFor(appKind)
	// 查重按平台分开：同一个位的 Android 和 iOS 恰好填同一个串不是冲突
	// （一台设备上只会用到其中一个），两个**不同的位**在同一平台撞才是。
	seenUnit := map[string]map[string]string{}
	seen := make(map[string]bool, len(list))
	for i, p := range list {
		label := fmt.Sprintf("广告位第 %d 条", i+1)
		id := strings.TrimSpace(p.ID)
		if id == "" {
			return errBadRequest(label + " 缺少位置 id")
		}
		spec := adPlacementSpec(id)
		if spec == nil {
			return errBadRequest(fmt.Sprintf("%s 的位置 id 不认识：%s（可选：%s）",
				label, id, strings.Join(allowed, " / ")))
		}
		if spec.GamesOnly && NormalizeAppKind(appKind) != AppKindGame {
			return errBadRequest(fmt.Sprintf("广告位 %s 是激励位，只有游戏类的包能配 —— 工具类的包没有可发的奖励，用户看完广告什么都拿不到", id))
		}
		if seen[id] {
			return errBadRequest(fmt.Sprintf("广告位 %s 配了多条，频控是按 id 记的，重复会互相挤掉", id))
		}
		seen[id] = true

		switch p.Source {
		case AdSourceProvider:
			for _, u := range []struct{ platform, name, v string }{
				{"android", "Android 广告位 id", p.UnitIDAndroid},
				{"ios", "iOS 广告位 id", p.UnitIDIos},
			} {
				v := strings.TrimSpace(u.v)
				if v == "" {
					continue // 留空 = 用测试 id，合法
				}
				if !adUnitPattern.MatchString(v) {
					return errBadRequest(fmt.Sprintf("%s 的 %s 格式不对：%s（应形如 ca-app-pub-1234567890123456/1234567890）",
						label, u.name, v))
				}
				// 客户端的预加载缓存是按 unit id 存的，两个位配同一个 id 会抢同一条
				// 实例：一个位放出来，另一个位就说「没备好」。装到手机上才发现，
				// 在这里拦掉。
				byPlatform := seenUnit[u.platform]
				if byPlatform == nil {
					byPlatform = map[string]string{}
					seenUnit[u.platform] = byPlatform
				}
				if prev, dup := byPlatform[v]; dup {
					return errBadRequest(fmt.Sprintf("广告位 %s 和 %s 填了同一个 %s（%s）—— 客户端按广告位 id 预加载，两个位共用会互相抢，AdMob 后台也分不出哪个位赚钱",
						prev, id, u.name, v))
				}
				byPlatform[v] = id
			}
		case AdSourceCustom:
			c := p.Custom
			if c == nil {
				return errBadRequest(label + " 选了自有素材，但没填内容")
			}
			if spec.Format == "banner" {
				// 横幅位没地方放标题正文，但图片是必须的 —— 没有图就是个空白条。
				if strings.TrimSpace(c.ImageURL) == "" {
					return errBadRequest(label + " 是横幅位，自有素材必须填图片地址")
				}
				if c.BannerHeight != 0 && (c.BannerHeight < 24 || c.BannerHeight > 320) {
					return errBadRequest(label + " 的横幅高度需在 24–320 之间（0 = 用客户端默认 50）")
				}
			} else if strings.TrimSpace(c.Title) == "" || strings.TrimSpace(c.Body) == "" {
				return errBadRequest(label + " 的自有素材要填标题和正文")
			}
			if strings.TrimSpace(c.ImageURL) != "" {
				if err := checkHTTPS(label+"的素材图片地址", c.ImageURL); err != nil {
					return err
				}
			}
			if strings.TrimSpace(c.CtaURL) != "" {
				if err := checkHTTPS(label+"的落地地址", c.CtaURL); err != nil {
					return err
				}
				if err := checkCtaHostAllowed(label, c.CtaURL, allowlist); err != nil {
					return err
				}
			}
			if strings.TrimSpace(c.CtaLabel) != "" && strings.TrimSpace(c.CtaURL) == "" {
				return errBadRequest(label + " 填了按钮文案但没填落地地址")
			}
			if c.SkipAfterSeconds < 0 || c.SkipAfterSeconds > 30 {
				return errBadRequest(label + " 的跳过倒计时需在 0–30 秒之间（0 = 用客户端默认）")
			}
		default:
			return errBadRequest(fmt.Sprintf("%s 的来源不认识：%s（只能是 provider 或 custom）", label, p.Source))
		}

		for _, chk := range []struct {
			name   string
			v      int
			lo, hi int
		}{
			{"每多少次动作出一次", p.EveryNActions, 0, 100},
			{"两次之间最小间隔（秒）", p.MinSecondsBetween, 0, 86400},
			{"每日上限", p.MaxPerDay, 0, 100},
		} {
			if chk.v < chk.lo || chk.v > chk.hi {
				return errBadRequest(fmt.Sprintf("%s 的「%s」需在 %d–%d 之间（0 = 不限）",
					label, chk.name, chk.lo, chk.hi))
			}
		}
	}
	return nil
}

// placementsForGate 下发前处理：剔掉关掉的位、剔掉这类包不该有的位，回填 format。
//
// 关掉的位不下发 —— 客户端看到 enabled=false 和看不到这一条处理一样，
// 少传一截能让抓包里一眼看出线上实际在投哪几个位。
//
// 按 appKind 再滤一遍是第二道闸：包的类型从 game 改回 tool 时，库里可能还留着
// 之前配的激励位，不滤就会继续下发给一个发不出奖励的客户端。
func placementsForGate(list []AdPlacement, appKind string) []AdPlacement {
	allowed := AdPlacementIDsFor(appKind)
	var out []AdPlacement
	for _, p := range list {
		if !p.Enabled || !slices.Contains(allowed, p.ID) {
			continue
		}
		p.Format = AdPlacementFormat(p.ID)
		if p.Custom != nil {
			c := *p.Custom
			p.Custom = &c
		}
		out = append(out, p)
	}
	return out
}

// checkCtaHostAllowed 检查落地地址的 host 在白名单里。
// 弹窗与自有素材位共用：不在白名单的地址，客户端**根本不会画这个按钮**，
// 在这里拦下来，否则运营会配完一条看不见按钮的素材，还以为是客户端坏了。
func checkCtaHostAllowed(label, rawURL string, allowlist []string) error {
	u, err := url.Parse(strings.TrimSpace(rawURL))
	if err != nil || u.Hostname() == "" {
		return nil // 形状问题由 checkHTTPS 负责报
	}
	if !slices.Contains(allowlist, strings.ToLower(u.Hostname())) {
		return errBadRequest(label + " 的按钮地址 " + u.Hostname() + " 不在应用内 WebView 白名单里，加进白名单才会显示按钮")
	}
	return nil
}

// placementsForBSide 判 B 时的广告位过滤：**只留自有素材，广告网络一条不下发**。
//
// 为什么要分开：A 面和 B 面的变现路径本来就是互斥的 —— A 面用户留在 App 里，
// 靠 AdMob 变现；B 面用户要被引去 web，变现在那边发生。两者同屏时 AdMob 横幅
// 是在跟自己的跳转弹窗抢点击，而且判 B 的用户本来就是要走的，给他看广告网络的
// 素材没有收益，只有干扰。
//
// `source: custom` 的位保留，是因为它恰好是 B 面想要的东西：后台传一张图、
// 配一个跳 WP/BP 的地址，等于多一个入口。所以这里过滤的是**来源**，不是广告本身。
//
// 兄弟包 goldenjoker 没有这条逻辑 —— 它判 A 判 B 都把 `featureFlags.ads`
// 写死 false，一条广告位都不下发（见 gate_config_repository.dart）。
// 那是「不接」，不是「按判定区分」，不能照搬。
func placementsForBSide(list []AdPlacement) []AdPlacement {
	var out []AdPlacement
	for _, p := range list {
		if p.Source == AdSourceProvider {
			continue
		}
		out = append(out, p)
	}
	return out
}
