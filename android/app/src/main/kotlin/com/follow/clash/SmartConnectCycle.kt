package com.follow.clash

internal enum class SmartConnectAction { NONE, ENTER, LEAVE }

internal class SmartConnectCycle {
    private var inside = false

    fun update(matches: Boolean): SmartConnectAction {
        if (inside == matches) return SmartConnectAction.NONE
        inside = matches
        return if (matches) SmartConnectAction.ENTER else SmartConnectAction.LEAVE
    }
}
