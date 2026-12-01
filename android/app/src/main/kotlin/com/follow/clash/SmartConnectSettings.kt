package com.follow.clash

import android.content.Context

internal data class SmartConnectSettings(
    val enabled: Boolean,
    val packages: Set<String>,
    val delayMillis: Long?,
) {
    companion object {
        fun read(context: Context): SmartConnectSettings = with(preferences(context)) {
            val seconds = getLong("seconds", 30)
            SmartConnectSettings(
                getBoolean("enabled", false),
                getStringSet("packages", emptySet()).orEmpty().toSet(),
                seconds.takeIf { it >= 0 }?.times(1000),
            )
        }

        fun preferences(context: Context) =
            context.getSharedPreferences("smart_connect", Context.MODE_PRIVATE)
    }
}
