package com.follow.clash

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.follow.clash.common.GlobalState
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull

class NotificationStopReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != "${context.packageName}.notification.STOP") return
        val result = goAsync()
        val operation = GlobalState.launch { ServiceState.handleStopAction() }
        GlobalState.launch {
            try {
                withTimeoutOrNull(8_000) { operation.join() }
            } finally {
                result.finish()
            }
        }
    }
}
