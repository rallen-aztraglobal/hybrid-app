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
    // palcode 只能由 PAL_CODE 提供（服务端已拦，此处再防一道）。
    val extra = extraQuery.trimStart('?', '&').split('&')
        .filter { it.isNotEmpty() && it.substringBefore('=').let { n -> n.isNotEmpty() && decodedQueryName(n) != "palcode" } }
    if (extra.isEmpty()) return withPalcode.toString()
    return withPalcode.newBuilder()
        .encodedQuery((listOfNotNull(withPalcode.encodedQuery) + extra).joinToString("&"))
        .build()
        .toString()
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
