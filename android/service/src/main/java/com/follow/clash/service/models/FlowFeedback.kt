package com.follow.clash.service.models

import com.follow.clash.common.RunIntentArbiter

internal enum class FlowFeedback {
    IDLE,
    CONNECTING,
    SUCCESS,
    CONNECTED,
    COUNTDOWN,
    DISCONNECTING,
    DISCONNECTED,
}

internal data class FlowFrame(
    val feedback: FlowFeedback,
    val seconds: Int = 0,
    val nextAt: Long? = null,
)

internal class FlowFeedbackTimeline {
    private var successFinished = false

    fun frame(connectedAt: Long?, stopping: Boolean, deadline: Long?, now: Long): FlowFrame {
        if (stopping) {
            successFinished = true
            return FlowFrame(FlowFeedback.DISCONNECTING)
        }
        if (connectedAt == null) return FlowFrame(FlowFeedback.CONNECTING)

        val warningAt = deadline?.minus(WARNING_MILLIS)
        if (deadline != null && warningAt != null && now >= warningAt) {
            successFinished = true
            val remaining = (deadline - now).coerceAtLeast(0)
            val seconds = ((remaining + 999) / 1000).toInt()
            val nextAt = if (seconds > 0) deadline - (seconds - 1) * 1_000L else null
            return FlowFrame(FlowFeedback.COUNTDOWN, seconds, nextAt)
        }

        val successEnds = connectedAt + SUCCESS_MILLIS
        if (!successFinished && now < successEnds) {
            return FlowFrame(FlowFeedback.SUCCESS, nextAt = minOf(successEnds, warningAt ?: successEnds))
        }
        successFinished = true
        return FlowFrame(FlowFeedback.CONNECTED, nextAt = warningAt)
    }

    private companion object {
        const val SUCCESS_MILLIS = 1_000L
        const val WARNING_MILLIS = 10_000L
    }
}

internal class AutomaticDisconnect(val owner: RunIntentArbiter.Token, val deadline: Long)

internal data class FlowTiming(
    val intent: RunIntentArbiter.Token? = null,
    val disconnect: AutomaticDisconnect? = null,
) {
    fun withIntent(current: RunIntentArbiter.Token) =
        FlowTiming(current, disconnect?.takeIf { it.owner === current })

    fun withDisconnect(schedule: AutomaticDisconnect) =
        if (schedule.owner.running && intent === schedule.owner) copy(disconnect = schedule) else this

    fun clearDisconnect(schedule: AutomaticDisconnect) =
        if (disconnect === schedule) copy(disconnect = null) else this

    fun canReportStop(stopped: RunIntentArbiter.Token?) =
        stopped != null && intent === stopped && !stopped.running
}
