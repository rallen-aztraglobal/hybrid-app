package service

import (
	"fmt"
	"net"
	"net/url"
	"slices"
	"strings"

	"github.com/hybrid-app/server/internal/model"
	"github.com/hybrid-app/server/internal/repo"
)

// buildListingBSideURL 拼上架包 B 面完整链接：生效主域名（可带落地页路径）+ palcode + 附加参数。
//
// carriesPalCode=false（只做上架包的品牌，见 brandCarriesPalCode）时，域名 URL 自带的、附加参数里
// 存量的 palcode / pid 一并去掉（参数名解码后、大小写不敏感）。保存时只挡得住新写的附加参数，
// 域名覆盖（ValidateLandingURLs 保留 query）、品牌域名与改规则前存下的数据得在下发这一步兜住。
func buildListingBSideURL(domain, palCode, extraQuery string, carriesPalCode bool) string {
	if carriesPalCode {
		return buildLandingURL(domain, palCode, extraQuery)
	}
	return buildLandingURL(
		dropURLQueryParams(domain, listingOnlyDroppedParams...),
		"",
		dropQueryParams(extraQuery, listingOnlyDroppedParams...),
	)
}

// listingOnlyDroppedParams 不带 palcode 的品牌下发 B 面链接时剔除的参数名（小写）。
var listingOnlyDroppedParams = []string{"palcode", "pid"}

// dropQueryParams 去掉原始 query 串里参数名在 names（小写）中的段，按解码后的名字、大小写不敏感匹配；
// 其余段原样保留，空段丢弃。
func dropQueryParams(rawQuery string, names ...string) string {
	if rawQuery == "" {
		return ""
	}
	kept := make([]string, 0, 4)
	for _, seg := range strings.Split(rawQuery, "&") {
		if seg == "" || slices.Contains(names, strings.ToLower(queryParamName(seg))) {
			continue
		}
		kept = append(kept, seg)
	}
	return strings.Join(kept, "&")
}

// dropURLQueryParams 对完整 URL 的 query 做 dropQueryParams；没有要去的参数或解析失败时原样返回。
func dropURLQueryParams(raw string, names ...string) string {
	u, err := url.Parse(raw)
	if err != nil || u.RawQuery == "" {
		return raw
	}
	q := dropQueryParams(u.RawQuery, names...)
	if q == u.RawQuery {
		return raw
	}
	u.RawQuery = q
	u.ForceQuery = false
	return u.String()
}

// listingExtraQueryMaxLen 与 listing_app.extra_query 列宽一致。
const listingExtraQueryMaxLen = extraQueryMaxLen

// brandCarriesPalCode 该品牌的上架包 B 面是否带 palcode。
//
// 只做上架包的品牌（SupportsChannels=false，ADR-0017，即 WP）不带 palcode、附加参数里也不许写 pid：
// 代理由客户端追加的 af_campaign 末尾 `_P{代理ID}` 决定，注册充值走 AppsFlyer 回传（用户 2026-12-09 定）。
// URL 里再带 palcode / pid 会和 campaign 抢代理。品牌未加载（nil）时按渠道品牌处理，保持老行为。
func brandCarriesPalCode(b *model.Brand) bool {
	return b == nil || b.SupportsChannels
}

// listingPalCode 上架包 B 面实际下发的 palcode（推送 token 记录同口径）。
func listingPalCode(l *model.ListingApp) string {
	if l == nil || !brandCarriesPalCode(l.Brand) {
		return ""
	}
	return l.PalCode
}

// normalizeListingPalCodeFor 按品牌校验参考渠道包 PAL_CODE：渠道品牌必填纯数字；
// 不带 palcode 的品牌（WP）可留空，填了也须是纯数字（改回渠道品牌时还能用上）。
func normalizeListingPalCodeFor(raw string, b *model.Brand) (string, error) {
	if !brandCarriesPalCode(b) && strings.TrimSpace(raw) == "" {
		return "", nil
	}
	return normalizeListingPalCode(raw)
}

// listingOnlyReservedParams 不带 palcode 的品牌在附加参数里额外禁止的参数名。
var listingOnlyReservedParams = map[string]string{
	"pid": "该品牌的代理只认 AppsFlyer campaign 末尾的 _P{代理ID}，B 面链接不带 pid",
}

// normalizeListingExtraQuery 校验并规范化 B 面自定义附加参数，规则见 normalizeExtraQuery。
// 不带 palcode 的品牌（WP）另禁 pid。
func normalizeListingExtraQuery(raw string, b *model.Brand) (string, error) {
	var reserved map[string]string
	if !brandCarriesPalCode(b) {
		reserved = listingOnlyReservedParams
	}
	return normalizeExtraQuery(raw, "B 面附加参数", "参考渠道包 PAL_CODE", reserved)
}

// repoListingFilter 把 handler 传来的原始筛选参数规范化为 repo 过滤器。
func repoListingFilter(platform, status, q string) repo.ListingFilter {
	return repo.ListingFilter{
		Platform: strings.ToLower(strings.TrimSpace(platform)),
		Status:   strings.ToLower(strings.TrimSpace(status)),
		Q:        strings.TrimSpace(q),
	}
}

// normalizePlatform 校验平台枚举并归一化为小写。
func normalizePlatform(raw string) (string, error) {
	p := strings.ToLower(strings.TrimSpace(raw))
	switch p {
	case model.ListingAndroid, model.ListingIOS:
		return p, nil
	default:
		return "", errBadRequest("platform 仅支持 android / ios")
	}
}

// normalizeStatus 校验上架包状态枚举。
func normalizeStatus(raw string) (string, error) {
	st := strings.ToLower(strings.TrimSpace(raw))
	switch st {
	case model.ListingEnabled, model.ListingDisabled, model.ListingArchived:
		return st, nil
	default:
		return "", errBadRequest("status 仅支持 enabled / disabled / archived")
	}
}

// normalizeAndValidateAdjust 复用 channel 既有的 Adjust 校验（token 长度 + events 形状），
// 并**返回规范化后的 token**：空串/纯空白 → nil（对应 DB NULL，语义「未绑定/解绑」），
// 与 channel 侧写入口径一致。此前只校验不取规范化结果，导致空串被原样落库为 ""（而非 NULL），
// 让下游按 IS NULL 判断「是否绑定」的消费者误判——这里修正为使用规范化结果。
func normalizeAndValidateAdjust(token *string, events model.AdjustEvents) (*string, error) {
	var normalized *string
	if token != nil {
		n, err := normalizeAdjustAppToken(*token)
		if err != nil {
			return nil, err
		}
		normalized = n
	}
	if len(events) > 0 {
		if err := validateAdjustEvents(map[string]string(events)); err != nil {
			return nil, err
		}
	}
	return normalized, nil
}

// normalizeCountries 把国家码去空白、转大写、去重，并拒绝被硬编码强制 A 面的国家（CN/US）。
//
// 拒绝而非静默丢弃：如果运营填了 US 却被我们悄悄删掉，他会以为「配了 US 用户能进 B」，
// 与实际行为（强制 A）背离。直接报错让他明确知道这两个国家不可能进 B 面。
func normalizeCountries(raw []string) ([]string, error) {
	seen := map[string]struct{}{}
	out := make([]string, 0, len(raw))
	for _, c := range raw {
		cc := strings.ToUpper(strings.TrimSpace(c))
		if cc == "" {
			continue
		}
		if len(cc) != 2 {
			return nil, errBadRequest(fmt.Sprintf("国家码 %q 非法（需 ISO-3166-1 两位字母，如 PH）", c))
		}
		if model.IsForcedACountry(cc) {
			return nil, errBadRequest(fmt.Sprintf("国家 %s 被强制走 A 面，不可加入白名单", cc))
		}
		if _, dup := seen[cc]; dup {
			continue
		}
		seen[cc] = struct{}{}
		out = append(out, cc)
	}
	return out, nil
}

// validateCIDRs 校验 CIDR 清单语法，允许「单个 IP」简写（无掩码）。空清单合法。
func validateCIDRs(raw []string, label string) error {
	for _, c := range raw {
		c = strings.TrimSpace(c)
		if c == "" {
			continue
		}
		if _, _, err := net.ParseCIDR(c); err == nil {
			continue
		}
		if net.ParseIP(c) != nil {
			continue
		}
		return errBadRequest(fmt.Sprintf("%s 含非法条目 %q（需 CIDR 如 1.2.3.0/24 或单个 IP）", label, c))
	}
	return nil
}

// trimNonEmpty 去空白并剔除空串，保序。
func trimNonEmpty(raw []string) []string {
	out := make([]string, 0, len(raw))
	for _, s := range raw {
		if t := strings.TrimSpace(s); t != "" {
			out = append(out, t)
		}
	}
	return out
}
