package com.follow.clash.service

import android.app.Notification
import android.app.NotificationManager
import android.content.Context
import com.follow.clash.common.RunIntentArbiter
import com.follow.clash.service.models.AutomaticDisconnect
import com.follow.clash.service.models.FlowTiming
import com.follow.clash.service.models.FlowDisplay
import com.google.gson.Gson
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow

object FlowDisplayStore {
    private const val KEY = "notification"
    private const val DISCONNECTED_NOTIFICATION_ID = 34
    private val gson = Gson()
    private var initialized = false
    private val display = MutableStateFlow(FlowDisplay())
    private val preview = MutableStateFlow<Map<String, Any?>>(emptyMap())
    private val temporary = MutableStateFlow(FlowTiming())
    internal val configurations = display.asStateFlow()
    val previews = preview.asStateFlow()
    internal val temporaryDisplays = temporary.asStateFlow()

    @Synchronized
    internal fun initialize(context: Context) {
        if (initialized) return
        val saved = preferences(context).getString(KEY, null)
        display.value = runCatching {
            gson.fromJson(saved, Map::class.java)?.let(FlowDisplay::fromMap)
        }.getOrNull() ?: FlowDisplay()
        initialized = true
    }

    @Synchronized
    fun settings(context: Context): Map<String, Any> {
        initialize(context)
        return display.value.toMap()
    }

    @Synchronized
    fun save(context: Context, values: Map<*, *>): Boolean {
        initialize(context)
        val next = FlowDisplay.fromMap(values)
        if (!preferences(context).edit().putString(KEY, gson.toJson(next.toMap())).commit()) return false
        display.value = next
        return true
    }

    @Synchronized
    fun updateRunIntent(context: Context, intent: RunIntentArbiter.Token) {
        if (temporary.value.intent === intent) return
        temporary.value = temporary.value.withIntent(intent)
        if (intent.running) {
            val notifications = context.getSystemService(NotificationManager::class.java)
            runCatching { notifications?.cancel(DISCONNECTED_NOTIFICATION_ID) }
        }
    }

    @Synchronized
    fun showTemporaryDisplay(owner: RunIntentArbiter.Token, deadline: Long): AutoCloseable {
        val schedule = AutomaticDisconnect(owner, deadline)
        temporary.value = temporary.value.withDisconnect(schedule)
        return AutoCloseable { clearTemporaryDisplay(schedule) }
    }

    @Synchronized
    private fun clearTemporaryDisplay(schedule: AutomaticDisconnect) {
        temporary.value = temporary.value.clearDisconnect(schedule)
    }

    @Synchronized
    internal fun showDisconnected(context: Context, stopped: RunIntentArbiter.Token?, notification: Notification) {
        if (!temporary.value.canReportStop(stopped)) return
        val notifications = context.getSystemService(NotificationManager::class.java)
        runCatching { notifications?.notify(DISCONNECTED_NOTIFICATION_ID, notification) }
    }

    internal fun publishPreview(values: Map<String, Any?>) {
        preview.value = values
    }

    internal fun clearSession() {
        publishPreview(emptyMap())
    }

    private fun preferences(context: Context) = context.getSharedPreferences("flow_display", Context.MODE_PRIVATE)
}
