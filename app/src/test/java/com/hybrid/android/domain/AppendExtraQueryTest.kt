package com.hybrid.android.domain

import org.junit.Assert.assertEquals
import org.junit.Test

/** [appendExtraQuery]：推送 deeplink / 弹窗相对链接追加后台附加参数（纯 JVM，无 Android 依赖）。 */
class AppendExtraQueryTest {

    @Test
    fun `插在fragment之前 已有query用与号`() {
        assertEquals(
            "https://s.com/promo?palcode=9&channel=fb&lang=en",
            appendExtraQuery("https://s.com/promo?palcode=9", "channel=fb&lang=en"),
        )
        assertEquals(
            "https://s.com/p?a=1&palcode=9&channel=fb#top",
            appendExtraQuery("https://s.com/p?a=1&palcode=9#top", "channel=fb"),
        )
        assertEquals("https://s.com/p?channel=fb", appendExtraQuery("https://s.com/p", "?channel=fb"))
        assertEquals("https://s.com/p?channel=fb", appendExtraQuery("https://s.com/p?", "channel=fb"))
    }

    @Test
    fun `空参数原样返回 URL已带同名参数以URL为准`() {
        assertEquals("https://s.com/p?palcode=9", appendExtraQuery("https://s.com/p?palcode=9", ""))
        assertEquals(
            "https://s.com/p?channel=push&palcode=9&lang=en",
            appendExtraQuery("https://s.com/p?channel=push&palcode=9", "channel=fb&lang=en"),
        )
    }

    @Test
    fun `不允许覆盖palcode与appSource 已转义的原样保留`() {
        assertEquals(
            "https://s.com/p?palcode=9&tag=%E4%B8%AD&redirect=/h?x=1",
            appendExtraQuery("https://s.com/p?palcode=9", "palcode=evil&appSource=x&APPSOURCE=y&tag=%E4%B8%AD&redirect=/h?x=1"),
        )
    }
}
