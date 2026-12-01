package com.follow.clash.service.models

import com.follow.clash.common.RunIntentArbiter
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test

class FlowFeedbackTest {
    @Test
    fun successRequiresEstablishmentAndEndsWithoutReplayingOnRefresh() {
        val timeline = FlowFeedbackTimeline()
        assertEquals(FlowFeedback.CONNECTING, timeline.frame(null, false, null, 200).feedback)
        assertEquals(FlowFrame(FlowFeedback.SUCCESS, nextAt = 1_200), timeline.frame(200, false, null, 200))
        assertEquals(FlowFeedback.SUCCESS, timeline.frame(200, false, null, 1_199).feedback)
        assertEquals(FlowFrame(FlowFeedback.CONNECTED), timeline.frame(200, false, null, 1_200))
        assertEquals(FlowFrame(FlowFeedback.CONNECTED), timeline.frame(200, false, null, 8_200))
    }

    @Test
    fun countdownUsesDeadlineAndSleepsUntilTheFinalTenSeconds() {
        val timeline = FlowFeedbackTimeline()
        val deadline = 30_000L
        assertEquals(FlowFrame(FlowFeedback.CONNECTED, nextAt = 20_000), timeline.frame(0, false, deadline, 1_000))
        for (seconds in 10 downTo 1) {
            val now = deadline - seconds * 1_000L
            assertEquals(FlowFrame(FlowFeedback.COUNTDOWN, seconds, now + 1_000), timeline.frame(0, false, deadline, now))
        }
        assertEquals(FlowFrame(FlowFeedback.COUNTDOWN, 0), timeline.frame(0, false, deadline, deadline))
    }

    @Test
    fun shortDelayStartsAtRemainingSecondsAndCancelDoesNotRepeatSuccess() {
        val timeline = FlowFeedbackTimeline()
        assertEquals(FlowFeedback.SUCCESS, timeline.frame(2_000, false, null, 2_000).feedback)
        assertEquals(FlowFrame(FlowFeedback.COUNTDOWN, 4, 2_400), timeline.frame(2_000, false, 5_400, 2_200))
        assertEquals(FlowFrame(FlowFeedback.CONNECTED), timeline.frame(2_000, false, null, 2_300))
        assertEquals(FlowFrame(FlowFeedback.COUNTDOWN, 6, 4_000), timeline.frame(2_000, false, 9_000, 3_100))
    }

    @Test
    fun stopIntentSuppressesCountdownAndStaleSuccess() {
        val timeline = FlowFeedbackTimeline()
        assertEquals(FlowFrame(FlowFeedback.DISCONNECTING), timeline.frame(100, true, 2_000, 300))
        assertEquals(FlowFrame(FlowFeedback.CONNECTED), timeline.frame(100, false, null, 400))
    }

    @Test
    fun staleOwnerAndCancelledOldScheduleCannotAffectNewCountdown() {
        val arbiter = RunIntentArbiter()
        val automatic = arbiter.request(running = true)
        val first = AutomaticDisconnect(automatic, 10_000)
        val rescheduled = AutomaticDisconnect(automatic, 16_000)
        val timing = FlowTiming().withIntent(automatic).withDisconnect(first).withDisconnect(rescheduled)
        assertSame(rescheduled, timing.clearDisconnect(first).disconnect)
        assertNull(timing.clearDisconnect(rescheduled).disconnect)

        val manual = arbiter.request(running = true)
        val newRun = timing.withIntent(manual)
        assertNull(newRun.disconnect)
        assertNull(newRun.withDisconnect(first).disconnect)
    }

    @Test
    fun disconnectedFeedbackBelongsOnlyToLatestStoppedIntent() {
        val arbiter = RunIntentArbiter()
        val started = arbiter.request(running = true)
        val stopping = arbiter.request(running = false)
        val timing = FlowTiming().withIntent(stopping)
        assertTrue(timing.canReportStop(stopping))
        assertFalse(timing.canReportStop(started))
        assertFalse(timing.canReportStop(null))
        val reconnect = arbiter.request(running = true)
        assertFalse(timing.withIntent(reconnect).canReportStop(stopping))
        assertFalse(timing.withIntent(reconnect).canReportStop(reconnect))
    }
}
