package com.follow.clash.service.models

import com.follow.clash.common.GlobalState
import com.follow.clash.core.Core
import com.google.gson.Gson

private val gson = Gson()

data class Traffic(
    val up: Long,
    val down: Long,
)

internal fun Long.formatBytes(unitSeparator: String = ""): String {
    val units = arrayOf("B", "KB", "MB", "GB", "TB")
    var value = toDouble()
    var unit = 0
    while (value >= 1024 && unit < units.lastIndex) {
        value /= 1024
        unit++
    }
    val suffix = "$unitSeparator${units[unit]}"
    return if (unit == 0) "${value.toLong()}$suffix" else "%.1f".format(value) + suffix
}

val Traffic.speedText: String
    get() = "${up.formatBytes()}/s↑  ${down.formatBytes()}/s↓"

fun Core.getSpeedTrafficText(onlyStatisticsProxy: Boolean): String {
    return runCatching {
        gson.fromJson(getTraffic(onlyStatisticsProxy), Traffic::class.java).speedText
    }.onFailure { error ->
        GlobalState.log("Unable to read traffic: $error")
    }.getOrDefault("")
}
