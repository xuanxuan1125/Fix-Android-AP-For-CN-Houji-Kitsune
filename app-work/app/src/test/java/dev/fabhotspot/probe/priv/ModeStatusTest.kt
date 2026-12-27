package dev.fabhotspot.probe.priv

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ModeStatusTest {
    @Test fun activeUsesThePersistedPreference() {
        val status = checkNotNull(parseModeStatus("PREFERENCE=on\nSTATE=active\n"))
        assertTrue(status.enabled)
        assertEquals(RadioState.ACTIVE, status.state)
    }

    @Test fun pendingRemainsDistinctFromActive() {
        val status = checkNotNull(parseModeStatus("PREFERENCE=on\r\nSTATE=pending\r\n"))
        assertTrue(status.enabled)
        assertEquals(RadioState.PENDING, status.state)
    }

    @Test fun failureDoesNotInventAnEnabledPreference() {
        val status = checkNotNull(parseModeStatus("PREFERENCE=off\nSTATE=error\nDETAIL=readback failed\n"))
        assertFalse(status.enabled)
        assertEquals(RadioState.ERROR, status.state)
        assertEquals("readback failed", status.detail)
    }

    @Test fun incompleteOrConflictingPayloadIsUnknown() {
        assertNull(parseModeStatus("STATE=active\n"))
        assertNull(parseModeStatus("PREFERENCE=on\nSTATE=unexpected\n"))
        assertNull(parseModeStatus("PREFERENCE=on\nPREFERENCE=off\nSTATE=stock\n"))
    }
}
