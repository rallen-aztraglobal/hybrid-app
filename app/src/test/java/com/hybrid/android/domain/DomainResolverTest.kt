package com.hybrid.android.domain

import kotlinx.coroutines.test.runTest
import okhttp3.HttpUrl.Companion.toHttpUrl
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/**
 * 整条状态机（STEP0~3）的 JVM 单测，覆盖 brief 要求的三场景：
 *  - 断网（STEP0 闸门）→ NoNetwork，且绝不碰任何域名。
 *  - 被封但有网（域名全挂 + 中立探针通）→ ServiceDown(B)，且上报告警。
 *  - 全挂且本机无网（域名全挂 + 中立探针不通）→ NoNetwork(A)，不归咎域名。
 * 另测 STEP2「最先命中」与「不乱换」关键不变量。
 *
 * 用 Robolectric 运行：DomainResolver 内部调 android.util.Log，纯 JVM 桩会抛 not-mocked，
 * Robolectric 提供真实 Log 实现。状态机其余依赖（探测/存储/网络闸门）全用注入替身，不碰真实网络。
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class DomainResolverTest {

    private fun store(
        cached: DomainConfig? = DomainConfig(
            listOf("https://main.com", "https://b1.com", "https://b2.com"), "/healthz"
        ),
        bootstrap: BootstrapConfig? = BootstrapConfig(
            brand = "ap",
            appId = "com.arenaplus.ap01018",
            palcode = "palX",
            configUrl = "https://cfg.example/api/app/config",
            probePath = "/healthz",
            defaultDomains = listOf("https://boot.com"),
        ),
    ) = object : ConfigStore {
        var cachedV = cached
        override fun readCachedConfig() = cachedV
        override fun writeCachedConfig(config: DomainConfig) { cachedV = config }
        override fun readBootstrap() = bootstrap
    }

    /** 可编排的探测替身。 */
    private open class FakeProber(
        val hitDomain: String? = null,
        val neutralUp: Boolean = false,
        val runtime: DomainConfig? = null,
    ) : DomainProber(brand = "ap") {
        var reported = false
        var fetchCalled = false
        var fetchedAppId: String? = null
        var reportedAppId: String? = null
        var probedDomains = mutableListOf<String>()
        override fun fetchRuntimeConfig(configUrl: String, appId: String, fallbackProbePath: String): DomainConfig? {
            fetchCalled = true
            fetchedAppId = appId
            return runtime
        }
        override fun probe(domain: String, probePath: String): ProbeError {
            probedDomains += domain
            return if (domain == hitDomain) ProbeError.HIT else ProbeError.TIMEOUT
        }
        override fun neutralInternetReachable() = neutralUp
        override fun reportAllDomainsDown(configUrl: String, appId: String, domains: List<String>) {
            reported = true
            reportedAppId = appId
        }
    }

    private fun resolver(
        gate: Boolean,
        prober: DomainProber,
        store: ConfigStore = store(),
        appId: String = "com.arenaplus.ap01018",
        palCode: String = "palX",
    ) = DomainResolver(
        appId = appId,
        palCode = palCode,
        store = store,
        prober = prober,
        networkGate = { gate },
        configUrl = "https://cfg.example/api/app/config",
        bootstrapAppId = "com.arenaplus.ap01018",
    )

    @Test
    fun `STEP0 断网直接 NoNetwork 且不碰域名`() = runTest {
        val prober = FakeProber()
        val r = resolver(gate = false, prober = prober).resolve()
        assertEquals(ResolveResult.NoNetwork, r)
        // 闸门挡住：完全不拉取、不探测（这是「不乱换」的第一道保险）
        assertTrue(!prober.fetchCalled)
        assertTrue(prober.probedDomains.isEmpty())
    }

    @Test
    fun `STEP2 主域名命中即加载 拼接 palcode`() = runTest {
        val prober = FakeProber(hitDomain = "https://main.com")
        val r = resolver(gate = true, prober = prober).resolve()
        assertTrue(r is ResolveResult.Loadable)
        r as ResolveResult.Loadable
        assertEquals("https://main.com", r.domain)
        assertEquals("https://main.com/?palcode=palX", r.url)
    }

    @Test
    fun `自定义URL保留路径并在原地址添加palcode 同源域名不含路径`() = runTest {
        for ((target, expected) in listOf(
            "https://www.bingoplus.com/gc/strategy-user" to "https://www.bingoplus.com/gc/strategy-user?palcode=palX",
            "https://www.bingoplus.com/GC/Strategy-User/" to "https://www.bingoplus.com/GC/Strategy-User/?palcode=palX",
            "https://www.bingoplus.com/gc/user%2Fvip?source=app&palcode=old#guide" to "https://www.bingoplus.com/gc/user%2Fvip?source=app&palcode=palX#guide",
        )) {
            val config = DomainConfig(listOf(target), "/healthz")
            val prober = FakeProber(hitDomain = target, runtime = config)
            val st = store()
            val result = resolver(gate = true, prober = prober, store = st).resolve() as ResolveResult.Loadable
            assertEquals(expected, result.url)
            assertEquals("https://www.bingoplus.com", result.domain)
            assertEquals(listOf(target), st.readCachedConfig()?.domains)
        }
    }

    @Test
    fun `替换全部编码及普通palcode并保留其它参数原始编码`() = runTest {
        for (encodedName in listOf(
            "%70alcode", "pal%63ode", "%70%61%6C%63%6F%64%65", "%70%61%6c%63%6f%64%65",
        )) {
            val target = "https://main.com/gc/user%2Fvip/?source=a%2Fb&$encodedName=old&palcode=older" +
                "&$encodedName&source=other+value&%2570alcode=keep#guide?palcode=fragment"
            val config = DomainConfig(listOf(target), "/healthz")
            val prober = FakeProber(hitDomain = target, runtime = config)
            val result = resolver(gate = true, prober = prober).resolve() as ResolveResult.Loadable

            assertEquals(
                "https://main.com/gc/user%2Fvip/?source=a%2Fb&source=other+value&%2570alcode=keep" +
                    "&palcode=palX#guide?palcode=fragment",
                result.url,
            )
            assertEquals(listOf("palX"), result.url.toHttpUrl().queryParameterValues("palcode"))
        }
    }

    @Test
    fun `附加参数拼在palcode之后 路径与fragment保留`() = runTest {
        for ((target, expected) in listOf(
            "https://main.com" to "https://main.com/?palcode=palX&channel=fb&lang=en",
            "https://www.bingoplus.com/gc/strategy-user?source=app&palcode=old#guide" to
                "https://www.bingoplus.com/gc/strategy-user?source=app&palcode=palX&channel=fb&lang=en#guide",
        )) {
            val config = DomainConfig(listOf(target), "/healthz", extraQuery = "channel=fb&lang=en")
            val prober = FakeProber(hitDomain = target, runtime = config)
            val st = store()
            val result = resolver(gate = true, prober = prober, store = st).resolve() as ResolveResult.Loadable
            assertEquals(expected, result.url)
            // 推送 / 弹窗复用同一组附加参数。
            assertEquals("channel=fb&lang=en", result.extraQuery)
            // 附加参数随运行时配置写进缓存，下次拉取失败也能带上。
            assertEquals("channel=fb&lang=en", st.readCachedConfig()?.extraQuery)
        }
    }

    @Test
    fun `附加参数已转义原样保留 不重复编码 也不允许覆盖palcode`() = runTest {
        val config = DomainConfig(
            listOf("https://main.com"), "/healthz",
            extraQuery = "tag=%E4%B8%AD%E6%96%87&name=a%20b&redirect=/home?x=1&flag&palcode=evil&pal%63ode=evil2",
        )
        val prober = FakeProber(hitDomain = "https://main.com", runtime = config)
        val result = resolver(gate = true, prober = prober).resolve() as ResolveResult.Loadable
        assertEquals(
            "https://main.com/?palcode=palX&tag=%E4%B8%AD%E6%96%87&name=a%20b&redirect=/home?x=1&flag",
            result.url,
        )
        assertEquals(listOf("palX"), result.url.toHttpUrl().queryParameterValues("palcode"))
    }

    @Test
    fun `缓存与bootstrap兜底同样带各自来源的附加参数`() = runTest {
        // 拉取失败 → 缓存（带参数）
        val cachedStore = store(cached = DomainConfig(listOf("https://main.com"), "/healthz", extraQuery = "from=cache"))
        val fromCache = resolver(gate = true, prober = FakeProber(hitDomain = "https://main.com"), store = cachedStore)
            .resolve() as ResolveResult.Loadable
        assertEquals("https://main.com/?palcode=palX&from=cache", fromCache.url)

        // 从未成功 → bootstrap（带编译期参数）
        val bootStore = store(
            cached = null,
            bootstrap = BootstrapConfig(
                brand = "ap", appId = "com.arenaplus.ap01018", palcode = "palX",
                configUrl = "https://cfg.example/api/app/config", probePath = "/healthz",
                defaultDomains = listOf("https://boot.com"), extraQuery = "from=boot",
            ),
        )
        val fromBoot = resolver(gate = true, prober = FakeProber(hitDomain = "https://boot.com"), store = bootStore)
            .resolve() as ResolveResult.Loadable
        assertEquals("https://boot.com/?palcode=palX&from=boot", fromBoot.url)
    }

    @Test
    fun `ADR-0009 拉配置用 appId 加载 URL 仍用 palcode`() = runTest {
        val prober = FakeProber(hitDomain = "https://main.com")
        val r = resolver(
            gate = true, prober = prober,
            appId = "com.arenaplus.ap01018", palCode = "palX",
        ).resolve()
        // 解析键 = applicationId（appId），不是 palcode
        assertEquals("com.arenaplus.ap01018", prober.fetchedAppId)
        // 加载 URL 仍用 PAL_CODE 拼 /?palcode=
        assertEquals("https://main.com/?palcode=palX", (r as ResolveResult.Loadable).url)
    }

    @Test
    fun `STEP2 主域名挂 备用命中`() = runTest {
        val prober = FakeProber(hitDomain = "https://b2.com")
        val st = store()
        val r = resolver(gate = true, prober = prober, store = st).resolve()
        assertTrue(r is ResolveResult.Loadable)
        assertEquals("https://b2.com", (r as ResolveResult.Loadable).domain)
        // 主域名 main 先探（未命中）→ 备用并发 failover 命中 b2
        assertTrue(prober.probedDomains.contains("https://main.com"))
    }

    @Test
    fun `被封但有网 全挂且中立探针通 判 ServiceDown 并上报`() = runTest {
        val prober = FakeProber(hitDomain = null, neutralUp = true)
        val r = resolver(gate = true, prober = prober).resolve()
        assertEquals(ResolveResult.ServiceDown, r)
        assertTrue("应上报告警", prober.reported)
        // ADR-0009：告警以 appId 标识渠道
        assertEquals("com.arenaplus.ap01018", prober.reportedAppId)
    }

    @Test
    fun `全挂且本机无网 中立探针不通 判 NoNetwork 不上报`() = runTest {
        val prober = FakeProber(hitDomain = null, neutralUp = false)
        val r = resolver(gate = true, prober = prober).resolve()
        assertEquals(ResolveResult.NoNetwork, r)
        assertTrue("不应归咎域名上报", !prober.reported)
    }

    @Test
    fun `实时拉取成功 用新清单并命中新域名`() = runTest {
        val fresh = DomainConfig(listOf("https://fresh.com"), "/healthz")
        val prober = FakeProber(hitDomain = "https://fresh.com", runtime = fresh)
        val st = store()
        val r = resolver(gate = true, prober = prober, store = st).resolve()
        assertTrue(r is ResolveResult.Loadable)
        assertEquals("https://fresh.com", (r as ResolveResult.Loadable).domain)
        // 成功拉取即写缓存（兜底自更新）
        assertEquals(listOf("https://fresh.com"), st.readCachedConfig()?.domains)
    }

    @Test
    fun `STEP1 无任何来源 走中立探针裁决`() = runTest {
        val prober = FakeProber(neutralUp = true)
        val emptyStore = store(cached = null, bootstrap = null)
        val r = resolver(gate = true, prober = prober, store = emptyStore).resolve()
        // 无候选域名，但中立探针通 → 视为服务问题
        assertEquals(ResolveResult.ServiceDown, r)
    }
}
