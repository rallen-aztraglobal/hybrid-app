package service

import (
	"errors"
	"fmt"
	"net/url"
	"strings"
)

// 落地页 URL 与自定义附加参数：渠道包（APK 运行时拼）与上架包 B 面（服务端拼好下发）共用同一口径。
//
// 最终链接 = 配置的域名 URL（可带落地页路径 / 自带 query / fragment）
//          + palcode=<PAL_CODE>（替换 URL 里已有的 palcode）
//          + 附加参数（规范化后的 query 串，原样追加）。
// 纯域名时补根路径「/」，即历史口径 ${DOMAIN}/?palcode=X；带路径时不额外补斜杠。

// extraQueryMaxLen 与 channel.extra_query / listing_app.extra_query 列宽一致。
const extraQueryMaxLen = 1024

// buildLandingURL 拼完整落地页链接，规则见文件头注释。
// extraQuery 须是 normalizeExtraQuery 规范化后的值（已转义、无前导 ?），此处原样拼接。
// palCode 与 extraQuery 都为空（历史行 AutoMigrate 默认空串）时原样返回域名，不产生悬空的 ?。
func buildLandingURL(domain, palCode, extraQuery string) string {
	parts := make([]string, 0, 2)
	if palCode != "" {
		parts = append(parts, "palcode="+url.QueryEscape(palCode))
	}
	if extraQuery != "" {
		parts = append(parts, extraQuery)
	}
	if len(parts) == 0 {
		return domain
	}
	u, err := url.Parse(domain)
	if err != nil {
		// 域名已过 domainutil 校验，理论不可达；兜底沿用历史拼法。
		return strings.TrimRight(domain, "/") + "/?" + strings.Join(parts, "&")
	}
	if u.Path == "" && u.RawPath == "" {
		u.Path = "/"
	}
	query := make([]string, 0, 4)
	for _, seg := range strings.Split(u.RawQuery, "&") {
		if seg == "" {
			continue
		}
		// URL 自带的 palcode 由 PAL_CODE 字段替换（与 APK 一致：按解码后的参数名识别）。
		if palCode != "" && queryParamName(seg) == "palcode" {
			continue
		}
		query = append(query, seg)
	}
	u.RawQuery = strings.Join(append(query, parts...), "&")
	u.ForceQuery = false
	return u.String()
}

// queryParamName 返回 query 段解码后的参数名；转义非法时按原样返回。
func queryParamName(seg string) string {
	rawKey, _, _ := strings.Cut(seg, "=")
	if key, err := url.QueryUnescape(rawKey); err == nil {
		return key
	}
	return rawKey
}

// normalizeExtraQuery 校验并规范化自定义附加参数。label 用于错误提示（如「附加参数」），
// palcodeField 是提示运营 palcode 应填写的字段名；reserved 是额外禁止的参数名（大小写不敏感），
// 值为禁止原因。
//
// 运营直接从 ? 开始手输（如 "?channel=fb&lang=en"），前导 ?/& 可有可无。规范化规则：
//   - 去空白与前导 ?，丢弃空段（"a=1&&b=2&" → "a=1&b=2"），保留运营输入的参数顺序；
//   - query 中合法的字符（含 / : = 等）原样保留，空格、中文、# 等非法字符按 UTF-8 转义，
//     保证下发的 URL 各端客户端都能直接解析；已有的 %XX 转义须合法，否则报错；
//   - 参数名不能为空，且不能是 palcode（大小写不敏感）——palcode 只由 PAL_CODE 字段提供，
//     重复出现时 web 取哪个值不确定。
//
// 空串合法，表示不加附加参数。
func normalizeExtraQuery(raw, label, palcodeField string, reserved map[string]string) (string, error) {
	s := strings.TrimLeft(strings.TrimSpace(raw), "?&")
	if s == "" {
		return "", nil
	}
	pairs := make([]string, 0, 4)
	for _, seg := range strings.Split(s, "&") {
		if seg == "" {
			continue
		}
		escaped, err := escapeQuerySegment(seg)
		if err != nil {
			return "", errBadRequest(fmt.Sprintf("%s %q 有误：%s", label, seg, err.Error()))
		}
		rawKey, _, _ := strings.Cut(escaped, "=")
		key, err := url.QueryUnescape(rawKey)
		if err != nil {
			return "", errBadRequest(fmt.Sprintf("%s %q 有误：参数名转义不合法", label, seg))
		}
		if strings.TrimSpace(key) == "" {
			return "", errBadRequest(fmt.Sprintf("%s %q 缺少参数名", label, seg))
		}
		if strings.EqualFold(strings.TrimSpace(key), "palcode") {
			return "", errBadRequest(fmt.Sprintf("%s里不能再写 palcode，请填在「%s」字段", label, palcodeField))
		}
		for name, why := range reserved {
			if strings.EqualFold(strings.TrimSpace(key), name) {
				return "", errBadRequest(fmt.Sprintf("%s里不能写 %s：%s", label, name, why))
			}
		}
		pairs = append(pairs, escaped)
	}
	out := strings.Join(pairs, "&")
	if len(out) > extraQueryMaxLen {
		return "", errBadRequest(fmt.Sprintf("%s过长（转义后 %d 字符，上限 %d）", label, len(out), extraQueryMaxLen))
	}
	return out, nil
}

// channelReservedParams 渠道附加参数里禁止出现的参数名：由 APK 自行追加，运营填了会顶掉 App 的值。
// appSource：BP 原始事件模式下 APK 追加 appSource=mktApp（H5 白名单值），URL 已带则不再追加
// （见 app/.../track/BpRawAdjustTracker.appendAppSource），填错会让 H5 一个事件都不发。
var channelReservedParams = map[string]string{
	"appSource": "由 App 自动追加（BP 原始事件模式），手填会导致事件不上报",
}

// normalizeChannelExtraQuery 校验并规范化渠道包的自定义附加参数，规则见 normalizeExtraQuery。
func normalizeChannelExtraQuery(raw string) (string, error) {
	return normalizeExtraQuery(raw, "附加参数", "PAL_CODE", channelReservedParams)
}

// escapeQuerySegment 对一个 key=value 段做「最小转义」：RFC 3986 query 允许的字符原样保留，
// 其余字节（空格、非 ASCII、# 等）转成 %XX；已有的 % 必须跟两位十六进制，否则报错。
// '&' 已被调用方用作分隔符，不会出现在 seg 中。
func escapeQuerySegment(seg string) (string, error) {
	const hex = "0123456789ABCDEF"
	var b strings.Builder
	for i := 0; i < len(seg); i++ {
		c := seg[i]
		switch {
		case c == '%':
			if i+2 >= len(seg) || !isHexDigit(seg[i+1]) || !isHexDigit(seg[i+2]) {
				return "", errors.New("% 后须跟两位十六进制（要表示 % 本身请写 %25）")
			}
			b.WriteString(seg[i : i+3])
			i += 2
		case isQueryChar(c):
			b.WriteByte(c)
		default:
			b.WriteByte('%')
			b.WriteByte(hex[c>>4])
			b.WriteByte(hex[c&0x0f])
		}
	}
	return b.String(), nil
}

// isQueryChar 判断字节是否属于 RFC 3986 query 可直接出现的字符（unreserved / sub-delims / : @ / ?）。
func isQueryChar(c byte) bool {
	switch {
	case 'a' <= c && c <= 'z', 'A' <= c && c <= 'Z', '0' <= c && c <= '9':
		return true
	}
	return strings.IndexByte("-._~!$'()*+,;=:@/?", c) >= 0
}

func isHexDigit(c byte) bool {
	return ('0' <= c && c <= '9') || ('a' <= c && c <= 'f') || ('A' <= c && c <= 'F')
}
