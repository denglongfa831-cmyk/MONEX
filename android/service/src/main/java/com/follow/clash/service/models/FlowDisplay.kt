package com.follow.clash.service.models

enum class FlowField(val key: String) {
    ICON("icon"),
    STATE("state"),
    NODE("node"),
    USAGE("usage"),
    UP("up"),
    DOWN("down"),
    DELAY("delay"),
    ELAPSED("elapsed");

    companion object {
        val expanded = entries.filter { it != ICON }
        fun parse(name: Any?) = entries.firstOrNull { it.key == name }
    }
}

data class FlowDisplay(
    val capsule: FlowField = FlowField.USAGE,
    val order: List<FlowField> = FlowField.expanded,
    val visible: Set<FlowField> = setOf(FlowField.STATE, FlowField.NODE, FlowField.USAGE),
    val disconnect: Boolean = true,
    val changeNode: Boolean = true,
    val title: String = "",
) {
    fun fields() = order.filter { it in visible }

    fun toMap(): Map<String, Any> = mapOf(
        "capsule" to capsule.key,
        "order" to order.map { it.key },
        "visible" to fields().map { it.key },
        "disconnect" to disconnect,
        "changeNode" to changeNode,
        "title" to title,
    )

    companion object {
        private const val TITLE_LIMIT = 32

        private fun normalizeTitle(raw: String?): String {
            val text = raw.orEmpty()
                .filterNot { it.isISOControl() || it in '\u2028'..'\u202e' || it in '\u2066'..'\u2069' }
                .trim()
            val length = minOf(TITLE_LIMIT, text.codePointCount(0, text.length))
            return text.substring(0, text.offsetByCodePoints(0, length))
        }

        fun fromMap(values: Map<*, *>): FlowDisplay {
            val defaults = FlowDisplay()
            fun fields(key: String) = (values[key] as? List<*>)?.mapNotNull { entry ->
                FlowField.parse(entry)?.takeUnless { it == FlowField.ICON }
            }

            return FlowDisplay(
                capsule = FlowField.parse(values["capsule"]) ?: defaults.capsule,
                order = (fields("order").orEmpty() + FlowField.expanded).distinct(),
                visible = fields("visible")?.toSet() ?: defaults.visible,
                disconnect = values["disconnect"] as? Boolean ?: defaults.disconnect,
                changeNode = values["changeNode"] as? Boolean ?: defaults.changeNode,
                title = normalizeTitle(values["title"] as? String),
            )
        }
    }
}

internal enum class FlowDelayTone { FAST, MEDIUM, SLOW }

internal fun flowDelayTone(ms: Int) = when {
    ms < 120 -> FlowDelayTone.FAST
    ms <= 200 -> FlowDelayTone.MEDIUM
    else -> FlowDelayTone.SLOW
}

internal data class FlowPresentation(
    val display: FlowDisplay,
    val values: Map<FlowField, String>,
    val compactValues: Map<FlowField, String>,
    val delay: Int?,
) {
    val shortText: String? get() = compactValues[display.capsule]
    val fields: List<FlowField> get() = display.fields().filter { it in values }

    fun toMap(): Map<String, Any?> = mapOf(
        "values" to values.mapKeys { it.key.key },
        "compactValues" to compactValues.mapKeys { it.key.key },
        "delayTone" to delay?.let { flowDelayTone(it).name.lowercase(java.util.Locale.ROOT) },
    )
}
