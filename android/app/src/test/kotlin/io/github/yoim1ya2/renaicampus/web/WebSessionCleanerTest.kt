package io.github.yoim1ya2.renaicampus.web

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class WebSessionCleanerTest {

    @Test
    fun extractsUniqueCookieNames() {
        val names = WebSessionCleaner.extractCookieNames(
            "JSESSIONID=abc123; route=r1; JSESSIONID=dup; empty=",
        )
        assertEquals(listOf("JSESSIONID", "route", "empty"), names)
    }

    @Test
    fun registrableParentDomainSkipsEduCnAndLocalhost() {
        assertEquals("taobao.com", WebSessionCleaner.registrableParentDomain("login.m.taobao.com"))
        assertEquals("yangkeduo.com", WebSessionCleaner.registrableParentDomain("mobile.yangkeduo.com"))
        assertNull(WebSessionCleaner.registrableParentDomain("jwgl.tjrac.edu.cn"))
        assertNull(WebSessionCleaner.registrableParentDomain("ykt.tjrac.edu.cn"))
        assertNull(WebSessionCleaner.registrableParentDomain("127.0.0.1"))
        assertNull(WebSessionCleaner.registrableParentDomain("localhost"))
    }

    @Test
    fun academicPortalExpirationDoesNotTouchCampusParentDomain() {
        val cmds = WebSessionCleaner.buildExpirationCommands(
            scheme = "http",
            host = "jwgl.tjrac.edu.cn",
            rawCookieHeader = "JSESSIONID=abc; route=xyz",
            paths = listOf("/", "/jwglxt", "/jwglxt/"),
            includeParentDomain = false,
        )

        assertTrue(cmds.isNotEmpty())
        assertTrue(cmds.all { it.originUrl == "http://jwgl.tjrac.edu.cn" })
        assertTrue(cmds.any { it.header.contains("JSESSIONID=;") && it.header.contains("Path=/jwglxt") })
        assertTrue(cmds.any { it.header.contains("route=;") && it.header.contains("Domain=jwgl.tjrac.edu.cn") })
        assertFalse(cmds.any { it.header.contains("Domain=.tjrac.edu.cn") || it.header.contains("Domain=tjrac.edu.cn") })
        assertFalse(cmds.any { it.header.contains("ykt.tjrac.edu.cn") })
    }

    @Test
    fun ecommerceExpirationIncludesParentDomain() {
        val cmds = WebSessionCleaner.buildExpirationCommands(
            scheme = "https",
            host = "login.m.taobao.com",
            rawCookieHeader = "cookie2=val; unb=123",
            includeParentDomain = true,
        )

        assertTrue(cmds.any { it.header.contains("cookie2=;") && it.header.contains("Domain=.taobao.com") })
        assertTrue(cmds.any { it.header.contains("unb=;") && it.header.contains("Domain=login.m.taobao.com") })
    }
}
