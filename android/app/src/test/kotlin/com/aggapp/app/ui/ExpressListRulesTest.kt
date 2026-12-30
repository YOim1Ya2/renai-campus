package com.aggapp.app.ui

import com.aggapp.app.notify.ExpressNotifyWorker
import com.aggapp.core.model.ExpressItem
import com.aggapp.core.model.ExpressStatus
import com.aggapp.core.model.Platform
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ExpressListRulesTest {

    private fun sampleItem(
        id: String,
        platform: Platform = Platform.SF,
        trackingNo: String? = id,
        pickupCode: String? = null,
        status: ExpressStatus = ExpressStatus.WAIT_PICKUP,
        station: String = "校园驿站",
    ) = ExpressItem(
        id = id,
        platform = platform,
        station = station,
        stationAddress = null,
        trackingNo = trackingNo,
        pickupCode = pickupCode,
        summary = null,
        status = status,
        arrivedAt = null,
        fetchDeadline = null,
        raw = null,
    )

    @Test
    fun dedupePreservesSfCampusPackagesWithoutTrackingNumber() {
        val sf1 = sampleItem(id = "campus_1", platform = Platform.SF, trackingNo = null, pickupCode = "12-3-456")
        val sf2 = sampleItem(id = "campus_2", platform = Platform.SF, trackingNo = null, pickupCode = "12-3-789")
        val tb = sampleItem(id = "YT1234567890123", platform = Platform.TAOBAO, trackingNo = "YT1234567890123", pickupCode = "8-1-203")

        val result = ExpressViewModel.dedupeItems(listOf(sf1, sf2, tb))

        assertEquals(3, result.size)
        assertEquals(listOf("campus_1", "campus_2", "YT1234567890123"), result.map { it.id })
    }

    @Test
    fun dedupePrefersRealPickupCodeOverFakeChineseHint() {
        val pddFake = sampleItem(
            id = "YT0001",
            platform = Platform.PDD,
            trackingNo = "YT0001",
            pickupCode = "取件出示单号后五位08186",
        )
        val tbReal = sampleItem(
            id = "YT0001",
            platform = Platform.TAOBAO,
            trackingNo = "YT0001",
            pickupCode = "3-2-1008",
        )

        val result = ExpressViewModel.dedupeItems(listOf(pddFake, tbReal))

        assertEquals(1, result.size)
        assertEquals("3-2-1008", result.first().pickupCode)
    }

    @Test
    fun backfillRunsForMissingAndFakeCodesButSkipsRealCodesAndPickedItems() {
        val missingCode = sampleItem(id = "no1", pickupCode = null, status = ExpressStatus.WAIT_PICKUP)
        val blankCode = sampleItem(id = "no2", pickupCode = "   ", status = ExpressStatus.WAIT_PICKUP)
        val fakeCode = sampleItem(id = "no3", pickupCode = "凭手机尾号取件", status = ExpressStatus.WAIT_PICKUP)
        val realCode = sampleItem(id = "no4", pickupCode = "5-1-2099", status = ExpressStatus.WAIT_PICKUP)
        val pickedWithoutCode = sampleItem(id = "no5", pickupCode = null, status = ExpressStatus.PICKED)

        assertTrue(ExpressViewModel.needsPickupCodeBackfill(missingCode))
        assertTrue(ExpressViewModel.needsPickupCodeBackfill(blankCode))
        assertTrue(ExpressViewModel.needsPickupCodeBackfill(fakeCode))
        assertFalse(ExpressViewModel.needsPickupCodeBackfill(realCode))
        assertFalse(ExpressViewModel.needsPickupCodeBackfill(pickedWithoutCode))
    }

    @Test
    fun notifyWorkerTrimSeenDropsOnlyOldestEntries() {
        val seen = LinkedHashSet<String>()
        for (i in 1..605) {
            seen.add("PDD|id_$i|code_$i")
        }

        ExpressNotifyWorker.trimSeenCodes(seen, maxSize = 600, keepSize = 400)

        assertEquals(400, seen.size)
        assertFalse(seen.contains("PDD|id_1|code_1"))
        assertFalse(seen.contains("PDD|id_205|code_205"))
        assertTrue(seen.contains("PDD|id_206|code_206"))
        assertTrue(seen.contains("PDD|id_605|code_605"))
    }
}
