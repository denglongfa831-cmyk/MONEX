package com.follow.clash.common

import android.content.ComponentName

object Components {
    const val PACKAGE_NAME = "com.follow.clash"

    val mainActivity =
        ComponentName(GlobalState.packageName, "${PACKAGE_NAME}.MainActivity")

    val openProxiesAction get() = "${GlobalState.packageName}.notification.PROXIES"
    val notificationStopAction get() = "${GlobalState.packageName}.notification.STOP"

    val notificationStopReceiver
        get() = ComponentName(GlobalState.packageName, "${PACKAGE_NAME}.NotificationStopReceiver")

    val quickActionActivity =
        ComponentName(GlobalState.packageName, "${PACKAGE_NAME}.QuickActionActivity")

    val serviceBroadcastReceiver =
        ComponentName(GlobalState.packageName, "${PACKAGE_NAME}.ServiceBroadcastReceiver")
}
