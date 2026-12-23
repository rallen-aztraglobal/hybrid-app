// B 面地址的两个纯函数：给服务端下发的地址补归因参数，以及推送相对路径拼回 B 面基址。
//
// 放成纯函数是为了能直接单测，不碰任何插件。

/// 归因参数名。与 Wave Play 前端约定（2026-12-09 定）：
/// - `af_id`：本次安装的 AppsFlyer ID。Wave Play 注册时按 App 用户上报，
///   ad-system 用它把注册、充值以 S2S 回传给 AppsFlyer，再由 AppsFlyer 转给广告平台；
/// - `af_campaign`：AppsFlyer 安装归因的 campaign。Wave Play 按末尾 `_P{代理ID}` 认代理。
const String afIdParam = 'af_id';
const String afCampaignParam = 'af_campaign';

/// 在 [url] 上追加 `af_id` / `af_campaign`。值为空的不加；地址里已有同名参数则替换。
/// 地址解析失败或没有可加的值时原样返回。
///
/// 按原始 query 串拼，**不解码再编码**：服务端下发的其余参数（含重复键）一个字节都不动；新加的值用
/// encodeComponent（空格 → `%20`、`+` → `%2B`）。不用 `replace(queryParameters:)`：它会把所有参数重新编码、
/// 空格编成 `+`，而 Wave Play 前端按字面 `+` 读（点击 ID 里的 `+` 是真加号），campaign 名就成了 `WP+Android`。
/// 从不抛异常 —— 少带归因也不能挡住 B 面。
String withAttribution(String url, {String? afId, String? afCampaign}) {
  final extra = <String, String>{
    if (afId != null && afId.trim().isNotEmpty) afIdParam: afId.trim(),
    if (afCampaign != null && afCampaign.trim().isNotEmpty)
      afCampaignParam: afCampaign.trim(),
  };
  if (extra.isEmpty) return url;
  try {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) return url;
    final segments = <String>[
      ..._segments(uri.query).where((s) => !extra.containsKey(_name(s))),
      for (final e in extra.entries) '${e.key}=${Uri.encodeComponent(e.value)}',
    ];
    return uri
        // 纯域名（服务端不带参数时原样下发）补根路径，与 `${DOMAIN}/?...` 口径一致。
        .replace(path: uri.path.isEmpty ? '/' : null, query: segments.join('&'))
        .toString();
  } catch (_) {
    return url;
  }
}

/// 推送里的相对路径 [path] 拼回 B 面基址 [base]，并**带上基址的参数**。
///
/// 只用 `Uri.resolve` 会把基址的 query 整段丢掉（RFC 3986：引用带 path 时 query 取引用的），
/// 推送点开的页面就没了 af_id / af_campaign 与服务端附加参数。这里补回：
/// 推送自带的同名参数优先，基址的只补缺。同样按原始 query 串拼，不重新编码。
///
/// 推送给的是别的主机的绝对地址时不补 —— 归因参数不往外站带。解析失败返回 null；
/// 合不了参数时退回只 resolve 的结果（即改动前的行为），不抛。
Uri? resolveAgainstBSide(Uri base, String path) {
  final Uri resolved;
  try {
    resolved = base.resolve(path);
  } catch (_) {
    return null;
  }
  if (base.query.isEmpty || resolved.host != base.host) return resolved;

  try {
    final own = _segments(resolved.query);
    final ownNames = own.map(_name).toSet();
    final merged = <String>[
      ..._segments(base.query).where((s) => !ownNames.contains(_name(s))),
      ...own,
    ];
    return resolved.replace(query: merged.join('&'));
  } catch (_) {
    return resolved;
  }
}

/// 原始 query 串按 `&` 切段，丢掉空段；各段原样，不解码。
List<String> _segments(String query) =>
    query.split('&').where((s) => s.isNotEmpty).toList();

/// 段的参数名（解码后）；转义不合法时用原样。
String _name(String segment) {
  final raw = segment.split('=').first;
  try {
    return Uri.decodeQueryComponent(raw);
  } catch (_) {
    return raw;
  }
}
