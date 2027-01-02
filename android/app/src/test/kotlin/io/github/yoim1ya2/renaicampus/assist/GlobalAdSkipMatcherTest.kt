package io.github.yoim1ya2.renaicampus.assist

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class GlobalAdSkipMatcherTest {

    @Test
    fun matchesPrimaryKeywordsAndCountdownVariants() {
        assertEquals("text:skip_cn", GlobalAdSkipMatcher.matchTextAndDesc("跳过", "")?.rule)
        assertEquals("text:skip_ad", GlobalAdSkipMatcher.matchTextAndDesc("跳过广告", "")?.rule)
        assertEquals("text:close_ad", GlobalAdSkipMatcher.matchTextAndDesc("关闭广告", "")?.rule)
        assertEquals("text:skip_en", GlobalAdSkipMatcher.matchTextAndDesc("skip", "")?.rule)
        assertEquals("text:skip_en", GlobalAdSkipMatcher.matchTextAndDesc(" SKIP ", "")?.rule)
        assertEquals("text:skip_cn", GlobalAdSkipMatcher.matchTextAndDesc("跳过 3", "")?.rule)
        assertEquals("text:skip_cn", GlobalAdSkipMatcher.matchTextAndDesc("3s 跳过", "")?.rule)
        assertEquals("text:skip_cn", GlobalAdSkipMatcher.matchTextAndDesc("3 秒后跳过", "")?.rule)
        assertEquals("text:skip_cn", GlobalAdSkipMatcher.matchTextAndDesc("跳过 | 3s", "")?.rule)
        assertEquals("text:skip_ad", GlobalAdSkipMatcher.matchTextAndDesc("3s 跳过广告", "")?.rule)
        assertEquals("text:skip_en", GlobalAdSkipMatcher.matchTextAndDesc("skip 5", "")?.rule)
        assertEquals("text:skip_en", GlobalAdSkipMatcher.matchTextAndDesc("5s skip", "")?.rule)
        assertEquals("desc:skip_cn", GlobalAdSkipMatcher.matchTextAndDesc("", "跳过 3")?.rule)
        assertEquals("desc:skip_en", GlobalAdSkipMatcher.matchTextAndDesc("", "Skip 5")?.rule)
        assertEquals("text:skip_cn", GlobalAdSkipMatcher.matchTextAndDesc("跳过 >", "")?.rule)
    }

    @Test
    fun prioritizesSkipAdAndTextOverGenericDesc() {
        val r1 = GlobalAdSkipMatcher.matchTextAndDesc("跳过", "跳过广告")
        assertNotNull(r1)
        assertEquals("desc:skip_ad", r1?.rule)

        val r2 = GlobalAdSkipMatcher.matchTextAndDesc("跳过", "跳过")
        assertNotNull(r2)
        assertEquals("text:skip_cn", r2?.rule)
    }

    @Test
    fun rejectsLongTextAndNonSkipPhrases() {
        assertNull(GlobalAdSkipMatcher.matchTextAndDesc("跳过广告，查看详情", ""))
        assertNull(GlobalAdSkipMatcher.matchTextAndDesc("跳过广告点击进入主页", ""))
        assertNull(GlobalAdSkipMatcher.matchTextAndDesc("跳过本步骤", ""))
        assertNull(GlobalAdSkipMatcher.matchTextAndDesc("跳过登录", ""))
        assertNull(GlobalAdSkipMatcher.matchTextAndDesc("跳过教程", ""))
        assertNull(GlobalAdSkipMatcher.matchTextAndDesc("如何关闭广告", ""))
        assertNull(GlobalAdSkipMatcher.matchTextAndDesc("3", ""))
        assertNull(GlobalAdSkipMatcher.matchTextAndDesc("广告", ""))
        assertNull(GlobalAdSkipMatcher.matchTextAndDesc("   ", "   "))
    }

    @Test
    fun checksAreaWithinQuarterOfScreen() {
        assertTrue(GlobalAdSkipMatcher.isAreaWithinQuarter(180, 90, 1080, 2400))
        // Exactly 1/4 of screen
        assertTrue(GlobalAdSkipMatcher.isAreaWithinQuarter(540, 1200, 1080, 2400))
        // Slightly over 1/4 of screen
        assertFalse(GlobalAdSkipMatcher.isAreaWithinQuarter(541, 1200, 1080, 2400))
        // Fullscreen ad image
        assertFalse(GlobalAdSkipMatcher.isAreaWithinQuarter(1080, 2400, 1080, 2400))
        // Invalid dimensions
        assertFalse(GlobalAdSkipMatcher.isAreaWithinQuarter(0, 80, 1080, 2400))
        assertFalse(GlobalAdSkipMatcher.isAreaWithinQuarter(80, -1, 1080, 2400))
        assertFalse(GlobalAdSkipMatcher.isAreaWithinQuarter(80, 80, 0, 2400))
    }
}
