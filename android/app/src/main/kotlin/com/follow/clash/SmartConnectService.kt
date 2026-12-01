package com.follow.clash

import android.accessibilityservice.AccessibilityService
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.SharedPreferences
import android.content.pm.PackageManager
import android.os.SystemClock
import android.view.accessibility.AccessibilityEvent
import androidx.core.content.ContextCompat
import com.follow.clash.service.FlowDisplayStore
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch

class SmartConnectService : AccessibilityService() {
    companion object {
        private val runningState = MutableStateFlow(false)
        internal val running = runningState.asStateFlow()
    }

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val cycle = SmartConnectCycle()
    private val preferences by lazy { SmartConnectSettings.preferences(this) }
    private var foreground: String? = null
    private var owner: RunRequest? = null
    private var foregroundUpdate: Job? = null
    private var disconnect: Job? = null
    @Volatile private var registered = false

    private val settingsChanged = SharedPreferences.OnSharedPreferenceChangeListener { _, _ ->
        scope.launch { reconcile(settingsChanged = true) }
    }

    private val screenOff = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            foregroundUpdate?.cancel()
            foreground = null
            reconcile()
        }
    }

    override fun onServiceConnected() {
        if (!registered) {
            preferences.registerOnSharedPreferenceChangeListener(settingsChanged)
            ContextCompat.registerReceiver(this, screenOff, IntentFilter(Intent.ACTION_SCREEN_OFF),
                ContextCompat.RECEIVER_NOT_EXPORTED)
            registered = true
        }
        runningState.value = true
    }

    override fun onUnbind(intent: Intent?): Boolean {
        runningState.value = false
        return super.onUnbind(intent)
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent) {
        if (event.eventType != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) return
        if (!preferences.getBoolean("enabled", false)) return
        val pkg = event.packageName?.toString() ?: return
        val activity = event.className?.toString() ?: return
        if (!isAppWindow(pkg, activity)) return
        foregroundUpdate?.cancel()
        if (pkg in SmartConnectSettings.read(this).packages) {
            foreground = pkg
            reconcile()
        } else {
            foregroundUpdate = scope.launch {
                delay(300)
                foreground = pkg
                reconcile()
            }
        }
    }

    private fun isAppWindow(pkg: String, activity: String): Boolean {
        if (pkg == "com.android.systemui" || pkg == "com.android.permissioncontroller" ||
            pkg == "com.google.android.permissioncontroller" || pkg == "com.android.packageinstaller" ||
            pkg == "com.google.android.packageinstaller"
        ) return false
        return try {
            @Suppress("DEPRECATION")
            packageManager.getActivityInfo(ComponentName(pkg, activity), 0)
            true
        } catch (_: PackageManager.NameNotFoundException) {
            false
        }
    }

    private fun reconcile(settingsChanged: Boolean = false) {
        val settings = SmartConnectSettings.read(this)
        if (!settings.enabled) {
            foregroundUpdate?.cancel()
            disconnect?.cancel()
            cycle.update(false)
            owner = null
            foreground = null
            return
        }
        when (cycle.update(foreground in settings.packages)) {
            SmartConnectAction.ENTER -> {
                disconnect?.cancel()
                val (token, result) = ServiceState.requestAutomaticStart {
                    registered && preferences.getBoolean("enabled", false)
                } ?: return
                owner = token
                scope.launch {
                    if (result.await()) {
                        ServiceState.reportAutomaticStart(token)
                    }
                }
            }
            SmartConnectAction.LEAVE -> scheduleDisconnect(settings.delayMillis)
            SmartConnectAction.NONE -> if (settingsChanged && foreground !in settings.packages) {
                scheduleDisconnect(settings.delayMillis)
            }
        }
    }

    private fun scheduleDisconnect(delayMillis: Long?) {
        disconnect?.cancel()
        val token = owner ?: return
        if (delayMillis == null) return
        val deadline = SystemClock.uptimeMillis() + delayMillis
        disconnect = scope.launch {
            val reminder = if (delayMillis > 0) FlowDisplayStore.showTemporaryDisplay(token, deadline) else null
            try {
                delay((deadline - SystemClock.uptimeMillis()).coerceAtLeast(0))
                owner = null
                ServiceState.stopAutomaticRun(token)
            } finally {
                reminder?.close()
            }
        }
    }

    override fun onInterrupt() = Unit

    override fun onDestroy() {
        runningState.value = false
        if (registered) {
            registered = false
            preferences.unregisterOnSharedPreferenceChangeListener(settingsChanged)
            unregisterReceiver(screenOff)
        }
        scope.cancel()
        super.onDestroy()
    }
}
