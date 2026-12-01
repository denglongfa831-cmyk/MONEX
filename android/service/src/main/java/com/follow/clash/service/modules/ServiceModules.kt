package com.follow.clash.service.modules

import android.app.Service
import com.follow.clash.common.RunIntentArbiter
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel

internal interface ServiceModule {
    fun start()

    fun stop()
}

internal class ServiceModules(private val service: Service, private val isVpn: Boolean = false) {
    private var scope: CoroutineScope? = null
    private var modules = emptyList<ServiceModule>()

    @Synchronized
    fun start() {
        if (scope != null) return

        val nextScope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
        val nextModules = listOf(
            NotificationModule(service, nextScope, isVpn),
            MemoryPressureModule(service, nextScope),
        )
        val startedModules = mutableListOf<ServiceModule>()

        try {
            nextModules.forEach { module ->
                module.start()
                startedModules.add(module)
            }
            scope = nextScope
            modules = nextModules
        } catch (error: Throwable) {
            nextScope.cancel()
            startedModules.asReversed().forEach { module ->
                runCatching { module.stop() }
            }
            throw error
        }
    }

    @Synchronized
    fun vpnConnected() {
        modules.filterIsInstance<NotificationModule>().firstOrNull()?.vpnConnected()
    }

    @Synchronized
    fun stop(vpnStoppedBy: RunIntentArbiter.Token? = null) {
        val currentScope = scope ?: return
        val currentModules = modules
        scope = null
        modules = emptyList()

        currentScope.cancel()
        currentModules.asReversed().forEach { module ->
            runCatching {
                if (module is NotificationModule) module.stop(vpnStoppedBy) else module.stop()
            }
        }
    }
}
