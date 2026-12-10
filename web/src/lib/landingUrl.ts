/**
 * 落地页链接与自定义附加参数（前端镜像，后端 server/internal/service/landing_url.go 为准）。
 *
 * 渠道包（APK 运行时拼）与上架包 B 面（服务端拼好下发）同一口径：
 *   配置的域名 URL（可带落地页路径 / 自带 query / fragment）
 *   + palcode=<PAL_CODE>（替换 URL 里已有的 palcode）
 *   + 附加参数（规范化后原样追加）。
 * 纯域名时补根路径「/」（历史口径 ${DOMAIN}/?palcode=X），带路径时不额外补斜杠。
 */

/** 去掉前导 ?/& 与空段，按输入顺序拆成 key=value 段。 */
export function splitExtraQuery(raw: string): string[] {
  return raw.trim().replace(/^[?&]+/, '').split('&').filter(Boolean);
}

/** RFC 3986 query 可直接出现的字符（与后端 isQueryChar 一致）。 */
const QUERY_CHAR = /[A-Za-z0-9\-._~!$'()*+,;=:@/?]/;

/**
 * 对一段做「最小转义」，与后端 escapeQuerySegment 同口径：合法字符原样保留，空格/中文/# 等转 %XX；
 * 已有的 %XX 保留，悬空 % 返回 null（后端会拒绝）。
 */
export function escapeQuerySegment(seg: string): string | null {
  let out = '';
  for (let i = 0; i < seg.length; i++) {
    const c = seg[i];
    if (c === '%') {
      if (!/^[0-9A-Fa-f]{2}$/.test(seg.slice(i + 1, i + 3))) return null;
      out += seg.slice(i, i + 3);
      i += 2;
    } else if (QUERY_CHAR.test(c)) {
      out += c;
    } else {
      // 代理对（emoji 等）要整体编码，单独编码半个会抛错。
      const cp = seg.codePointAt(i)!;
      const ch = String.fromCodePoint(cp);
      out += encodeURIComponent(ch);
      i += ch.length - 1;
    }
  }
  return out;
}

/** query 段解码后的参数名（+ 视作空格）；转义非法时按原样返回。 */
function queryParamName(seg: string): string {
  const rawKey = seg.split('=')[0].replace(/\+/g, ' ');
  try {
    return decodeURIComponent(rawKey);
  } catch {
    // %FF 之类非 UTF-8 序列：后端按字节放行，这里不拦，只按原样比较。
    return rawKey;
  }
}

/** 渠道附加参数禁止的参数名（与后端 channelReservedParams 一致）：由 App 自动追加。 */
export const CHANNEL_RESERVED_PARAMS: Record<string, string> = {
  appSource: '由 App 自动追加（BP 原始事件模式），手填会导致事件不上报',
};

/**
 * 附加参数轻量校验（与后端 normalizeExtraQuery 对齐，后端为准）。默认按渠道包口径。
 * @param label 错误提示里的字段名，如「附加参数」「B 面附加参数」
 * @param palcodeField 提示 palcode 应填写的字段名
 * @param reserved 额外禁止的参数名 → 原因（上架包传 {}）
 */
export function validateExtraQuery(
  raw: string,
  label = '附加参数',
  palcodeField = 'PAL_CODE',
  reserved: Record<string, string> = CHANNEL_RESERVED_PARAMS,
): string | null {
  for (const seg of splitExtraQuery(raw)) {
    const escaped = escapeQuerySegment(seg);
    if (escaped === null) return `${label}「${seg}」有误：% 后须跟两位十六进制（要表示 % 本身请写 %25）`;
    const key = queryParamName(escaped).trim();
    if (!key) return `${label}「${seg}」缺少参数名`;
    if (key.toLowerCase() === 'palcode') {
      return `${label}里不能再写 palcode，请填在「${palcodeField}」字段`;
    }
    for (const [name, why] of Object.entries(reserved)) {
      if (key.toLowerCase() === name.toLowerCase()) return `${label}里不能写 ${name}：${why}`;
    }
  }
  return null;
}

/** 拼最终落地页链接预览，口径同后端 buildLandingURL / APK buildLoadUrl。 */
/**
 * 去掉 URL 自带 query 里名字在 names（小写）中的参数：按解码后的名字、大小写不敏感匹配，其余原样保留。
 * 与后端 dropURLQueryParams 同口径 —— 只做上架包的品牌（WP）下发 B 面前剔除 palcode / pid。
 */
export function dropUrlQueryParams(url: string, names: string[]): string {
  const hashAt = url.indexOf('#');
  const fragment = hashAt >= 0 ? url.slice(hashAt) : '';
  const beforeHash = hashAt >= 0 ? url.slice(0, hashAt) : url;
  const queryAt = beforeHash.indexOf('?');
  if (queryAt < 0) return url;
  const query = beforeHash.slice(queryAt + 1);
  const kept = query
    .split('&')
    .filter((seg) => seg && !names.includes(queryParamName(seg).toLowerCase()))
    .join('&');
  if (kept === query) return url;
  return `${beforeHash.slice(0, queryAt)}${kept ? `?${kept}` : ''}${fragment}`;
}

export function previewLandingUrl(domain: string, palCode: string, extraQuery: string): string {
  const extra = splitExtraQuery(extraQuery).map((seg) => escapeQuerySegment(seg) ?? seg);
  const parts = [palCode ? `palcode=${encodeURIComponent(palCode)}` : '', ...extra].filter(Boolean);
  if (!parts.length) return domain;
  const hashAt = domain.indexOf('#');
  const fragment = hashAt >= 0 ? domain.slice(hashAt) : '';
  const beforeHash = hashAt >= 0 ? domain.slice(0, hashAt) : domain;
  const queryAt = beforeHash.indexOf('?');
  let base = queryAt >= 0 ? beforeHash.slice(0, queryAt) : beforeHash;
  const query = queryAt >= 0 ? beforeHash.slice(queryAt + 1) : '';
  // 纯域名（scheme://host[:port] 后无路径）补根路径。
  if (/^[a-z][a-z0-9+.-]*:\/\/[^/]+$/i.test(base)) base += '/';
  const kept = query
    .split('&')
    .filter(Boolean)
    // URL 自带的 palcode 由 PAL_CODE 字段替换。
    .filter((seg) => !(palCode && queryParamName(seg) === 'palcode'));
  return `${base}?${[...kept, ...parts].join('&')}${fragment}`;
}
