package com.follow.clash.service.models

internal class NotificationUsage {
    private var previous: Traffic? = null
    private var total = 0L

    fun sample(current: Traffic?): Long? {
        if (current == null || current.up < 0 || current.down < 0) return null
        val last = previous
        if (last != null) {
            val up = delta(last.up, current.up)
            val down = delta(last.down, current.down)
            total = add(add(total, up), down)
        }
        previous = current
        return total
    }

    private fun delta(previous: Long, current: Long) = if (current >= previous) current - previous else current

    private fun add(a: Long, b: Long) = if (b > Long.MAX_VALUE - a) Long.MAX_VALUE else a + b
}

internal data class LiveRoute(val kind: String?, val group: String?, val node: String?, val delay: Int? = null)
