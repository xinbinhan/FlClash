package com.follow.clash.service

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class UnderlyingNetworkSelectionTest {
    private fun wifi(validated: Boolean = true, priority: Int = 0) =
        UnderlyingNetworkCandidate("wifi", priority, validated)

    private fun cellular(validated: Boolean = true) =
        UnderlyingNetworkCandidate("cellular", 4, validated)

    @Test
    fun `cellular remains selected until wifi validation completes`() {
        assertEquals("cellular", selectUnderlyingNetwork(listOf(cellular(), wifi(false))))
        assertEquals("wifi", selectUnderlyingNetwork(listOf(cellular(), wifi())))
    }

    @Test
    fun `wifi takes over without losing the cellular network`() {
        assertEquals("cellular", selectUnderlyingNetwork(listOf(cellular())))
        assertEquals("wifi", selectUnderlyingNetwork(listOf(wifi(), cellular())))
        assertEquals("cellular", selectUnderlyingNetwork(listOf(cellular())))
    }

    @Test
    fun `captive wifi does not displace validated cellular`() {
        assertEquals("cellular", selectUnderlyingNetwork(listOf(wifi(false), cellular())))
    }

    @Test
    fun `unvalidated wifi remains usable when no validated network exists`() {
        assertEquals("wifi", selectUnderlyingNetwork(listOf(wifi(false), cellular(false))))
        assertEquals("wifi", selectUnderlyingNetwork(listOf(wifi(false))))
    }

    @Test
    fun `losing wifi yields to cellular until its penalty expires`() {
        assertEquals("cellular", selectUnderlyingNetwork(listOf(wifi(priority = 10), cellular())))
        assertEquals("wifi", selectUnderlyingNetwork(listOf(wifi(), cellular())))
    }

    @Test
    fun `no candidates means no underlying network`() {
        assertNull(selectUnderlyingNetwork(emptyList<UnderlyingNetworkCandidate<String>>()))
    }

    @Test
    fun `wifi waits for usable link properties even after validation`() {
        val pendingWifi = wifi().copy(ready = false)
        assertEquals("cellular", selectUnderlyingNetwork(listOf(pendingWifi, cellular())))
        assertNull(selectUnderlyingNetwork(listOf(pendingWifi)))
        assertEquals("wifi", selectUnderlyingNetwork(listOf(pendingWifi.copy(ready = true), cellular())))
    }

    @Test
    fun `equal priority networks keep the current selection regardless of callback order`() {
        val first = wifi().copy(network = "wifi-one")
        val second = wifi().copy(network = "wifi-two")
        assertEquals("wifi-two", selectUnderlyingNetwork(listOf(first, second), "wifi-two"))
        assertEquals("wifi-two", selectUnderlyingNetwork(listOf(second, first), "wifi-two"))
    }

    @Test
    fun `a better network displaces the current selection`() {
        assertEquals("wifi", selectUnderlyingNetwork(listOf(cellular(), wifi()), "cellular"))
        assertEquals("cellular", selectUnderlyingNetwork(listOf(wifi(false), cellular()), "wifi"))
    }
}
