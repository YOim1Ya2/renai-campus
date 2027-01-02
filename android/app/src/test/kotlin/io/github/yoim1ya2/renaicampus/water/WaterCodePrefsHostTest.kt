package io.github.yoim1ya2.renaicampus.water

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class WaterCodePrefsHostTest {

    @Test
    fun allowsOfficialWaterAndCampusHostsOnly() {
        assertTrue(WaterCodePrefs.isAllowedWaterHost("ykt.tjrac.edu.cn"))
        assertTrue(WaterCodePrefs.isAllowedWaterHost("open.xiaofubao.com"))
        assertTrue(WaterCodePrefs.isAllowedWaterHost("sub.xiaofubao.com"))
        assertTrue(WaterCodePrefs.isAllowedWaterHost("water.yunma.com.cn"))
        assertTrue(WaterCodePrefs.isAllowedWaterHost("h5.17wanxiao.com"))

        assertFalse(WaterCodePrefs.isAllowedWaterHost("example.invalid"))
        assertFalse(WaterCodePrefs.isAllowedWaterHost("127.0.0.1"))
        assertFalse(WaterCodePrefs.isAllowedWaterHost("localhost"))
        assertFalse(WaterCodePrefs.isAllowedWaterHost("evil-tjrac.edu.cn"))
        assertFalse(WaterCodePrefs.isAllowedWaterHost("open.xiaofubao.com.evil.org"))
        assertFalse(WaterCodePrefs.isAllowedWaterHost(""))
        assertFalse(WaterCodePrefs.isAllowedWaterHost(null))
    }
}
