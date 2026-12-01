package com.follow.clash

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.VpnService
import android.provider.Settings

internal object SmartConnectBridge {
    fun settings(context: Context): Map<String, Any> {
        val settings = SmartConnectSettings.read(context)
        return mapOf(
            "enabled" to settings.enabled,
            "packages" to settings.packages.toList(),
            "seconds" to (settings.delayMillis?.div(1000) ?: -1L),
            "accessibility" to accessibility(context),
            "noticeAcknowledged" to SmartConnectSettings.preferences(context)
                .getBoolean("noticeAcknowledged", false),
            "vpn" to (VpnService.prepare(context) == null),
        )
    }

    fun accessibility(context: Context): String {
        val component = ComponentName(context, SmartConnectService::class.java)
        val enabled = Settings.Secure.getString(
            context.contentResolver, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES,
        ).orEmpty().split(':').any { ComponentName.unflattenFromString(it) == component }
        return when {
            !enabled -> "disabled"
            SmartConnectService.running.value -> "running"
            else -> "unavailable"
        }
    }

    fun save(context: Context, arguments: Any?): Boolean {
        val values = arguments as? Map<*, *> ?: return false
        val edit = SmartConnectSettings.preferences(context).edit()
        (values["enabled"] as? Boolean)?.let { edit.putBoolean("enabled", it) }
        (values["packages"] as? List<*>)?.let { packages ->
            edit.putStringSet("packages", packages.filterIsInstance<String>().toSet())
        }
        (values["seconds"] as? Number)?.let {
            val seconds = it.toLong()
            if (seconds !in -1L..31_536_000L) return false
            edit.putLong("seconds", seconds)
        }
        if (values["noticeAcknowledged"] == true) edit.putBoolean("noticeAcknowledged", true)
        return edit.commit()
    }

    fun apps(context: Context): List<Map<String, String>> {
        val pm = context.packageManager
        val query = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        @Suppress("DEPRECATION")
        return pm.queryIntentActivities(query, 0)
            .filterNot { it.activityInfo.packageName == context.packageName }
            .distinctBy { it.activityInfo.packageName }
            .map { mapOf("package" to it.activityInfo.packageName, "label" to it.activityInfo.applicationInfo.loadLabel(pm).toString()) }
            .sortedBy { it["label"]?.lowercase() }
    }
}
