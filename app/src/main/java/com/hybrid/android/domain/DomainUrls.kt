package com.hybrid.android.domain

import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull

/** 只去掉纯域名的根斜杠，落地页路径的尾斜杠、query 和 fragment 原样保留。 */
internal fun normalizeDomainUrl(value: String): String {
    val url = value.toHttpUrlOrNull() ?: return value
    return if (url.encodedPath == "/" && url.query == null && url.fragment == null) {
        value.removeSuffix("/")
    } else value
}

/**
 * 命中域名后的加载 URL：配置的完整 URL（可带落地页路径）+ `palcode`（替换 URL 里已有的）+ 后台附加参数。
 * 口径与服务端 `buildLandingURL`（上架包 B 面）一致：纯域名补根路径 `/`，带路径不额外补斜杠，fragment 留在最后。
 *
 * @param extraQuery 运行时配置下发的附加参数（服务端已规范化转义的 query 串，无前导 `?`；空 = 无）。
 */
internal fun buildLoadUrl(domain: String, palCode: String, extraQuery: String): String {
    val target = domain.toHttpUrl()
    val withPalcode = target.newBuilder()
        .apply {
            // OkHttp 按编码后的名称删除；先按解码值识别，再移除每种原始写法。
            target.encodedQuery?.split('&')?.forEachIndexed { index, parameter ->
                if (target.queryParameterName(index) == "palcode") {
                    removeAllEncodedQueryParameters(parameter.substringBefore('='))
                }
            }
        }
        .addQueryParameter("palcode", palCode)
        .build()
    // 附加参数已由服务端规范化转义：整段追加到 encodedQuery，值里的 = / ? 等保持原样
    // （逐个 addEncodedQueryParameter 会把值里的 = 转成 %3D，与服务端拼法不一致）。
    // palcode / appSource 由 App 提供（服务端已拦，此处再防一道）。
    val extra = extraSegments(extraQuery)
    if (extra.isEmpty()) return withPalcode.toString()
    return withPalcode.newBuilder()
        .encodedQuery((listOfNotNull(withPalcode.encodedQuery) + extra).joinToString("&"))
        .build()
        .toString()
}

/**
 * 给站内其它入口（推送 deeplink、弹窗相对链接）的 URL 追加后台附加参数，与首屏加载带同一组参数。
 * 纯字符串追加（插在 fragment 之前），不改动 [url] 已有部分；URL 已带的同名参数以 URL 为准、不重复追加。
 */
internal fun appendExtraQuery(url: String, extraQuery: String): String {
    val hashIdx = url.indexOf('#')
    val base = if (hashIdx >= 0) url.substring(0, hashIdx) else url
    val fragment = if (hashIdx >= 0) url.substring(hashIdx) else ""
    val existing = base.substringAfter('?', "").split('&').filter(String::isNotEmpty)
        .map { decodedQueryName(it.substringBefore('=')) }.toSet()
    val extra = extraSegments(extraQuery).filter { decodedQueryName(it.substringBefore('=')) !in existing }
    if (extra.isEmpty()) return url
    val sep = when {
        '?' !in base -> "?"
        base.endsWith('?') || base.endsWith('&') -> ""
        else -> "&"
    }
    return base + sep + extra.joinToString("&") + fragment
}

/** 拆附加参数段，剔除空段与 App 自行提供的参数（palcode / appSource）。 */
private fun extraSegments(extraQuery: String): List<String> =
    extraQuery.trimStart('?', '&').split('&').filter { seg ->
        val name = seg.substringBefore('=')
        name.isNotEmpty() && decodedQueryName(name).let { it != "palcode" && !it.equals("appSource", ignoreCase = true) }
    }

/** 按 OkHttp 的口径解码 query 参数名（`+` 视作空格），用于识别 palcode。 */
private fun decodedQueryName(encodedName: String): String =
    "https://x/?$encodedName".toHttpUrlOrNull()?.queryParameterName(0) ?: encodedName

/** 同源判断、推送与弹窗链接使用站点 origin，不受渠道落地页路径影响。 */
internal fun domainOrigin(value: String): String = value.toHttpUrl().newBuilder()
    .encodedPath("/")
    .query(null)
    .fragment(null)
    .build()
    .toString()
    .removeSuffix("/")
