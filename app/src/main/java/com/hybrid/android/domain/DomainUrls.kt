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

/** 同源判断、推送与弹窗链接使用站点 origin，不受渠道落地页路径影响。 */
internal fun domainOrigin(value: String): String = value.toHttpUrl().newBuilder()
    .encodedPath("/")
    .query(null)
    .fragment(null)
    .build()
    .toString()
    .removeSuffix("/")
