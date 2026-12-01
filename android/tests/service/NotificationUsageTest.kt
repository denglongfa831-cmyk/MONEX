package com.follow.clash.service.models

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class NotificationUsageTest {
    @Test
    fun measuresSessionGrowthAndHandlesCounterReset() {
        val usage = NotificationUsage()
        assertEquals(0L, usage.sample(Traffic(400, 500)))
        assertEquals(70L, usage.sample(Traffic(420, 550)))
        assertNull(usage.sample(null))
        assertEquals(79L, usage.sample(Traffic(2, 7)))
        assertEquals(85L, usage.sample(Traffic(5, 10)))
    }

    @Test
    fun ignoresInvalidSamplesAndSaturatesLargeTotals() {
        val usage = NotificationUsage()
        assertNull(usage.sample(Traffic(-1, 0)))
        assertEquals(0L, usage.sample(Traffic(0, 0)))
        assertEquals(Long.MAX_VALUE, usage.sample(Traffic(Long.MAX_VALUE, 100)))
    }
}
