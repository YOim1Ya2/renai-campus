package io.github.yoim1ya2.renaicampus.water

import android.content.SharedPreferences
import java.util.Base64
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class WaterCodePrefsTest {
    private companion object {
        const val FAKE_UNION_ID = "1234567890123456789"
        const val EXPECTED_GET_CODE_V2 =
            "https://open.xiaofubao.com/routeauth/auth/route/ua/authorize/getCodeV2" +
                "?ymAppId=2402536380937764865" +
                "&callbackUrl=https%3A%2F%2Fykt.tjrac.edu.cn%2Fuias%2Fauthentication%2Findex%2Feschool%2Fcallback%3FappEnvIp%3Dhttp%253A%252F%252Fykt.tjrac.edu.cn%252Fuwc_webapp%252F%2523%252Fhome%26appId%3D615c5336e3784f70826cf65f8e1d5fde" +
                "&authType=2" +
                "&authAppid=16314038" +
                "&unionid=$FAKE_UNION_ID"

        fun fakeJwtWithExpSeconds(expSeconds: Long): String {
            val encoder = Base64.getUrlEncoder().withoutPadding()
            val header = encoder.encodeToString("""{"alg":"HS256","typ":"JWT"}""".toByteArray(Charsets.UTF_8))
            val payload = encoder.encodeToString("""{"exp":$expSeconds,"sub":"demo"}""".toByteArray(Charsets.UTF_8))
            return "$header.$payload.sig"
        }
    }

    @Test
    fun authorizeUrlsWithMixedCaseSchemesConvertToExactGetCodeV2PrimaryEntry() {
        val inputs = listOf(
            "  Http://ykt.tjrac.edu.cn/uias/eschool/authorize/url?unionid=$FAKE_UNION_ID  ",
            "http://ykt.tjrac.edu.cn/uias/eschool/authorize/url/?appId=demo&unionid=$FAKE_UNION_ID&extra=1",
            "https://YKT.TJRAC.EDU.CN/uias/eschool/authorize/url?unionid=$FAKE_UNION_ID",
            "HTTPS://ykt.tjrac.edu.cn/uias/eschool/authorize/url/?unionid=$FAKE_UNION_ID",
        )

        for (raw in inputs) {
            val prefs = WaterCodePrefs(InMemorySharedPreferences())
            assertTrue("Expected saveUrl to succeed for: $raw", prefs.saveUrl(raw))
            assertEquals(EXPECTED_GET_CODE_V2, prefs.getUrl())
            assertNull("Converted getCodeV2 must not be stored in temporary UWC cache", prefs.getCachedUwcEntryUrl())
            assertTrue(WaterCodePrefs.isStrictAuthExchangeEntryUrl(prefs.getUrl()))
        }
    }

    @Test
    fun authorizeUrlsWithMissingOrInvalidUnionIdAreRejectedWithoutOverwritingPrimary() {
        val prefs = WaterCodePrefs(InMemorySharedPreferences())
        assertTrue(prefs.saveUrl(EXPECTED_GET_CODE_V2))

        val invalidInputs = listOf(
            "Http://ykt.tjrac.edu.cn/uias/eschool/authorize/url",
            "http://ykt.tjrac.edu.cn/uias/eschool/authorize/url?appId=demo",
            "https://ykt.tjrac.edu.cn/uias/eschool/authorize/url?unionid=",
            "Http://ykt.tjrac.edu.cn/uias/eschool/authorize/url?unionid=12345",
            "http://ykt.tjrac.edu.cn/uias/eschool/authorize/url?unionid=12345abc678",
            "https://ykt.tjrac.edu.cn/uias/eschool/authorize/url?unionid=123456789012345678901234567890123",
            "Http://ykt.tjrac.edu.cn/uias/eschool/authorize/url/?unionid=123456%20789",
        )

        for (raw in invalidInputs) {
            assertFalse("Expected invalid authorize URL to be rejected: $raw", prefs.saveUrl(raw))
            assertEquals(EXPECTED_GET_CODE_V2, prefs.getUrl())
        }
    }

    @Test
    fun directGetCodeV2UrlRemainsBackwardCompatible() {
        val prefs = WaterCodePrefs(InMemorySharedPreferences())
        assertTrue(prefs.saveUrl("  $EXPECTED_GET_CODE_V2  "))
        assertEquals(EXPECTED_GET_CODE_V2, prefs.getUrl())
        assertEquals(EXPECTED_GET_CODE_V2, prefs.getEffectiveEntryUrl())
    }

    @Test
    fun uwcShortLinkWritesOnlyToCacheAndNeverOverwritesPrimaryEntry() {
        val nowMs = 1_800_000_000_000L
        val futureExpSec = (nowMs / 1000L) + 3600L
        val uwcShortLink = "http://ykt.tjrac.edu.cn/uwc_webapp/#/home?token=${fakeJwtWithExpSeconds(futureExpSec)}"

        // Case 1: primary getCodeV2 already exists -> saving uwc short link must never overwrite primary.
        val withPrimary = WaterCodePrefs(InMemorySharedPreferences())
        assertTrue(withPrimary.saveUrl(EXPECTED_GET_CODE_V2))
        assertTrue(withPrimary.saveUrl(uwcShortLink))
        assertEquals(EXPECTED_GET_CODE_V2, withPrimary.getUrl())
        assertEquals(uwcShortLink, withPrimary.getCachedUwcEntryUrl())
        assertEquals(uwcShortLink, withPrimary.getUsableCachedEntryUrl(nowMs))

        // Case 2: direct cache write also leaves primary intact.
        assertTrue(withPrimary.saveCachedUwcEntryUrl(uwcShortLink, nowMs))
        assertEquals(EXPECTED_GET_CODE_V2, withPrimary.getUrl())
        assertEquals(uwcShortLink, withPrimary.getCachedUwcEntryUrl())

        // Case 3: no primary yet -> uwc short link still writes only to cache and works via effective entry.
        val withoutPrimary = WaterCodePrefs(InMemorySharedPreferences())
        assertTrue(withoutPrimary.saveUrl(uwcShortLink))
        assertNull(withoutPrimary.getUrl())
        assertEquals(uwcShortLink, withoutPrimary.getCachedUwcEntryUrl())
        assertEquals(uwcShortLink, withoutPrimary.getEffectiveEntryUrl(nowMs))
    }

    @Test
    fun sanitizedDiagnosticsNeverExposeUnionIdOrQuery() {
        val rawAuthorize = "Http://ykt.tjrac.edu.cn/uias/eschool/authorize/url?appId=demo&unionid=$FAKE_UNION_ID"
        val authSanitized = WaterDiagnostics.sanitizeLocation(rawAuthorize)
        assertNotNull(authSanitized)
        assertEquals("http", authSanitized!!.scheme)
        assertEquals("ykt.tjrac.edu.cn", authSanitized.host)
        assertFalse(authSanitized.toString().contains(FAKE_UNION_ID))
        assertFalse(authSanitized.toString().contains("unionid"))
        assertFalse(authSanitized.toString().contains("?"))

        val exchangeSanitized = WaterDiagnostics.sanitizeLocation(EXPECTED_GET_CODE_V2)
        assertNotNull(exchangeSanitized)
        assertEquals("https", exchangeSanitized!!.scheme)
        assertEquals("open.xiaofubao.com", exchangeSanitized.host)
        assertEquals("/routeauth/auth/route/ua/authorize/getCodeV2", exchangeSanitized.path)
        assertFalse(exchangeSanitized.toString().contains(FAKE_UNION_ID))
        assertFalse(exchangeSanitized.toString().contains("unionid"))
        assertFalse(exchangeSanitized.toString().contains("callbackUrl"))
        assertFalse(exchangeSanitized.toString().contains("?"))

        val snippet = WaterDiagnostics.sanitizePageSnippet(
            "unionid=$FAKE_UNION_ID token=secret123 缺少必要参数",
        )
        assertFalse(snippet.contains(FAKE_UNION_ID))
        assertFalse(snippet.contains("unionid"))
        assertFalse(snippet.contains("secret"))
        assertTrue(snippet.contains("缺少必要参数"))
    }

    private class InMemorySharedPreferences : SharedPreferences {
        private val data = LinkedHashMap<String, Any?>()

        override fun getAll(): MutableMap<String, *> = LinkedHashMap(data)
        override fun getString(key: String?, defValue: String?): String? = data[key] as? String ?: defValue
        override fun getStringSet(key: String?, defValues: MutableSet<String>?): MutableSet<String>? = defValues
        override fun getInt(key: String?, defValue: Int): Int = data[key] as? Int ?: defValue
        override fun getLong(key: String?, defValue: Long): Long = data[key] as? Long ?: defValue
        override fun getFloat(key: String?, defValue: Float): Float = data[key] as? Float ?: defValue
        override fun getBoolean(key: String?, defValue: Boolean): Boolean = data[key] as? Boolean ?: defValue
        override fun contains(key: String?): Boolean = data.containsKey(key)
        override fun registerOnSharedPreferenceChangeListener(listener: SharedPreferences.OnSharedPreferenceChangeListener?) {}
        override fun unregisterOnSharedPreferenceChangeListener(listener: SharedPreferences.OnSharedPreferenceChangeListener?) {}

        override fun edit(): SharedPreferences.Editor = object : SharedPreferences.Editor {
            private val updates = LinkedHashMap<String, Any?>()
            private val removals = LinkedHashSet<String>()
            private var clearAll = false

            override fun putString(key: String?, value: String?): SharedPreferences.Editor = apply {
                if (key != null) {
                    removals.remove(key)
                    updates[key] = value
                }
            }

            override fun putStringSet(key: String?, values: MutableSet<String>?): SharedPreferences.Editor = this

            override fun putInt(key: String?, value: Int): SharedPreferences.Editor = apply {
                if (key != null) {
                    removals.remove(key)
                    updates[key] = value
                }
            }

            override fun putLong(key: String?, value: Long): SharedPreferences.Editor = apply {
                if (key != null) {
                    removals.remove(key)
                    updates[key] = value
                }
            }

            override fun putFloat(key: String?, value: Float): SharedPreferences.Editor = apply {
                if (key != null) {
                    removals.remove(key)
                    updates[key] = value
                }
            }

            override fun putBoolean(key: String?, value: Boolean): SharedPreferences.Editor = apply {
                if (key != null) {
                    removals.remove(key)
                    updates[key] = value
                }
            }

            override fun remove(key: String?): SharedPreferences.Editor = apply {
                if (key != null) {
                    updates.remove(key)
                    removals.add(key)
                }
            }

            override fun clear(): SharedPreferences.Editor = apply {
                clearAll = true
                updates.clear()
                removals.clear()
            }

            override fun commit(): Boolean {
                apply()
                return true
            }

            override fun apply() {
                if (clearAll) data.clear()
                for (key in removals) data.remove(key)
                data.putAll(updates)
            }
        }
    }
}
