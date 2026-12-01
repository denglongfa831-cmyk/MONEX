package com.follow.clash.service.modules

import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.app.Service.STOP_FOREGROUND_REMOVE
import android.content.Intent
import android.graphics.drawable.Icon
import android.os.Build
import android.os.SystemClock
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.style.ForegroundColorSpan
import androidx.core.content.getSystemService
import com.follow.clash.common.Components
import com.follow.clash.common.GlobalState
import com.follow.clash.common.R as CommonR
import com.follow.clash.common.RunIntentArbiter
import com.follow.clash.common.ensureNotificationChannel
import com.follow.clash.common.startForeground
import com.follow.clash.common.toPendingIntent
import com.follow.clash.core.Core
import com.follow.clash.service.FlowDisplayStore
import com.follow.clash.service.R
import com.follow.clash.service.ServiceConfig
import com.follow.clash.service.models.FlowDelayTone
import com.follow.clash.service.models.FlowFeedback
import com.follow.clash.service.models.FlowFeedbackTimeline
import com.follow.clash.service.models.FlowTiming
import com.follow.clash.service.models.FlowDisplay
import com.follow.clash.service.models.FlowField
import com.follow.clash.service.models.FlowPresentation
import com.follow.clash.service.models.LiveRoute
import com.follow.clash.service.models.flowDelayTone
import com.follow.clash.service.models.NotificationUsage
import com.follow.clash.service.models.Traffic
import com.follow.clash.service.models.formatBytes
import com.follow.clash.service.models.getSpeedTrafficText
import com.google.gson.Gson
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.launch

private data class Status(
    val connected: Boolean = false,
    val summary: String = "",
    val presentation: FlowPresentation? = null,
    val feedback: FlowFeedback = FlowFeedback.IDLE,
    val seconds: Int = 0,
    val promote: Boolean = false,
    val stopAction: Boolean = true,
)

private data class VpnVisual(
    val connectedAt: Long? = null,
    val timing: FlowTiming = FlowTiming(),
    val feedback: FlowFeedback = FlowFeedback.IDLE,
    val seconds: Int = 0,
)

internal class NotificationModule(
    private val service: Service,
    private val scope: CoroutineScope,
    private val isVpn: Boolean,
) : ServiceModule {
    private val gson = Gson()
    private val manager = service.getSystemService<NotificationManager>()
    private val connected = MutableStateFlow<Long?>(null)
    private val timeline = FlowFeedbackTimeline()
    private val icons = FeedbackIcons()
    private val proxyUsage = NotificationUsage()
    private val fullUsage = NotificationUsage()
    private var foreground = false
    private var lastPosted: Status? = null
    private var connectedAt = 0L
    private val openIntent by lazy { Intent().setComponent(Components.mainActivity).toPendingIntent }
    private val proxiesIntent by lazy {
        Intent().setComponent(Components.mainActivity)
            .setAction(Components.openProxiesAction)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            .toPendingIntent
    }
    private val stopIntent by lazy {
        PendingIntent.getBroadcast(
            service, 0,
            Intent(Components.notificationStopAction)
                .setComponent(Components.notificationStopReceiver)
                .setData(android.net.Uri.parse("monexflow-internal://stop/${java.util.UUID.randomUUID()}")),
            PendingIntent.FLAG_IMMUTABLE,
        )
    }

    @Synchronized
    override fun start() {
        service.ensureNotificationChannel()
        val initial = if (isVpn) FlowFeedback.CONNECTING else FlowFeedback.IDLE
        service.startForeground(build(Status(feedback = initial)).build())
        foreground = true
        scope.launch {
            if (isVpn) FlowDisplayStore.initialize(service)
            val ticks = flow {
                while (true) {
                    emit(Unit)
                    delay(6_000)
                }
            }
            val samples = combine(ticks, connected, ServiceConfig.notificationParams) { _, ready, params ->
                when {
                    isVpn && ready != null -> {
                        val stats = sample(params.onlyStatisticsProxy)
                        val route = runCatching {
                            gson.fromJson(Core.getNotificationRoute(), LiveRoute::class.java)
                        }.getOrNull()
                        val traffic = readTraffic(Core::getTraffic, params.onlyStatisticsProxy)
                        Status(connected = true, presentation = present(route, stats, traffic),
                            promote = canPromote(), stopAction = params.showStopAction)
                    }
                    isVpn -> Status(stopAction = params.showStopAction)
                    else -> Status(summary = Core.getSpeedTrafficText(params.onlyStatisticsProxy),
                        stopAction = params.showStopAction)
                }
            }
            val visuals = if (isVpn) vpnVisuals() else flowOf(VpnVisual())
            combine(samples, FlowDisplayStore.configurations, visuals) { sample, config, visual ->
                val status = sample.copy(
                    presentation = sample.presentation?.copy(display = config),
                    feedback = visual.feedback,
                    seconds = visual.seconds,
                )
                status to visual
            }.distinctUntilChanged().collect { (status, visual) ->
                val current = visual.timing == FlowDisplayStore.temporaryDisplays.value &&
                    visual.connectedAt == connected.value &&
                    status.connected == (visual.connectedAt != null)
                if (!isVpn || current) {
                    post(status)
                }
            }
        }
    }

    @OptIn(ExperimentalCoroutinesApi::class)
    private fun vpnVisuals() =
        combine(connected, FlowDisplayStore.temporaryDisplays) { started, timing -> started to timing }
            .flatMapLatest { (started, timing) ->
                flow {
                    while (true) {
                        val frame = timeline.frame(
                            connectedAt = started,
                            stopping = timing.intent?.running == false,
                            deadline = timing.disconnect?.deadline,
                            now = SystemClock.uptimeMillis(),
                        )
                        emit(VpnVisual(started, timing, frame.feedback, frame.seconds))
                        val next = frame.nextAt ?: break
                        delay((next - SystemClock.uptimeMillis()).coerceAtLeast(1))
                    }
                }
            }

    @Synchronized
    fun vpnConnected() {
        if (connected.value != null) return
        connectedAt = SystemClock.elapsedRealtime()
        sample(onlyProxy = false)
        connected.value = SystemClock.uptimeMillis()
    }

    @Synchronized
    private fun sample(onlyProxy: Boolean): Pair<Long?, Long> {
        val full = fullUsage.sample(readTraffic(Core::getTotalTraffic, false))
        val proxy = proxyUsage.sample(readTraffic(Core::getTotalTraffic, true))
        return (if (onlyProxy) proxy else full) to (SystemClock.elapsedRealtime() - connectedAt) / 1000
    }

    private fun readTraffic(read: (Boolean) -> String, onlyProxy: Boolean): Traffic? = runCatching {
        gson.fromJson(read(onlyProxy), Traffic::class.java)
    }.getOrNull()

    private fun present(route: LiveRoute?, stats: Pair<Long?, Long>, speeds: Traffic?): FlowPresentation {
        val unavailable = service.getString(R.string.flow_unavailable)
        val usage = stats.first?.formatBytes(unitSeparator = " ") ?: unavailable
        val up = speeds?.up?.takeIf { it >= 0 }?.let { rate(it, " ") } ?: unavailable
        val down = speeds?.down?.takeIf { it >= 0 }?.let { rate(it, " ") } ?: unavailable
        val delay = route?.delay?.takeIf { it in 1..65534 }
        val latency = delay?.let { service.getString(R.string.flow_ms, it) } ?: unavailable
        val elapsed = elapsed(stats.second)
        return FlowPresentation(
            display = FlowDisplay(),
            values = mapOf(
                FlowField.STATE to service.getString(R.string.flow_vpn_connected),
                FlowField.NODE to routeText(route),
                FlowField.USAGE to service.getString(R.string.flow_usage, usage),
                FlowField.UP to service.getString(R.string.flow_upload, up),
                FlowField.DOWN to service.getString(R.string.flow_download, down),
                FlowField.DELAY to service.getString(R.string.flow_delay, latency),
                FlowField.ELAPSED to service.getString(R.string.flow_elapsed, elapsed),
            ),
            compactValues = mapOf(
                FlowField.STATE to service.getString(R.string.flow_connected_short),
                FlowField.NODE to (route?.node?.takeIf(String::isNotBlank) ?: unavailable),
                FlowField.USAGE to (stats.first?.formatBytes() ?: unavailable),
                FlowField.UP to (speeds?.up?.takeIf { it >= 0 }?.let { "↑${rate(it)}" } ?: unavailable),
                FlowField.DOWN to (speeds?.down?.takeIf { it >= 0 }?.let { "↓${rate(it)}" } ?: unavailable),
                FlowField.DELAY to latency,
                FlowField.ELAPSED to elapsed,
            ),
            delay = delay,
        )
    }

    private fun rate(bytes: Long, separator: String = "") = "${bytes.formatBytes(separator)}/s"

    private fun elapsed(seconds: Long): String {
        val hours = seconds / 3600
        val minutes = seconds / 60 % 60
        val rest = seconds % 60
        return if (hours > 0) "%d:%02d:%02d".format(hours, minutes, rest) else "%02d:%02d".format(minutes, rest)
    }

    private fun routeText(route: LiveRoute?): String = when (route?.kind) {
        "selected" -> route.node?.takeIf(String::isNotBlank)?.let { service.getString(R.string.flow_current_node, it) }
            ?: service.getString(R.string.flow_node_unknown)
        "automatic" -> route.node?.takeIf(String::isNotBlank)?.let {
            service.getString(R.string.flow_strategy_pick, route.group.orEmpty(), it)
        } ?: service.getString(R.string.flow_strategy, route.group.orEmpty())
        "strategy" -> service.getString(R.string.flow_strategy, route.group.orEmpty())
        "direct" -> service.getString(R.string.flow_direct)
        "rules" -> service.getString(R.string.flow_rule_routing)
        else -> service.getString(R.string.flow_node_unknown)
    }

    private fun canPromote(): Boolean =
        Build.VERSION.SDK_INT >= 36 && runCatching { manager?.canPostPromotedNotifications() == true }.getOrDefault(false)

    @Suppress("DEPRECATION")
    private fun notificationBuilder() = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
        Notification.Builder(service, GlobalState.NOTIFICATION_CHANNEL)
    } else {
        Notification.Builder(service)
    }

    private fun build(status: Status): Notification.Builder {
        val label = service.getString(CommonR.string.app_name)
        val state = service.getString(when (status.feedback) {
            FlowFeedback.IDLE -> R.string.flow_proxy_running
            FlowFeedback.CONNECTING -> R.string.flow_vpn_starting
            FlowFeedback.SUCCESS -> R.string.flow_connect_success
            FlowFeedback.CONNECTED -> R.string.flow_vpn_connected
            FlowFeedback.COUNTDOWN -> R.string.flow_disconnect_soon
            FlowFeedback.DISCONNECTING -> R.string.flow_disconnecting
            FlowFeedback.DISCONNECTED -> R.string.flow_disconnected
        })
        val presentation = status.presentation
        val body = SpannableStringBuilder()
        val temporary = status.feedback == FlowFeedback.SUCCESS || status.feedback == FlowFeedback.COUNTDOWN ||
            status.feedback == FlowFeedback.DISCONNECTING
        if (temporary) body.append(state)
        if (status.feedback == FlowFeedback.COUNTDOWN) {
            body.append('\n').append(service.getString(R.string.flow_countdown_seconds, status.seconds))
        }
        if (presentation != null) {
            for (field in presentation.fields) {
                if (temporary && field == FlowField.STATE) continue
                if (body.isNotEmpty()) body.append('\n')
                val start = body.length
                body.append(presentation.values.getValue(field))
                if (field == FlowField.DELAY && presentation.delay != null) {
                    val color = when (flowDelayTone(presentation.delay)) {
                        FlowDelayTone.FAST -> R.color.flow_delay_fast
                        FlowDelayTone.MEDIUM -> R.color.flow_delay_medium
                        FlowDelayTone.SLOW -> R.color.flow_delay_slow
                    }
                    body.setSpan(ForegroundColorSpan(service.getColor(color)), start, body.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
                }
            }
        } else if (body.isEmpty()) {
            body.append(listOf(state, status.summary).filter(String::isNotBlank).joinToString("\n"))
        }
        val firstLine = body.lineSequence().firstOrNull().orEmpty()
        val shortText = when (status.feedback) {
            FlowFeedback.SUCCESS -> service.getString(R.string.flow_connect_success_short)
            FlowFeedback.COUNTDOWN -> service.getString(R.string.flow_disconnect_soon_short)
            FlowFeedback.DISCONNECTING -> service.getString(R.string.flow_disconnecting_short)
            else -> presentation?.shortText
        }
        val disconnected = status.feedback == FlowFeedback.DISCONNECTED
        val icon = when (status.feedback) {
            FlowFeedback.SUCCESS -> Icon.createWithResource(service, R.drawable.flow_connected_check)
            FlowFeedback.COUNTDOWN -> icons.countdown(status.seconds)
            FlowFeedback.DISCONNECTING, FlowFeedback.DISCONNECTED ->
                Icon.createWithResource(service, R.drawable.flow_disconnected)
            else -> Icon.createWithResource(service, R.drawable.monex_flow_monochrome)
        }
        val contentTitle = presentation?.display?.title?.ifBlank { label } ?: label
        return notificationBuilder()
            .setSmallIcon(icon)
            .setContentTitle(contentTitle)
            .setContentText(firstLine)
            .setStyle(Notification.BigTextStyle().setBigContentTitle(contentTitle).bigText(body))
            .setContentIntent(openIntent)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setPublicVersion(notificationBuilder()
                .setContentTitle(label).setContentText(state).setSmallIcon(R.drawable.monex_flow_monochrome).build())
            .setCategory(Notification.CATEGORY_SERVICE)
            .setShowWhen(false)
            .setOnlyAlertOnce(true)
            .setOngoing(!disconnected)
            .apply {
                if (status.feedback == FlowFeedback.SUCCESS) setColor(0xFF218653.toInt())
                if (status.feedback == FlowFeedback.COUNTDOWN) setColor(0xFFD66D13.toInt())
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) setAllowSystemGeneratedContextualActions(false)
                if (!disconnected && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
                }
                if (Build.VERSION.SDK_INT >= 36 && status.promote) {
                    setRequestPromotedOngoing(true)
                    if (shortText != null) setShortCriticalText(shortText)
                }
                if (!disconnected && (presentation?.display?.disconnect ?: status.stopAction)) {
                    addAction(Notification.Action.Builder(null, service.getString(R.string.flow_disconnect), stopIntent).build())
                }
                if (presentation?.display?.changeNode == true) {
                    addAction(Notification.Action.Builder(null, service.getString(R.string.flow_change_node), proxiesIntent).build())
                }
            }
    }

    @Synchronized
    private fun post(status: Status) {
        if (!foreground) return
        val presentation = status.presentation
        val rendered = if (presentation != null) {
            FlowDisplayStore.publishPreview(presentation.toMap())
            status.copy(presentation = presentation.copy(
                values = presentation.values.filterKeys { it in presentation.display.visible },
                compactValues = if (status.promote) {
                    presentation.compactValues.filterKeys { it == presentation.display.capsule }
                } else {
                    emptyMap()
                },
                delay = presentation.delay.takeIf { FlowField.DELAY in presentation.display.visible },
            ))
        } else {
            status
        }
        if (rendered == lastPosted) return
        runCatching {
            val requested = build(status).build()
            val notification = if (Build.VERSION.SDK_INT >= 36 && status.promote &&
                !runCatching { requested.hasPromotableCharacteristics() }.getOrDefault(false)
            ) {
                build(status.copy(promote = false)).build()
            } else {
                requested
            }
            manager?.notify(GlobalState.NOTIFICATION_ID, notification)
        }
            .onSuccess { lastPosted = rendered }
            .onFailure { GlobalState.log("Foreground notification update failed: ${it.javaClass.simpleName}") }
    }

    override fun stop() = stop(vpnStoppedBy = null)

    @Synchronized
    fun stop(vpnStoppedBy: RunIntentArbiter.Token?) {
        foreground = false
        val wasConnected = connected.value != null
        connected.value = null
        if (isVpn) FlowDisplayStore.clearSession()
        stopIntent.cancel()
        service.stopForeground(STOP_FOREGROUND_REMOVE)
        if (wasConnected && vpnStoppedBy != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            runCatching {
                val notice = build(Status(feedback = FlowFeedback.DISCONNECTED, stopAction = false))
                    .setTimeoutAfter(1_000L)
                    .build()
                FlowDisplayStore.showDisconnected(service, vpnStoppedBy, notice)
            }.onFailure { GlobalState.log("Disconnect feedback failed: ${it.javaClass.simpleName}") }
        }
    }
}
