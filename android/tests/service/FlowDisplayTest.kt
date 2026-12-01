package com.follow.clash.service.models

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class FlowDisplayTest {
    @Test
    fun defaultsMatchTheExistingNotification() {
        val display = FlowDisplay.fromMap(emptyMap<String, Any>())
        val presentation = FlowPresentation(
            display,
            mapOf(FlowField.STATE to "Connected", FlowField.NODE to "HK 02", FlowField.USAGE to "8 MB"),
            mapOf(FlowField.USAGE to "8MB"),
            null,
        )
        assertEquals("8MB", presentation.shortText)
        assertEquals(listOf(FlowField.STATE, FlowField.NODE, FlowField.USAGE), presentation.fields)
        assertEquals(true, display.disconnect)
        assertEquals(true, display.changeNode)
        assertEquals("", display.title)
    }

    @Test
    fun roundTripPreservesOrderVisibilityAndIndependentActions() {
        val input = mapOf(
            "capsule" to "delay",
            "order" to listOf("delay", "node", "unknown", "node", "icon"),
            "visible" to listOf("node", "delay", "icon"),
            "disconnect" to false,
            "changeNode" to true,
        )
        val parsed = FlowDisplay.fromMap(input)
        assertEquals(parsed, FlowDisplay.fromMap(parsed.toMap()))
        assertEquals(listOf(FlowField.DELAY, FlowField.NODE), parsed.fields())
        assertEquals(FlowField.expanded.toSet(), parsed.order.toSet())
        assertEquals(false, parsed.disconnect)
        assertEquals(true, parsed.changeNode)
    }

    @Test
    fun iconOnlyAndNoExpandedFieldsAreValid() {
        val parsed = FlowDisplay.fromMap(mapOf("capsule" to "icon", "visible" to emptyList<String>()))
        val presentation = FlowPresentation(parsed, emptyMap(), mapOf(FlowField.STATE to "Connected"), null)
        assertEquals(emptyList<FlowField>(), presentation.fields)
        assertNull(presentation.shortText)
    }

    @Test
    fun customTitleIsSanitizedAndLimitedWithoutSplittingUnicode() {
        val parsed = FlowDisplay.fromMap(mapOf("title" to "  夜間\n路線\u202e ☁️  "))
        assertEquals("夜間路線 ☁️", parsed.title)
        assertEquals(parsed, FlowDisplay.fromMap(parsed.toMap()))
        val longTitle = FlowDisplay.fromMap(mapOf("title" to "🌊".repeat(40)))
        assertEquals("🌊".repeat(32), longTitle.title)
    }

    @Test
    fun latencyColorsHaveInclusiveMiddleRange() {
        assertEquals(FlowDelayTone.FAST, flowDelayTone(119))
        assertEquals(FlowDelayTone.MEDIUM, flowDelayTone(120))
        assertEquals(FlowDelayTone.MEDIUM, flowDelayTone(200))
        assertEquals(FlowDelayTone.SLOW, flowDelayTone(201))
    }
}
